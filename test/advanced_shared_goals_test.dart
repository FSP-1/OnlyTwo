import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onlytwo/features/chat/chat_message.dart';
import 'package:onlytwo/features/goals/shared_goal.dart';
import 'package:onlytwo/features/goals/shared_goals_screen.dart';
import 'package:onlytwo/features/pairing/pairing_repository.dart';

import 'private_chat_test.dart' show pair, peer;

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test(
    'syncs wish metadata and keeps it when completed, renamed and archived',
    () async {
      final a = peer('a');
      final b = peer('b');
      await pair(a, b);
      final planning = (
        category: GoalCategory.travel,
        highPriority: true,
        wish: true,
        due: DateTime.utc(2027, 8, 15),
      );
      await a.saveGoal('Viajar a Italia', planning: planning);
      final wish = (await a.loadGoals()).goals.single;

      Future<void> transfer(
        PairingRepository from,
        PairingRepository to,
      ) async {
        const transport = ChatTransport.wifiDirect;
        final event = (await from.loadCoupleActivity()).own.values.single.event;
        final wire = await from.prepareCoupleRetry(
          transport,
          event.id,
          incoming: false,
        );
        expect(wire, isNotNull);
        expect(await to.acceptChatMessage(transport, wire!), isTrue);
      }

      await transfer(a, b);
      expect(
        (await peer('b').loadGoals()).goals.single.details.planning,
        planning,
      );

      await b.setGoalCompleted(wish.id, true);
      await b.saveGoal('Viajar a Roma', id: wish.id);
      await transfer(b, a);
      final updated = (await peer('a').loadGoals()).goals.single;
      expect(updated.details.title, 'Viajar a Roma');
      expect(updated.details.completed, isTrue);
      expect(updated.details.planning, planning);

      await a.unlink();
      final archive = (await peer('a').load()).archives.single.goals.single;
      expect(archive.details.planning, planning);
      expect(archive.details.completed, isTrue);

      final legacy = SharedGoal.decode([wish.id, 'Meta antigua', false]);
      expect(legacy.details.planning, defaultGoalPlanning);
      expect(legacy.encode(), [wish.id, 'Meta antigua', false]);
    },
  );

  testWidgets(
    'creates a wish in its own list and leaves goal progress unchanged',
    (tester) async {
      await tester.runAsync(() async {
        final a = peer('a');
        await pair(a, peer('b'));
        await a.saveGoal('Primera meta');
        await a.setGoalCompleted((await a.loadGoals()).goals.single.id, true);
        await a.saveGoal('Segunda meta');
      });
      final repository = peer('a');
      await tester.pumpWidget(
        MaterialApp(home: SharedGoalsScreen(repository: repository)),
      );
      await tester.pumpAndSettle();
      expect(find.text('1 de 2 metas'), findsOneWidget);

      await tester.tap(find.text('Lista de deseos'));
      await tester.pumpAndSettle();
      expect(find.text('Primera meta'), findsNothing);
      await tester.tap(find.text('Nuevo deseo'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), 'Ver auroras');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(find.text('Ver auroras'), findsOneWidget);
      final wish = (await repository.loadGoals()).goals.singleWhere(
        (goal) => goal.details.planning.wish,
      );
      expect(wish.details.title, 'Ver auroras');

      await tester.tap(find.text('Metas'));
      await tester.pumpAndSettle();
      expect(find.text('Ver auroras'), findsNothing);
      expect(find.text('1 de 2 metas'), findsOneWidget);
    },
  );
}
