import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onlytwo/features/chat/chat_message.dart';
import 'package:onlytwo/features/chat/sync_control.dart';
import 'package:onlytwo/features/couple/couple_activity.dart';
import 'package:onlytwo/features/goals/shared_goal.dart';
import 'package:onlytwo/features/pairing/pairing_repository.dart';

import 'private_chat_test.dart' show pair, peer;

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  const transport = ChatTransport.wifiDirect;
  const target = 'de2ef054-5f33-4e16-a30f-eaa3f862a56f';
  const id = '0c5f9ae3-29c2-447d-abb4-a21efcb4a008';

  test('operation equality checks the complete payload', () {
    final event = CoupleEvent.goal(
      id: id,
      revision: 1,
      target: target,
      goalDetails: const GoalDetails('Viajar', completed: false),
    );
    expect(event.sameOperation(CoupleEvent.decode(event.encode())!), isTrue);
    expect(
      event.sameOperation(
        CoupleEvent.goal(
          id: id,
          revision: 1,
          target: target,
          goalDetails: const GoalDetails('Viajar', completed: true),
        ),
      ),
      isFalse,
    );
  });

  test('requeues a lost receipt and ignores it for a newer revision', () async {
    final a = peer('a');
    var b = peer('b');
    await pair(a, b);

    Future<String> frame(
      PairingRepository repository,
      String id, {
      required bool incoming,
    }) async => (await repository.prepareCoupleRetry(
      transport,
      id,
      incoming: incoming,
    ))!;

    await a.saveGoal('Viajar');
    final original = (await a.loadCoupleActivity()).own.values.single.event;
    expect(
      await b.acceptChatMessage(
        transport,
        await frame(a, original.id, incoming: false),
      ),
      isTrue,
    );

    await frame(b, original.id, incoming: true);
    await b.confirmCoupleReceiptSubmission(original.id);
    // The local send succeeded but the other mobile never received the receipt.
    b = peer('b');
    expect((await b.loadCoupleActivity()).peer.values.single.pending, isFalse);
    expect(
      await b.acceptChatMessage(
        transport,
        await frame(a, original.id, incoming: false),
      ),
      isFalse,
    );
    expect((await b.loadGoals()).goals.single.details.title, 'Viajar');
    expect((await b.loadCoupleActivity()).peer.values.single.pending, isTrue);

    final lateReceipt = await frame(b, original.id, incoming: true);
    await a.saveGoal('Viajar a Lisboa', id: original.target);
    final reopened = peer('a');
    expect(await reopened.acceptChatMessage(transport, lateReceipt), isFalse);
    expect((await reopened.loadGoals()).pending, 1);
    expect(
      (await reopened.loadGoals()).goals.single.details.title,
      'Viajar a Lisboa',
    );
  });

  test(
    'control frames persist replay protection without notifying observers',
    () async {
      final a = peer('a');
      final b = peer('b');
      await pair(a, b);
      final notifications = <RelationshipChange>[];
      final sender = a.changes.listen(notifications.add);
      final receiver = b.changes.listen(notifications.add);
      addTearDown(sender.cancel);
      addTearDown(receiver.cancel);

      final wire = await a.prepareSyncControl(
        transport,
        SyncControl.create(SyncStep.offer),
      );
      expect(
        (await b.receiveChatFrame(transport, wire)).control?.step,
        SyncStep.offer,
      );
      expect(
        (await peer('b').receiveChatFrame(transport, wire)).control,
        isNull,
      );
      expect(notifications, isEmpty);
    },
  );
}
