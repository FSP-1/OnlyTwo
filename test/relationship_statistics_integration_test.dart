import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onlytwo/features/chat/chat_message.dart';
import 'package:onlytwo/features/goals/shared_goal.dart';
import 'package:onlytwo/features/identity/local_identity_repository.dart';
import 'package:onlytwo/features/pairing/pairing_repository.dart';
import 'package:onlytwo/features/statistics/relationship_statistics_screen.dart';

import 'private_chat_test.dart' show pair;
import 'shared_album_test.dart' show sampleAlbumJpeg;

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  testWidgets(
    'counts the shared records by year and refreshes the receiving dashboard',
    (tester) async {
      final today = DateTime(2026, 12, 18, 12);
      PairingRepository profile(String id) => PairingRepository(
        identity: LocalIdentityRepository(storageKey: 'identity.$id'),
        storageKey: 'pairing.$id',
        clock: () => today,
      );
      await tester.runAsync(() async {
        final a = profile('a');
        final b = profile('b');
        await pair(a, b);
        await a.saveCalendarEvent(DateTime(2025, 6, 1), 'Primera cita');
        await a.saveCalendarEvent(DateTime(2026, 12, 25), 'Cena');
        await a.saveAnniversary(DateTime(2026, 4, 4));
        await a.addAlbumPhoto(sampleAlbumJpeg, 'Recuerdo');
        await a.saveJournalEntry('Crónica de la cena');
        await a.savePrivateJournalEntry('Nota privada');
        await a.saveGoal('Un viaje');
        final goal = (await a.loadGoals()).goals.single;
        await a.setGoalCompleted(goal.id, true);
        await a.saveGoal(
          'Un deseo',
          planning: (
            category: GoalCategory.none,
            highPriority: false,
            wish: true,
            due: null,
          ),
        );

        const transport = ChatTransport.wifiDirect;
        final events = (await a.loadCoupleActivity()).own.values.toList();
        for (final entry in events) {
          final wire = await a.prepareCoupleRetry(
            transport,
            entry.event.id,
            incoming: false,
          );
          if (wire != null) await b.acceptChatMessage(transport, wire);
        }
      });

      final b = profile('b');
      await tester.pumpWidget(
        MaterialApp(
          home: RelationshipStatisticsScreen(repository: b, clock: () => today),
        ),
      );
      await tester.pumpAndSettle();

      void expectMetric(String title, String value) {
        final tile = find.widgetWithText(ListTile, title);
        expect(
          find.descendant(of: tile, matching: find.text(value)),
          findsOneWidget,
        );
      }

      expectMetric('Citas del año', '1');
      expectMetric('Fotos del año', '1');
      expectMetric('Entradas compartidas del año', '1');
      expect(find.text('1 de 1 metas'), findsOneWidget);

      await tester.tap(find.byType(DropdownButton<int>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('2025').last);
      await tester.pumpAndSettle();
      expectMetric('Citas del año', '1');
      expectMetric('Fotos del año', '0');
      expectMetric('Entradas compartidas del año', '0');

      await b.saveCalendarEvent(DateTime(2025, 12, 15), 'Paseo');
      await tester.pump();
      expect(
        (await b.loadRelationshipStatistics())!.forYear(2025).appointments,
        2,
      );
      await tester.pumpAndSettle();
      final tile = tester.widget<ListTile>(
        find.widgetWithText(ListTile, 'Citas del año'),
      );
      expect((tile.trailing as Text).data, '2');
      expect(find.text('1 de 1 metas'), findsOneWidget);
    },
  );
}
