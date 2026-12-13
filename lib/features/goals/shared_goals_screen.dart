import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../core/l10n/onlytwo_localization.dart';

import '../help/app_help.dart';
import '../pairing/pairing_repository.dart';
import '../pairing/relationship_updates.dart';
import 'shared_goal.dart';

typedef _Goals = ({bool active, List<SharedGoal> goals, int pending});

class SharedGoalsScreen extends StatefulWidget {
  const SharedGoalsScreen({
    super.key,
    required PairingRepository this.repository,
    this.automaticSync = false,
  }) : archivedGoals = const [];

  const SharedGoalsScreen.archived({super.key, required List<SharedGoal> goals})
    : repository = null,
      automaticSync = false,
      archivedGoals = goals;

  final PairingRepository? repository;
  final bool automaticSync;
  final List<SharedGoal> archivedGoals;

  @override
  State<SharedGoalsScreen> createState() => _SharedGoalsScreenState();
}

class _SharedGoalsScreenState extends State<SharedGoalsScreen>
    with RelationshipUpdates<SharedGoalsScreen> {
  late Future<_Goals>? _goals = widget.repository?.loadGoals();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    watchRelationship(widget.repository, _refresh);
  }

  Future<void> _refresh() async {
    final future = widget.repository!.loadGoals();
    setState(() {
      _goals = future;
    });
    try {
      await future;
    } catch (_) {
      // The FutureBuilder displays the error and the retry button.
    }
  }

  Future<void> _change(Future<void> Function(PairingRepository) action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action(widget.repository!);
      if (mounted) await _refresh();
    } on TransportException catch (error) {
      _error(error.message);
    } catch (_) {
      _error('No se pudo actualizar la lista de metas.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _error(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: CopyText(message)));
    }
  }

  Future<void> _edit([SharedGoal? goal]) async {
    var title = goal?.details.title ?? '';
    final result = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) {
          final bytes = utf8.encode(title.trim()).length;
          return AlertDialog(
            scrollable: true,
            title: Text(goal == null ? 'Nueva meta' : 'Editar meta'),
            content: TextFormField(
              initialValue: title,
              decoration: InputDecoration(
                labelText: tr(context, 'Título'),
                counterText: '$bytes / $maxGoalTitleBytes bytes',
                errorText: bytes > maxGoalTitleBytes
                    ? 'El título es demasiado largo.'
                    : null,
              ),
              onChanged: (value) => update(() => title = value),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const CopyText('Cancelar'),
              ),
              FilledButton(
                onPressed: bytes == 0 || bytes > maxGoalTitleBytes
                    ? null
                    : () => Navigator.pop(context, title),
                child: const CopyText('Guardar'),
              ),
            ],
          );
        },
      ),
    );
    if (mounted && result != null) {
      await _change((repository) => repository.saveGoal(result, id: goal?.id));
    }
  }

  Future<void> _delete(SharedGoal goal) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const CopyText('¿Borrar la meta?'),
        content: const CopyText('El borrado se compartirá al sincronizar.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const CopyText('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const CopyText('Borrar'),
          ),
        ],
      ),
    );
    if (mounted && confirmed == true) {
      await _change((repository) => repository.removeGoal(goal.id));
    }
  }

  Widget _list(List<SharedGoal> goals, {bool editable = false}) {
    final pending = goals.where((goal) => !goal.details.completed);
    final completed = goals.where((goal) => goal.details.completed);
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        if (goals.isEmpty)
          const Center(child: CopyText('Todavía no hay metas.')),
        if (pending.isNotEmpty) const ListTile(title: CopyText('Pendientes')),
        for (final goal in pending) _tile(goal, editable),
        if (completed.isNotEmpty)
          const ListTile(title: CopyText('Completadas')),
        for (final goal in completed) _tile(goal, editable),
      ],
    );
  }

  Widget _tile(SharedGoal goal, bool editable) => Card(
    child: ListTile(
      leading: editable
          ? Checkbox(
              value: goal.details.completed,
              semanticLabel: goal.details.title,
              onChanged: (value) => _change(
                (repository) => repository.setGoalCompleted(goal.id, value!),
              ),
            )
          : Icon(
              goal.details.completed
                  ? Icons.check_circle_outline
                  : Icons.flag_outlined,
            ),
      title: Text(goal.details.title),
      trailing: editable
          ? PopupMenuButton<bool>(
              tooltip: tr(context, 'Opciones de la meta'),
              onSelected: (remove) => remove ? _delete(goal) : _edit(goal),
              itemBuilder: (_) => const [
                PopupMenuItem(value: false, child: CopyText('Editar')),
                PopupMenuItem(value: true, child: CopyText('Borrar')),
              ],
            )
          : null,
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      actions: [
        HelpButton(HelpTopic.goals, readOnly: widget.repository == null),
      ],
      title: CopyText(
        widget.repository == null ? 'Metas archivadas' : 'Metas compartidas',
      ),
    ),
    body: widget.repository == null
        ? _list(widget.archivedGoals)
        : FutureBuilder<_Goals>(
            future: _goals,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                  child: TextButton(
                    onPressed: _refresh,
                    child: const CopyText('Volver a cargar las metas'),
                  ),
                );
              }
              final state = snapshot.data;
              if (state == null) {
                return const Center(child: CircularProgressIndicator());
              }
              if (!state.active) {
                return const Center(
                  child: CopyText(
                    'Vincula los móviles para usar la lista de metas.',
                  ),
                );
              }
              return Column(
                children: [
                  if (_busy) const LinearProgressIndicator(),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        FilledButton.icon(
                          onPressed: _busy ? null : () => _edit(),
                          icon: const Icon(Icons.add),
                          label: const CopyText('Nueva meta'),
                        ),
                        if (state.pending > 0) ...[
                          Text(
                            tr(
                              context,
                              state.pending == 1
                                  ? '1 cambio pendiente'
                                  : '{n} cambios pendientes',
                              {'n': state.pending},
                            ),
                          ),
                          if (!widget.automaticSync)
                            TextButton(
                              onPressed: _busy
                                  ? null
                                  : () => Navigator.pop(context, true),
                              child: const CopyText(
                                'Ir al chat para sincronizar',
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                  Expanded(
                    child: RefreshIndicator(
                      onRefresh: _busy ? () async {} : _refresh,
                      child: _list(state.goals, editable: !_busy),
                    ),
                  ),
                ],
              );
            },
          ),
  );
}
