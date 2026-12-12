import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onlytwo/features/chat/chat_message.dart';
import 'package:onlytwo/features/chat/private_chat_controller.dart';
import 'package:onlytwo/features/chat/private_chat_screen.dart';
import 'package:onlytwo/features/couple/couple_activity.dart';
import 'package:onlytwo/features/home/couple_home_screen.dart';
import 'package:onlytwo/features/identity/local_identity_repository.dart';
import 'package:onlytwo/features/pairing/pairing_repository.dart';

import 'private_chat_test.dart' show pair, peer;

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('synchronizes moods with authenticated receipts and ignores an older update', () async {
    final a = peer('a');
    final b = peer('b');
    await pair(a, b);

    await a.setMood(CoupleMood.happy);
    final first = (await a.loadCoupleActivity()).own['']!.event;
    final old = (await a.prepareCoupleRetry(
      ChatTransport.sms,
      first.id,
      incoming: false,
    ))!;
    await a.setMood(CoupleMood.calm);
    final current = (await peer('a').loadCoupleActivity()).own['']!.event;
    final currentWire = (await a.prepareCoupleRetry(
      ChatTransport.sms,
      current.id,
      incoming: false,
    ))!;
    final retry = (await a.prepareCoupleRetry(
      ChatTransport.wifiDirect,
      current.id,
      incoming: false,
    ))!;

    expect(await b.acceptChatMessage(ChatTransport.sms, currentWire), isTrue);
    expect(await b.acceptChatMessage(ChatTransport.sms, old), isFalse);
    expect((await b.loadCoupleSummary()).activity.peerMood, CoupleMood.calm);
    expect(await b.loadChat(), isEmpty);

    await b.confirmCoupleReceiptSubmission(current.id);
    expect(await b.acceptChatMessage(ChatTransport.wifiDirect, retry), isFalse);
    final receipt = (await b.prepareCoupleRetry(
      ChatTransport.bluetooth,
      current.id,
      incoming: true,
    ))!;
    expect(
      await b.acceptChatMessage(ChatTransport.bluetooth, receipt),
      isFalse,
    );
    expect(await a.acceptChatMessage(ChatTransport.bluetooth, receipt), isTrue);
    expect(
      (await peer('a').loadCoupleSummary()).activity.ownMoodPending,
      isFalse,
    );
    expect(
      await a.prepareCoupleRetry(
        ChatTransport.sms,
        current.id,
        incoming: false,
      ),
      isNull,
    );
  });

  test(
    'a removed reaction stays removed and no activity escapes an archived link',
    () async {
      final a = peer('a');
      final b = peer('b');
      await pair(a, b);
      final message = await a.prepareChatMessage(ChatTransport.sms, 'Hola');
      await expectLater(
        a.setChatReaction(message.id, CoupleReaction.heart),
        throwsA(isA<TransportException>()),
      );
      expect(
        await b.acceptChatMessage(ChatTransport.sms, message.frame),
        isTrue,
      );
      await b.setChatReaction(message.id, CoupleReaction.heart);
      final first = (await b.loadCoupleActivity()).own[message.id]!.event;
      final old = (await b.prepareCoupleRetry(
        ChatTransport.sms,
        first.id,
        incoming: false,
      ))!;
      await b.setChatReaction(message.id, CoupleReaction.none);
      final removed = (await b.loadCoupleActivity()).own[message.id]!.event;
      final removal = (await b.prepareCoupleRetry(
        ChatTransport.sms,
        removed.id,
        incoming: false,
      ))!;
      expect(await a.acceptChatMessage(ChatTransport.sms, removal), isTrue);
      expect(await a.acceptChatMessage(ChatTransport.sms, old), isFalse);
      expect(
        (await a.loadCoupleActivity()).reactionFor(message.id, incoming: false),
        CoupleReaction.none,
      );
      expect((await peer('a').loadChat()).single.text, 'Hola');
      final archive = (await a.unlink()).archives.single;
      expect(archive.messages.single.id, message.id);
      expect((await a.loadCoupleActivity()).isEmpty, isTrue);
      expect(await a.acceptChatMessage(ChatTransport.sms, old), isFalse);
    },
  );

  test('the chat synchronization carries a reaction and its receipt', () async {
    final a = peer('a');
    final b = peer('b');
    await pair(a, b);
    final message = await a.prepareChatMessage(
      ChatTransport.wifiDirect,
      'Mensaje',
    );
    await b.acceptChatMessage(ChatTransport.wifiDirect, message.frame);
    final recipient = PrivateChatController(b, ChatTransport.wifiDirect);
    final author = PrivateChatController(a, ChatTransport.bluetooth);
    addTearDown(recipient.dispose);
    addTearDown(author.dispose);
    await recipient.react(message.id, CoupleReaction.hug);
    await recipient.synchronize((wire) async {
      await a.acceptChatMessage(ChatTransport.wifiDirect, wire);
    });
    expect(
      (await a.loadCoupleActivity()).reactionFor(message.id, incoming: false),
      CoupleReaction.hug,
    );

    await author.synchronize((wire) async {
      await b.acceptChatMessage(ChatTransport.bluetooth, wire);
    });
    expect((await b.loadCoupleActivity()).own[message.id]!.pending, isFalse);
  });

  testWidgets('sets the local mood from Inicio without a transport', (
    tester,
  ) async {
    final identity = LocalIdentityRepository(storageKey: 'identity.a');
    await tester.runAsync(() => pair(peer('a'), peer('b')));
    await tester.pumpWidget(
      MaterialApp(
        home: CoupleHomeScreen(
          identity: identity,
          repository: peer('a'),
          onChat: () {},
          onCouple: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Editar mi estado'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.spa_outlined), findsOneWidget);
    expect(find.byIcon(Icons.dark_mode_outlined), findsOneWidget);
    await tester.tap(find.text('Con calma'));
    await tester.pumpAndSettle();
    expect(find.text('Mi estado · Con calma'), findsOneWidget);
    expect(find.byIcon(Icons.spa_outlined), findsOneWidget);
    expect(
      find.text('Pendiente de sincronizar desde el chat.'),
      findsOneWidget,
    );
  });

  testWidgets(
    'chooses a reaction from the conversation before opening any transport',
    (tester) async {
      await tester.runAsync(() async {
        final a = peer('a');
        final b = peer('b');
        await pair(a, b);
        final sent = await a.prepareChatMessage(
          ChatTransport.sms,
          'Para reaccionar',
        );
        await b.acceptChatMessage(ChatTransport.sms, sent.frame);
      });
      await tester.pumpWidget(
        MaterialApp(home: PrivateChatScreen(repository: peer('b'))),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Reaccionar'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Me encanta'));
      await tester.pumpAndSettle();
      expect(find.text('❤️'), findsOneWidget);
    },
  );
}
