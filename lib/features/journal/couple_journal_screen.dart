import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../core/l10n/onlytwo_localization.dart';

import '../help/app_help.dart';
import '../pairing/pairing_repository.dart';
import '../pairing/relationship_updates.dart';
import 'journal_entry.dart';

typedef _Journal = ({bool active, List<JournalEntry> entries, int pending});

class CoupleJournalScreen extends StatefulWidget {
  const CoupleJournalScreen({
    super.key,
    required PairingRepository this.repository,
    this.automaticSync = false,
  }) : archivedEntries = const [];

  const CoupleJournalScreen.archived({
    super.key,
    required List<JournalEntry> entries,
  }) : repository = null,
       automaticSync = false,
       archivedEntries = entries;

  final PairingRepository? repository;
  final bool automaticSync;
  final List<JournalEntry> archivedEntries;

  @override
  State<CoupleJournalScreen> createState() => _CoupleJournalScreenState();
}

class _CoupleJournalScreenState extends State<CoupleJournalScreen>
    with RelationshipUpdates<CoupleJournalScreen> {
  late Future<_Journal>? _journal = widget.repository?.loadJournal();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    watchRelationship(widget.repository, _refresh);
  }

  Future<void> _refresh() async {
    final future = widget.repository!.loadJournal();
    setState(() {
      _journal = future;
    });
    try {
      await future;
    } catch (_) {
      // The FutureBuilder displays the error and allows a retry.
    }
  }

  Future<void> _change(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) await _refresh();
    } on TransportException catch (error) {
      _error(error.message);
    } catch (_) {
      _error('No se pudo guardar el cambio.');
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

  Future<void> _edit([JournalEntry? entry]) async {
    final text = await showDialog<String>(
      context: context,
      builder: (_) => _JournalEditor(entry: entry),
    );
    if (!mounted || text == null) return;
    await _change(
      () => widget.repository!.saveJournalEntry(text, id: entry?.id),
    );
  }

  Future<void> _remove(JournalEntry entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const CopyText('¿Borrar la entrada?'),
        content: const Text(
          'Se borrará del diario de tu pareja al sincronizar.',
        ),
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
    if (!mounted || confirmed != true) return;
    await _change(() => widget.repository!.removeJournalEntry(entry.id));
  }

  Widget _entries(List<JournalEntry> entries, {bool editable = false}) {
    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      itemCount: entries.isEmpty ? 1 : entries.length,
      itemBuilder: (context, index) {
        if (entries.isEmpty) {
          return const Center(child: CopyText('Todavía no hay entradas.'));
        }
        final entry = entries[index];
        final date = MaterialLocalizations.of(context)
            .formatCompactDate(entry.note.createdAt);
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${entry.incoming ? 'Tu pareja' : 'Tú'} · $date',
                      ),
                    ),
                    if (editable && !entry.incoming)
                      PopupMenuButton<bool>(
                        tooltip: tr(context, 'Opciones de la entrada'),
                        onSelected: (remove) async {
                          if (remove) {
                            await _remove(entry);
                          } else {
                            await _edit(entry);
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: false,
                            child: CopyText('Editar'),
                          ),
                          PopupMenuItem(value: true, child: CopyText('Borrar')),
                        ],
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                SelectableText(entry.note.text),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      actions: [
        HelpButton(HelpTopic.journal, readOnly: widget.repository == null),
      ],
      title: CopyText(
        widget.repository == null ? 'Diario archivado' : 'Diario de pareja',
      ),
    ),
    body: widget.repository == null
        ? _entries(widget.archivedEntries)
        : FutureBuilder<_Journal>(
            future: _journal,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                  child: TextButton(
                    onPressed: _refresh,
                    child: const CopyText('Volver a cargar el diario'),
                  ),
                );
              }
              final journal = snapshot.data;
              if (journal == null) {
                return const Center(child: CircularProgressIndicator());
              }
              if (!journal.active) {
                return const Center(
                  child: CopyText('Vincula los móviles para usar el diario.'),
                );
              }
              return Column(
                children: [
                  if (_busy) const LinearProgressIndicator(),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          onPressed: _busy ? null : () => _edit(),
                          icon: const Icon(Icons.edit_note),
                          label: const CopyText('Nueva entrada'),
                        ),
                        if (journal.pending > 0) ...[
                          Text(
                            tr(
                              context,
                              journal.pending == 1
                                  ? '1 cambio pendiente'
                                  : '{n} cambios pendientes',
                              {'n': journal.pending},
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
                      child: _entries(journal.entries, editable: !_busy),
                    ),
                  ),
                ],
              );
            },
          ),
  );
}

class _JournalEditor extends StatefulWidget {
  const _JournalEditor({this.entry});

  final JournalEntry? entry;

  @override
  State<_JournalEditor> createState() => _JournalEditorState();
}

class _JournalEditorState extends State<_JournalEditor> {
  late String _text = widget.entry?.note.text ?? '';

  @override
  Widget build(BuildContext context) {
    final bytes = utf8.encode(_text.trim()).length;
    return AlertDialog(
      scrollable: true,
      title: Text(widget.entry == null ? 'Nueva entrada' : 'Editar entrada'),
      content: TextFormField(
        initialValue: _text,
        minLines: 3,
        maxLines: 6,
        decoration: InputDecoration(
          labelText: tr(context, 'Entrada'),
          counterText: '$bytes / $maxJournalTextBytes bytes',
          errorText: bytes > maxJournalTextBytes
              ? 'La entrada es demasiado larga.'
              : null,
        ),
        onChanged: (value) => setState(() => _text = value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const CopyText('Cancelar'),
        ),
        FilledButton(
          onPressed: bytes == 0 || bytes > maxJournalTextBytes
              ? null
              : () => Navigator.pop(context, _text),
          child: const CopyText('Guardar'),
        ),
      ],
    );
  }
}
