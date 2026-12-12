import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onlytwo/features/chat/chat_message.dart';
import 'package:onlytwo/features/chat/private_chat_controller.dart';
import 'package:onlytwo/features/goals/shared_goals_screen.dart';
import 'package:onlytwo/features/identity/local_identity_repository.dart';
import 'package:onlytwo/features/pairing/pairing_repository.dart';
import 'package:onlytwo/main.dart';

import 'private_chat_test.dart' show pair, peer;

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test(
    'keeps goals queued on SMS and syncs shared completion and receipts',
    () async {
      final a = peer('a');
      final b = peer('b');
      await pair(a, b);
      await expectLater(
        a.saveGoal('é' * 61),
        throwsA(isA<TransportException>()),
      );
      await expectLater(a.saveGoal('  '), throwsA(isA<TransportException>()));
      await a.saveGoal('é' * 60);
      final sms = PrivateChatController(a, ChatTransport.sms);
      final bluetooth = PrivateChatController(a, ChatTransport.bluetooth);
      final wifi = PrivateChatController(b, ChatTransport.wifiDirect);
      addTearDown(sms.dispose);
      addTearDown(bluetooth.dispose);
      addTearDown(wifi.dispose);
      final held = await sms.synchronize(
        (_) async => fail('Goal sent via SMS'),
      );
      expect(held.goalsHeld, isTrue);
      expect((await peer('a').loadGoals()).pending, 1);
      await bluetooth.synchronize(
        (wire) => b.acceptChatMessage(ChatTransport.bluetooth, wire),
      );
      final goal = (await b.loadGoals()).goals.single;
      expect(goal.details.title, 'é' * 60);
      await b.setGoalCompleted(goal.id, true);
      await wifi.synchronize(
        (wire) => a.acceptChatMessage(ChatTransport.wifiDirect, wire),
      );
      final received = await a.loadGoals();
      expect(received.pending, 0);
      expect(received.goals.single.details.completed, isTrue);
      await bluetooth.synchronize(
        (wire) => b.acceptChatMessage(ChatTransport.bluetooth, wire),
      );
      expect((await b.loadGoals()).pending, 0);
      await a.setGoalCompleted(goal.id, false);
      await bluetooth.synchronize(
        (wire) => b.acceptChatMessage(ChatTransport.bluetooth, wire),
      );
      expect((await b.loadGoals()).goals.single.details.completed, isFalse);
    },
  );

  test('converges on concurrent edits, preserves deletion and archives visible goals', () async {
    final a = peer('a');
    final b = peer('b');
    await pair(a, b);
    Future<String> frame(PairingRepository repository, String target) async {
      final event = (await repository.loadCoupleActivity()).own.values
          .singleWhere((entry) => entry.event.target == target)
          .event;
      return (await repository.prepareCoupleRetry(
        ChatTransport.wifiDirect,
        event.id,
        incoming: false,
      ))!;
    }

    Future<bool> receive(PairingRepository repository, String wire) =>
        repository.acceptChatMessage(ChatTransport.wifiDirect, wire);

    await a.saveGoal('Viajar');
    final id = (await a.loadGoals()).goals.single.id;
    await receive(b, await frame(a, id));
    await a.saveGoal('Viajar a Lisboa', id: id);
    await b.saveGoal('Viajar a Roma', id: id);
    final fromA = await frame(a, id);
    final fromB = await frame(b, id);
    await receive(a, fromB);
    await receive(b, fromA);
    expect((await a.loadGoals()).goals.single.details.title, 'Viajar a Lisboa');
    expect((await b.loadGoals()).goals.single.details.title, 'Viajar a Lisboa');

    await a.removeGoal(id);
    await b.setGoalCompleted(id, true);
    final deletion = await frame(a, id);
    final edit = await frame(b, id);
    await receive(b, deletion);
    await receive(a, edit);
    expect((await a.loadGoals()).goals, isEmpty);
    expect((await peer('b').loadGoals()).goals, isEmpty);
    await expectLater(
      b.saveGoal('Recrear', id: id),
      throwsA(isA<TransportException>()),
    );

    await b.saveGoal('Conservar');
    final archive = (await b.unlink()).archives.single;
    expect(
      (await peer('b').load()).archives.single.goals.single.details.title,
      'Conservar',
    );
    await a.receive(await b.revocationNotice(archive.relationshipId));
    await pair(a, b);
    expect((await b.loadGoals()).goals, isEmpty);
  });

  testWidgets(
    'opens Metas from Inicio and edits and completes a goal offline',
    (tester) async {
      await tester.runAsync(
        () => pair(
          PairingRepository(identity: LocalIdentityRepository()),
          peer('b'),
        ),
      );
      await tester.pumpWidget(const OnlyTwoApp());
      await tester.pumpAndSettle();
      final shortcut = find.text('Metas');
      await tester.scrollUntilVisible(shortcut.hitTestable(), 160);
      await tester.tap(shortcut);
      await tester.pumpAndSettle();
      expect(find.byType(SharedGoalsScreen), findsOneWidget);
      await tester.tap(find.text('Nueva meta'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), 'Ver el amanecer');
      await tester.pump();
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(find.text('1 cambio pendiente'), findsOneWidget);
      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();
      expect(find.text('Completadas'), findsOneWidget);
      await tester.tap(find.byTooltip('Opciones de la meta'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Editar'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField),
        'Ver el amanecer juntos',
      );
      await tester.pump();
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(find.text('Ver el amanecer juntos'), findsOneWidget);
      expect(find.text('Completadas'), findsOneWidget);
      await tester.tap(find.byTooltip('Opciones de la meta'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Borrar'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Borrar'));
      await tester.pumpAndSettle();
      expect(find.text('Todavía no hay metas.'), findsOneWidget);
    },
  );
}
