import 'package:material_ui/material_ui.dart';

import '../../core/l10n/onlytwo_localization.dart';
import '../album/album_browser.dart';
import '../album/album_photo.dart';
import 'journal_entry.dart';

enum JournalReadingAction { edit, delete }

class JournalReadingPage extends StatelessWidget {
  const JournalReadingPage({
    super.key,
    required this.entry,
    this.photo,
    this.links,
    this.editable = false,
  });

  final JournalEntry entry;
  final Future<AlbumPhoto?>? photo;
  final bool editable;
  final Widget? links;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const CopyText('Leer entrada'),
      actions: [
        ?links,
        if (editable) ...[
          IconButton(
            tooltip: tr(context, 'Editar entrada'),
            onPressed: () => Navigator.pop(context, JournalReadingAction.edit),
            icon: const Icon(Icons.edit_outlined),
          ),
          IconButton(
            tooltip: tr(context, 'Borrar'),
            onPressed: () =>
                Navigator.pop(context, JournalReadingAction.delete),
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ],
    ),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            MaterialLocalizations.of(context)
                .formatFullDate(entry.note.entryDate),
            style: Theme.of(context).textTheme.labelLarge,
          ),
          if (entry.localOnly) const CopyText('Solo en este móvil'),
          const SizedBox(height: 8),
          Text(
            journalTitle(context, entry.note),
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 16),
          SelectableText(
            entry.note.text,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          if (photo != null) ...[
            const SizedBox(height: 20),
            FutureBuilder(
              future: photo,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const LinearProgressIndicator();
                }
                final image = snapshot.data;
                if (image == null) {
                  return const CopyText('La foto enlazada no está disponible.');
                }
                return SizedBox(
                  height: 280,
                  child: InteractiveViewer(
                    maxScale: 4,
                    child: albumImage(image.image),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    ),
  );
}

String journalTitle(BuildContext context, JournalNote note) =>
    note.details.title.isEmpty ? tr(context, 'Sin título') : note.details.title;
