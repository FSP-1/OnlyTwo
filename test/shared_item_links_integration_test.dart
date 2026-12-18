import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onlytwo/features/chat/chat_message.dart';
import 'package:onlytwo/features/integration/shared_item_link.dart';
import 'package:onlytwo/features/goals/shared_goals_screen.dart';
import 'package:onlytwo/features/pairing/pairing_repository.dart';

import 'private_chat_test.dart' show pair, peer;
import 'shared_album_test.dart' show sampleAlbumJpeg;

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  testWidgets(
    'links a trip across four features and resolves it on the partner phone',
    (tester) async {
      late SharedItemRef goal;
      late SharedItemRef event;
      late SharedItemRef photo;
      late SharedItemRef journal;
      await tester.runAsync(() async {
        final a = peer('a');
        await pair(a, peer('b'));
        await a.saveGoal('Viaje');
        await a.saveCalendarEvent(DateTime(2027, 8, 15), 'Salida');
        await a.addAlbumPhoto(sampleAlbumJpeg, 'Playa');
        await a.saveJournalEntry('Crónica del viaje');
        await a.savePrivateJournalEntry('Solo para mí');
        goal = (
          kind: SharedItemKind.goal,
          id: (await a.loadGoals()).goals.single.id,
        );
        event = (
          kind: SharedItemKind.calendar,
          id: (await a.loadCalendar()).events.single.id,
        );
        photo = (
          kind: SharedItemKind.photo,
          id: (await a.loadAlbum()).photos.single.id,
        );
        journal = (
          kind: SharedItemKind.journal,
          id: (await a.loadJournal()).entries
              .singleWhere((entry) => !entry.localOnly)
              .id,
        );
      });

      final a = peer('a');
      await tester.pumpWidget(
        MaterialApp(home: SharedGoalsScreen(repository: a)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Elementos vinculados'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Ocultar ayuda'), findsOneWidget);
      await tester.tap(find.text('Cerrar'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Elementos vinculados'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Mostrar ayuda'), findsOneWidget);
      final scroll = find
          .descendant(
            of: find.descendant(
              of: find.byType(AlertDialog),
              matching: find.byType(ListView),
            ),
            matching: find.byType(Scrollable),
          )
          .first;
      final search = find.widgetWithText(TextField, 'Buscar por nombre');

      Future<void> searchFor(String value) async {
        tester.state<ScrollableState>(scroll).position.jumpTo(0);
        await tester.pumpAndSettle();
        await tester.enterText(search, value);
        await tester.pumpAndSettle();
      }

      await tester.tap(find.widgetWithText(ChoiceChip, 'Citas'));
      await tester.pumpAndSettle();
      await searchFor('playa');
      expect(find.text('Playa'), findsNothing);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Todos los tipos'));
      await tester.pumpAndSettle();

      for (final (title, query) in [
        ('Salida', 'salida'),
        ('Playa', 'playa'),
        ('Crónica del viaje', 'cronica'),
      ]) {
        await searchFor(query);
        final row = find.ancestor(
          of: find.text(title),
          matching: find.byType(ListTile),
        );
        final button = find.descendant(
          of: row,
          matching: find.byTooltip('Vincular elemento'),
        );
        await tester.scrollUntilVisible(
          button.hitTestable(),
          100,
          scrollable: scroll,
        );
        await tester.pumpAndSettle();
        await tester.tap(button);
        await tester.pumpAndSettle();
      }
      await searchFor('salida');
      await tester.scrollUntilVisible(
        find.text('Salida'),
        100,
        scrollable: scroll,
      );
      await tester.tap(find.text('Salida'));
      await tester.pumpAndSettle();
      expect(find.text('Calendario compartido'), findsOneWidget);
      expect(find.text('Salida'), findsOneWidget);

      await tester.runAsync(() async {
        final sender = peer('a');
        final receiver = peer('b');
        const transport = ChatTransport.wifiDirect;

        Future<void> transfer(
          PairingRepository from,
          PairingRepository to,
        ) async {
          final events = (await from.loadCoupleActivity()).own.values
              .toList()
              .reversed;
          for (final entry in events) {
            final id = entry.event.id;
            final wire = await from.prepareCoupleRetry(
              transport,
              id,
              incoming: false,
            );
            if (wire == null) continue;
            await to.acceptChatMessage(transport, wire);
            final receipt = await to.prepareCoupleRetry(
              transport,
              id,
              incoming: true,
            );
            if (receipt != null) {
              await from.acceptChatMessage(transport, receipt);
              await to.confirmCoupleReceiptSubmission(id);
            }
          }
        }

        await transfer(sender, receiver); // Links arrive before their targets.
        expect(
          (await receiver.loadItemLinks(goal)).linked
              .map((item) => item.ref)
              .toSet(),
          {event, photo, journal},
        );
        for (final item in [event, photo, journal]) {
          expect((await receiver.loadItemLinks(item)).linked.single.ref, goal);
        }
        expect(
          (await sender.loadCoupleActivity()).own.values.any(
            (item) => item.pending,
          ),
          isFalse,
        );

        await receiver.setItemLink(journal, goal, linked: false);
        await transfer(receiver, sender);
        expect((await sender.loadItemLinks(journal)).linked, isEmpty);

        await sender.removeAlbumPhoto(photo.id);
        await transfer(sender, receiver);
        expect((await receiver.loadItemLinks(goal)).linked.single.ref, event);
      });
    },
  );
}
