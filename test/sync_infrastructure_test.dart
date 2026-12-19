import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onlytwo/features/chat/chat_message.dart';
import 'package:onlytwo/features/chat/private_chat_controller.dart';

import 'private_chat_test.dart' show pair, peer;
import 'support/sync_scenario.dart';

void main() {
  test('seeded messages converge between two linked repositories', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final a = peer('a');
    final b = peer('b');
    await pair(a, b);

    final messagesA = syntheticMessages(seed: 39, count: 8, author: 'A');
    final messagesB = syntheticMessages(seed: 40, count: 5, author: 'B');
    expect(syntheticMessages(seed: 39, count: 8, author: 'A'), messagesA);
    for (final message in messagesA) {
      await a.enqueueChatMessage(message);
    }
    for (final message in messagesB) {
      await b.enqueueChatMessage(message);
    }

    const transport = ChatTransport.wifiDirect;
    final chatA = PrivateChatController(a, transport);
    final chatB = PrivateChatController(b, transport);
    addTearDown(chatA.dispose);
    addTearDown(chatB.dispose);
    final link = SimulatedNearbyLink(chatA, chatB);

    await Future.wait([
      chatA.synchronizeNearby(link.fromA),
      chatB.synchronizeNearby(link.fromB),
    ]);
    await link.drain(frameLimit: 100);

    final historyA = await peer('a').loadChat();
    final historyB = await peer('b').loadChat();
    expect(
      historyA.map((message) => message.id),
      unorderedEquals(historyB.map((message) => message.id)),
    );
    expect(
      historyA.map((message) => message.text),
      unorderedEquals([...messagesA, ...messagesB]),
    );
    expect(
      historyB.map((message) => message.text),
      unorderedEquals([...messagesA, ...messagesB]),
    );
    for (final history in [historyA, historyB]) {
      for (final message in history) {
        expect(
          message.state,
          message.incoming
              ? ChatMessageState.received
              : ChatMessageState.delivered,
        );
        expect(message.receiptPending, isFalse);
      }
    }
  });
}
