import 'package:material_ui/material_ui.dart';

import '../integration/item_links_button.dart';
import '../integration/shared_item_link.dart';
import '../../core/l10n/onlytwo_localization.dart';

import '../help/app_help.dart';
import '../pairing/pairing_repository.dart';
import '../pairing/relationship_updates.dart';
import 'goal_editor.dart';
import 'shared_goal.dart';

typedef _Goals = ({bool active, List<SharedGoal> goals, int pending});

class SharedGoalsScreen extends StatefulWidget {
  const SharedGoalsScreen({
    super.key,
    required PairingRepository this.repository,
    this.automaticSync = false,
    this.focusedId,
    this.initialWishes = false,
  }) : archivedGoals = const [];

  const SharedGoalsScreen.archived({super.key, required List<SharedGoal> goals})
    : repository = null,
      automaticSync = false,
      archivedGoals = goals,
      focusedId = null,
      initialWishes = false;

  final PairingRepository? repository;
  final bool automaticSync;
  final String? focusedId;
  final bool initialWishes;
  final List<SharedGoal> archivedGoals;

  @override
  State<SharedGoalsScreen> createState() => _SharedGoalsScreenState();
}

class _SharedGoalsScreenState extends State<SharedGoalsScreen>
    with RelationshipUpdates<SharedGoalsScreen> {
  late Future<_Goals>? _goals = widget.repository?.loadGoals();
  bool _busy = false;
  late bool _wishes = widget.initialWishes;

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

  Future<bool> _change(Future<void> Function(PairingRepository) action) async {
    if (_busy) return false;
    setState(() => _busy = true);
    try {
      await action(widget.repository!);
      if (mounted) await _refresh();
      return true;
    } on TransportException catch (error) {
      _error(error.message);
    } catch (_) {
      _error('No se pudo actualizar la lista de metas.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    return false;
  }

  void _error(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: CopyText(message)));
    }
  }

  Future<void> _edit([SharedGoal? goal]) async {
    final result = await showDialog<GoalDraft>(
      context: context,
      builder: (context) => GoalEditor(goal: goal, wish: _wishes),
    );
    if (!mounted || result == null) return;
    final saved = await _change(
      (repository) => repository.saveGoal(
        result.title,
        id: goal?.id,
        planning: result.planning,
      ),
    );
    if (mounted && saved) setState(() => _wishes = result.planning.wish);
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
    final visible = widget.repository == null
        ? goals
        : goals
              .where(
                (goal) => widget.focusedId == null
                    ? goal.details.planning.wish == _wishes
                    : goal.id == widget.focusedId,
              )
              .toList();
    final pending = visible.where((goal) => !goal.details.completed);
    final completed = visible.where((goal) => goal.details.completed);
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        if (widget.focusedId == null &&
            !_wishes &&
            widget.repository != null &&
            visible.isNotEmpty)
          _progress(completed.length, visible.length),
        if (visible.isEmpty)
          Center(
            child: CopyText(
              _wishes ? 'Todavía no hay deseos.' : 'Todavía no hay metas.',
            ),
          ),
        if (pending.isNotEmpty) const ListTile(title: CopyText('Pendientes')),
        for (final goal in pending) _tile(goal, editable),
        if (completed.isNotEmpty)
          const ListTile(title: CopyText('Completadas')),
        for (final goal in completed) _tile(goal, editable),
      ],
    );
  }

  Widget _progress(int completed, int total) {
    final fraction = completed / total;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const CopyText('Nuestro progreso'),
            Text(
              tr(context, '{hechas} de {total} metas', {
                'hechas': completed,
                'total': total,
              }),
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(value: fraction),
          ],
        ),
      ),
    );
  }

  Widget? _details(GoalPlanning planning) {
    final due = planning.due;
    final labels = [
      if (planning.wish && widget.repository == null) tr(context, 'Deseo'),
      if (planning.category != GoalCategory.none)
        tr(context, planning.category.label),
      if (planning.highPriority) tr(context, 'Alta prioridad'),
      if (due != null)
        tr(context, 'Fecha límite: {fecha}', {
          'fecha': MaterialLocalizations.of(context).formatCompactDate(due),
        }),
    ];
    return labels.isEmpty ? null : Text(labels.join(' · '));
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
      subtitle: _details(goal.details.planning),
      trailing: editable
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ItemLinksButton(
                  repository: widget.repository!,
                  item: (
                    ref: (kind: SharedItemKind.goal, id: goal.id),
                    title: goal.details.title,
                  ),
                ),
                PopupMenuButton<bool>(
                  tooltip: tr(context, 'Opciones de la meta'),
                  onSelected: (remove) => remove ? _delete(goal) : _edit(goal),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: false, child: CopyText('Editar')),
                    PopupMenuItem(value: true, child: CopyText('Borrar')),
                  ],
                ),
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
                          label: CopyText(
                            _wishes ? 'Nuevo deseo' : 'Nueva meta',
                          ),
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
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: const CopyText('Metas'),
                        selected: !_wishes,
                        onSelected: (_) => setState(() => _wishes = false),
                      ),
                      ChoiceChip(
                        label: const CopyText('Lista de deseos'),
                        selected: _wishes,
                        onSelected: (_) => setState(() => _wishes = true),
                      ),
                    ],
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
