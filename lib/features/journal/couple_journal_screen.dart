import 'package:material_ui/material_ui.dart';

import '../integration/item_links_button.dart';
import '../integration/shared_item_link.dart';
import '../../core/l10n/onlytwo_localization.dart';

import '../album/album_photo.dart';
import '../help/app_help.dart';
import '../pairing/pairing_repository.dart';
import '../pairing/relationship_updates.dart';
import 'journal_editor_page.dart';
import 'journal_entry.dart';
import 'journal_reading_page.dart';

enum _AuthorFilter {
  all('Todas'),
  own('Mis entradas'),
  partner('Mi pareja');

  const _AuthorFilter(this.label);
  final String label;
}

typedef _Journal = ({bool active, List<JournalEntry> entries, int pending});

class CoupleJournalScreen extends StatefulWidget {
  const CoupleJournalScreen({
    super.key,
    required PairingRepository this.repository,
    this.automaticSync = false,
  }) : archivedEntries = const [],
       archivedPhotos = const [];

  const CoupleJournalScreen.archived({
    super.key,
    required List<JournalEntry> entries,
    List<AlbumPhoto> photos = const [],
  }) : repository = null,
       automaticSync = false,
       archivedEntries = entries,
       archivedPhotos = photos;

  final PairingRepository? repository;
  final bool automaticSync;
  final List<JournalEntry> archivedEntries;
  final List<AlbumPhoto> archivedPhotos;

  @override
  State<CoupleJournalScreen> createState() => _CoupleJournalScreenState();
}

class _CoupleJournalScreenState extends State<CoupleJournalScreen>
    with RelationshipUpdates<CoupleJournalScreen> {
  late Future<_Journal>? _journal = widget.repository?.loadJournal();
  bool _busy = false;
  _AuthorFilter _filter = _AuthorFilter.all;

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

  Future<void> _edit([JournalEntry? entry]) =>
      JournalEditorPage.open(context, widget.repository!, entry: entry);

  Future<AlbumPhoto?> _findPhoto(String id) async {
    final repository = widget.repository;
    final photos = repository == null
        ? widget.archivedPhotos
        : (await repository.loadAlbum()).photos;
    return photos.where((photo) => photo.id == id).firstOrNull;
  }

  Future<void> _read(JournalEntry entry, {required bool editable}) async {
    final id = entry.note.details.photoId;
    final photo = id == null ? null : _findPhoto(id);
    final action = await Navigator.of(context).push<JournalReadingAction>(
      MaterialPageRoute(
        builder: (_) => JournalReadingPage(
          entry: entry,
          photo: photo,
          links: widget.repository == null || entry.localOnly
              ? null
              : ItemLinksButton(
                  repository: widget.repository!,
                  item: (
                    ref: (kind: SharedItemKind.journal, id: entry.id),
                    title: journalTitle(context, entry.note),
                  ),
                ),
          editable: editable && !entry.incoming,
        ),
      ),
    );
    if (!mounted) return;
    if (action == JournalReadingAction.edit) await _edit(entry);
    if (action == JournalReadingAction.delete) await _remove(entry);
  }

  Future<void> _remove(JournalEntry entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const CopyText('¿Borrar la entrada?'),
        content: CopyText(
          entry.localOnly
              ? 'Se borrará solo de este móvil.'
              : 'Se borrará del diario de tu pareja al sincronizar.',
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
    await _change(
      () => entry.localOnly
          ? widget.repository!.removePrivateJournalEntry(entry.id)
          : widget.repository!.removeJournalEntry(entry.id),
    );
  }

  Widget _entries(List<JournalEntry> entries, {bool editable = false}) {
    final visible =
        entries
            .where(
              (entry) => switch (_filter) {
                _AuthorFilter.all => true,
                _AuthorFilter.own => !entry.incoming,
                _AuthorFilter.partner => entry.incoming,
              },
            )
            .toList()
          ..sort(JournalEntry.newestFirst);
    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      itemCount: visible.isEmpty ? 1 : visible.length,
      itemBuilder: (context, index) {
        if (visible.isEmpty) {
          return const Center(child: CopyText('Todavía no hay entradas.'));
        }
        final entry = visible[index];
        final day = entry.note.entryDate;
        final previous = index == 0 ? null : visible[index - 1].note.entryDate;
        final dates = MaterialLocalizations.of(context);
        final author = tr(
          context,
          entry.localOnly
              ? 'Solo en este móvil'
              : entry.incoming
              ? 'Tu pareja'
              : 'Tú',
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (previous == null ||
                previous.year != day.year ||
                previous.month != day.month)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  dates.formatMonthYear(day),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            Card(
              child: ListTile(
                onTap: () => _read(entry, editable: editable),
                title: Text(journalTitle(context, entry.note)),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('$author · ${dates.formatCompactDate(day)}'),
                    Text(
                      entry.note.text,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
                trailing: Icon(
                  entry.note.details.photoId == null
                      ? Icons.chevron_right
                      : Icons.photo_outlined,
                ),
              ),
            ),
          ],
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
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final filter in _AuthorFilter.values)
                        ChoiceChip(
                          label: CopyText(filter.label),
                          selected: _filter == filter,
                          onSelected: (_) => setState(() => _filter = filter),
                        ),
                    ],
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
