import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onlytwo/features/chat/chat_message.dart';
import 'package:onlytwo/features/chat/private_chat_controller.dart';
import 'package:onlytwo/features/identity/local_identity_repository.dart';
import 'package:onlytwo/features/journal/couple_journal_screen.dart';
import 'package:onlytwo/features/pairing/pairing_repository.dart';
import 'package:onlytwo/main.dart';

import 'private_chat_test.dart' show pair, peer;

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('queues journal outside SMS and exchanges notes and receipts', () async {
    final a = peer('a');
    final b = peer('b');
    await pair(a, b);
    await expectLater(
      a.saveJournalEntry('  '),
      throwsA(isA<TransportException>()),
    );
    await expectLater(
      a.saveJournalEntry('é' * 221),
      throwsA(isA<TransportException>()),
    );
    await a.saveJournalEntry('é' * 220);
    await b.saveJournalEntry('Recuerdo de B');
    final sms = PrivateChatController(a, ChatTransport.sms);
    final bluetooth = PrivateChatController(a, ChatTransport.bluetooth);
    final wifi = PrivateChatController(b, ChatTransport.wifiDirect);
    addTearDown(sms.dispose);
    addTearDown(bluetooth.dispose);
    addTearDown(wifi.dispose);
    final held = await sms.synchronize(
      (_) async => fail('Journal sent via SMS'),
    );
    expect(held.journalHeld, isTrue);
    expect(
      PrivateChatController.syncStatus(held),
      contains('entradas pendientes'),
    );
    expect((await peer('a').loadJournal()).pending, 1);
    await bluetooth.synchronize(
      (wire) => b.acceptChatMessage(ChatTransport.bluetooth, wire),
    );
    expect(
      (await b.loadJournal()).entries.where((e) => e.incoming).single.note.text,
      'é' * 220,
    );
    await wifi.synchronize(
      (wire) => a.acceptChatMessage(ChatTransport.wifiDirect, wire),
    );
    expect((await a.loadJournal()).pending, 0);
    expect(
      (await a.loadJournal()).entries.where((e) => e.incoming).single.note.text,
      'Recuerdo de B',
    );
    await bluetooth.synchronize(
      (wire) => b.acceptChatMessage(ChatTransport.bluetooth, wire),
    );
    expect((await b.loadJournal()).pending, 0);
  });

  test(
    'keeps ownership, revision order and journal history across unlink',
    () async {
      final a = peer('a');
      final b = peer('b');
      await pair(a, b);
      Future<String> frame(ChatTransport transport, String id) async {
        final event = (await a.loadCoupleActivity()).own.values
            .singleWhere((entry) => entry.event.target == id)
            .event;
        return (await a.prepareCoupleRetry(
          transport,
          event.id,
          incoming: false,
        ))!;
      }

      await a.saveJournalEntry('Original');
      final id = (await a.loadJournal()).entries.single.id;
      final original = await frame(ChatTransport.wifiDirect, id);
      await a.saveJournalEntry('Edición', id: id);
      final edit = await frame(ChatTransport.bluetooth, id);
      expect(await b.acceptChatMessage(ChatTransport.bluetooth, edit), isTrue);
      expect(
        await b.acceptChatMessage(ChatTransport.wifiDirect, original),
        isFalse,
      );
      expect((await b.loadJournal()).entries.single.note.text, 'Edición');
      await expectLater(
        b.saveJournalEntry('Ajena', id: id),
        throwsA(isA<TransportException>()),
      );
      await expectLater(
        b.removeJournalEntry(id),
        throwsA(isA<TransportException>()),
      );
      await a.saveJournalEntry('Edición atrasada', id: id);
      final late = await frame(ChatTransport.wifiDirect, id);
      await a.removeJournalEntry(id);
      final removal = await frame(ChatTransport.bluetooth, id);
      expect(
        await b.acceptChatMessage(ChatTransport.bluetooth, removal),
        isTrue,
      );
      expect(
        await b.acceptChatMessage(ChatTransport.wifiDirect, late),
        isFalse,
      );
      expect((await b.loadJournal()).entries, isEmpty);

      await b.saveJournalEntry('Conservar');
      final archive = (await b.unlink()).archives.single;
      expect(archive.journal.single.note.text, 'Conservar');
      expect(
        (await peer('b').load()).archives.single.journal.single.incoming,
        isFalse,
      );
      await a.receive(await b.revocationNotice(archive.relationshipId));
      await pair(a, b);
      expect((await b.loadJournal()).entries, isEmpty);
    },
  );

  testWidgets(
    'opens Diario from Inicio and writes, edits and deletes offline',
    (tester) async {
      await tester.runAsync(
        () => pair(
          PairingRepository(identity: LocalIdentityRepository()),
          peer('b'),
        ),
      );
      await tester.pumpWidget(const OnlyTwoApp());
      await tester.pumpAndSettle();
      final shortcut = find.text('Diario');
      await tester.scrollUntilVisible(shortcut.hitTestable(), 160);
      await tester.tap(shortcut);
      await tester.pumpAndSettle();
      expect(find.byType(CoupleJournalScreen), findsOneWidget);
      await tester.tap(find.text('Nueva entrada'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), 'Nuestro viaje');
      await tester.pump();
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(find.text('Nuestro viaje'), findsOneWidget);
      expect(find.text('1 cambio pendiente'), findsOneWidget);
      await tester.tap(find.byTooltip('Opciones de la entrada'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Editar'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), 'Nuestro paseo');
      await tester.pump();
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(find.text('Nuestro paseo'), findsOneWidget);
      await tester.tap(find.byTooltip('Opciones de la entrada'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Borrar'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Borrar'));
      await tester.pumpAndSettle();
      expect(find.text('Todavía no hay entradas.'), findsOneWidget);
    },
  );
}
