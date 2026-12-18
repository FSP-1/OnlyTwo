import 'package:material_ui/material_ui.dart';

import '../../core/l10n/onlytwo_localization.dart';
import '../album/album_browser.dart';
import '../calendar/shared_calendar_screen.dart';
import '../goals/shared_goals_screen.dart';
import '../journal/journal_reading_page.dart';
import '../pairing/pairing_repository.dart';
import 'item_links_button.dart';
import 'shared_item_link.dart';

Future<void> openSharedItem(
  BuildContext context,
  PairingRepository repository,
  SharedItemRef ref,
) async {
  try {
    switch (ref.kind) {
      case SharedItemKind.calendar:
        final event = (await repository.loadCalendar()).events
            .where((event) => event.id == ref.id)
            .firstOrNull;
        if (event != null && context.mounted) {
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => SharedCalendarScreen(
                repository: repository,
                initialDay: event.details.day,
                focusedId: ref.id,
              ),
            ),
          );
          return;
        }
      case SharedItemKind.goal:
        final goal = (await repository.loadGoals()).goals
            .where((goal) => goal.id == ref.id)
            .firstOrNull;
        if (goal != null && context.mounted) {
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => SharedGoalsScreen(
                repository: repository,
                focusedId: goal.id,
                initialWishes: goal.details.planning.wish,
              ),
            ),
          );
          return;
        }
      case SharedItemKind.photo:
        final photo = (await repository.loadAlbum()).photos
            .where((photo) => photo.id == ref.id)
            .firstOrNull;
        if (photo != null && context.mounted) {
          await openAlbumPhoto(
            context,
            photo,
            ItemLinksButton(
              repository: repository,
              item: (ref: ref, title: albumPhotoTitle(context, photo)),
            ),
          );
          return;
        }
      case SharedItemKind.journal:
        final entry = (await repository.loadJournal()).entries
            .where((entry) => entry.id == ref.id && !entry.localOnly)
            .firstOrNull;
        if (entry != null && context.mounted) {
          final photoId = entry.note.details.photoId;
          final photo = photoId == null
              ? null
              : repository.loadAlbum().then(
                  (album) => album.photos
                      .where((photo) => photo.id == photoId)
                      .firstOrNull,
                );
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (context) => JournalReadingPage(
                entry: entry,
                photo: photo,
                links: ItemLinksButton(
                  repository: repository,
                  item: (ref: ref, title: journalTitle(context, entry.note)),
                ),
              ),
            ),
          );
          return;
        }
    }
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: CopyText('No se pudo abrir el elemento.')),
      );
    }
    return;
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: CopyText('El elemento ya no está disponible.')),
    );
  }
}
