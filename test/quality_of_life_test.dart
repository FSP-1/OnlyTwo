import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onlytwo/features/chat/chat_message.dart';
import 'package:onlytwo/features/chat/private_chat_controller.dart';
import 'package:onlytwo/features/identity/local_identity_repository.dart';
import 'package:onlytwo/features/pairing/pairing_repository.dart';
import 'package:onlytwo/main.dart';

import 'private_chat_test.dart' show pair, peer;

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test(
    'counts visible characters and checks the transport capacity separately',
    () {
      const combined = 'e\u0301👨‍👩‍👧‍👦';
      expect(combined.characters.length, 2);
      expect(chatTextError(combined, ChatTransport.sms.maxTextBytes), isNull);
      expect(
        chatTextError('a' * 54, ChatTransport.sms.maxTextBytes),
        contains('caracteres'),
      );
      expect(
        chatTextError('é' * 30, ChatTransport.sms.maxTextBytes),
        contains('Acorta'),
      );
    },
  );

  test('automatic SMS submits unconfirmed text once and leaves manual retry available', () async {
    final a = peer('a');
    final b = peer('b');
    await pair(a, b);
    await a.enqueueChatMessage('En cola');
    final chat = PrivateChatController(a, ChatTransport.sms);
    addTearDown(chat.dispose);
    expect(await chat.hasPendingAutomaticSync(), isTrue);
    expect((await chat.synchronize((_) async {}, automatic: true)).sent, 1);
    expect(await chat.hasPendingAutomaticSync(), isFalse);
    expect(
      (await chat.synchronize(
        (_) async => fail('Repeated an SMS'),
        automatic: true,
      )).sent,
      0,
    );
    expect((await chat.synchronize((_) async {})).sent, 1);
  });

  testWidgets('keeps Wi-Fi Direct across tabs and retries pending work only', (
    tester,
  ) async {
    late PairingRepository b;
    await tester.runAsync(() async {
      final a = PairingRepository(identity: LocalIdentityRepository());
      b = peer('b');
      await pair(a, b);
      await a.enqueueChatMessage('En espera');
    });
    const channel = MethodChannel('onlytwo/wifi_direct');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var stops = 0;
    final sends = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'stop') stops++;
      if (call.method == 'send') {
        sends.add(call.arguments as String);
        if (sends.length == 1) throw PlatformException(code: 'offline');
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    Future<void> event(String method, Object? args) async {
      await messenger.handlePlatformMessage(
        channel.name,
        const StandardMethodCodec().encodeMethodCall(MethodCall(method, args)),
        null,
      );
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(const OnlyTwoApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chat'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Wi-Fi Direct'),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Wi-Fi Direct'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 20));
    expect(sends, isEmpty);
    await event('state', {'phase': 'ready', 'status': 'Listo'});
    expect(find.text('Pareja conectada'), findsOneWidget);
    await tester.tap(find.text('Inicio'));
    await tester.pumpAndSettle();
    expect(find.text('Pareja conectada'), findsOneWidget);
    expect(stops, 0);
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(sends, hasLength(1));
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(sends, hasLength(2));

    final ack = await tester.runAsync(() async {
      await b.acceptChatMessage(ChatTransport.wifiDirect, sends.last);
      return b.prepareChatRetry(
        ChatTransport.wifiDirect,
        (await b.loadChat()).single.id,
      );
    });
    await event('received', ack);
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();
    expect(sends, hasLength(2));
    await tester.tap(find.text('Chat'));
    await tester.pumpAndSettle();
    expect(find.text('Chat · Wi-Fi Direct'), findsOneWidget);
    expect(find.textContaining('Entregado'), findsOneWidget);
    final input = find.byType(TextField);
    await tester.scrollUntilVisible(
      input,
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(input, 'e\u0301👨‍👩‍👧‍👦');
    await tester.pumpAndSettle();
    expect(find.text('2/1008 caracteres'), findsOneWidget);
    await tester.tap(find.text('Desconectar'));
    await tester.pumpAndSettle();
    expect(find.text('Chat privado'), findsOneWidget);
    expect(stops, 1);
    await tester.pump(const Duration(seconds: 30));
    expect(sends, hasLength(2));
  });

  testWidgets('puts the reaction control to the right of message metadata', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final a = PairingRepository(identity: LocalIdentityRepository());
      final b = peer('b');
      await pair(a, b);
      final sent = await b.prepareChatMessage(
        ChatTransport.bluetooth,
        'Un mensaje',
      );
      await a.acceptChatMessage(ChatTransport.bluetooth, sent.frame);
    });
    await tester.pumpWidget(const OnlyTwoApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chat'));
    await tester.pumpAndSettle();
    final reaction = find.byTooltip('Reaccionar');
    final status = find.textContaining('Recibido');
    final message = find.text('Un mensaje');
    expect(
      tester.getCenter(reaction).dx,
      greaterThan(tester.getCenter(status).dx),
    );
    expect(
      tester.getBottomRight(reaction).dy,
      greaterThan(tester.getTopLeft(message).dy),
    );
  });
}
