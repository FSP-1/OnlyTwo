import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onlytwo/features/chat/chat_message.dart';
import 'package:onlytwo/features/journal/couple_journal_screen.dart';
import 'package:onlytwo/features/journal/journal_entry.dart';

import 'private_chat_test.dart' show pair, peer;
import 'shared_album_test.dart' show sampleAlbumJpeg;

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('sends and archives the title, civil date and photo reference within Bluetooth capacity', () async {
    final a = peer('a');
    final b = peer('b');
    await pair(a, b);
    await a.addAlbumPhoto(sampleAlbumJpeg, 'Recuerdo');
    final album = await a.loadAlbum();
    final photo = album.photos.single;
    const title = 'Una tarde para recordar';
    final body = 'a' * JournalNote.textLimit(title, hasPhoto: true);
    final details = (
      title: title,
      day: DateTime.utc(2020, 12, 31),
      photoId: photo.id,
    );
    await a.saveJournalEntry(body, details: details);
    final event = (await a.loadCoupleActivity()).own.values
        .singleWhere((entry) => entry.event.isJournal)
        .event;
    const transport = ChatTransport.bluetooth;
    final wire = await a.prepareCoupleRetry(
      transport,
      event.id,
      incoming: false,
    );
    expect(wire, isNotNull);
    expect(await b.acceptChatMessage(transport, wire!), isTrue);
    final incoming = (await peer('b').loadJournal()).entries.single;
    expect(incoming.note.details, details);
    expect(incoming.note.text, body);
    expect((await a.loadAlbum()).pending, album.pending);
    expect((await b.loadAlbum()).photos, isEmpty);

    await b.unlink();
    final saved = (await peer('b').load()).archives.single.journal.single;
    expect(saved.note.details, details);
    expect(saved.note.text, body);

    final legacy = JournalEntry.decode([
      incoming.id,
      1000000000,
      'Antes',
      false,
    ]);
    expect(legacy.note.details, defaultJournalDetails);
    expect(legacy.encode(), [incoming.id, 1000000000, 'Antes', false]);
  });

  testWidgets(
    'writes a title and body in the editor and opens a separate reading page',
    (tester) async {
      await tester.runAsync(() => pair(peer('a'), peer('b')));
      final a = peer('a');
      await tester.pumpWidget(
        MaterialApp(home: CoupleJournalScreen(repository: a)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nueva entrada'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Título'),
        'Nuestro paseo',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Entrada'),
        'Recorrimos la costa.',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();

      expect(find.text('Nuestro paseo'), findsOneWidget);
      expect((await a.loadJournal()).pending, 1);
      await tester.tap(find.text('Nuestro paseo'));
      await tester.pumpAndSettle();
      expect(find.text('Leer entrada'), findsOneWidget);
      expect(
        find.widgetWithText(SelectableText, 'Recorrimos la costa.'),
        findsOneWidget,
      );
      expect(find.byTooltip('Editar entrada'), findsOneWidget);
    },
  );
}
