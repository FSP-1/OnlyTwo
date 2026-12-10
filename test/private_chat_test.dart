import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onlytwo/features/chat/chat_message.dart';
import 'package:onlytwo/features/chat/private_chat_screen.dart';
import 'package:onlytwo/features/identity/local_identity_repository.dart';
import 'package:onlytwo/features/pairing/pairing_repository.dart';

PairingRepository peer(String name) => PairingRepository(
  identity: LocalIdentityRepository(storageKey: 'identity.$name'),
  storageKey: 'pairing.$name',
);

Future<void> pair(PairingRepository a, PairingRepository b) async {
  final invitation = await a.begin();
  final response = await b.receive(invitation.outgoing!);
  await a.receive(response.outgoing!);
  final proofA = await a.approve();
  final proofB = await b.approve();
  await a.receive(proofB.outgoing!);
  await b.receive(proofA.outgoing!);
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test(
    'one authenticated conversation survives reopening and changing transport',
    () async {
      final a = peer('a');
      final b = peer('b');
      await pair(a, b);

      final sms = await a.prepareChatMessage(ChatTransport.sms, 'Hola 💛');
      expect(sms.frame, startsWith('OC5:'));
      expect(sms.frame, isNot(contains('Hola')));
      expect(
        (await peer('a').loadChat()).single.state,
        ChatMessageState.unconfirmed,
      );
      await a.confirmChatSubmission(sms.id);
      expect(await b.openSms(sms.frame), isNull);
      expect(
        await b.acceptChatMessage(ChatTransport.bluetooth, sms.frame),
        isFalse,
      );
      expect(await b.acceptChatMessage(ChatTransport.sms, sms.frame), isTrue);
      expect(
        await peer('b').acceptChatMessage(ChatTransport.sms, sms.frame),
        isFalse,
      );

      final diagnostic = await a.sealWifiDirect('Solo diagnóstico');
      expect(
        await b.acceptChatMessage(ChatTransport.wifiDirect, diagnostic),
        isFalse,
      );
      expect(await b.openWifiDirect(diagnostic), 'Solo diagnóstico');
      final reply = await b.prepareChatMessage(
        ChatTransport.bluetooth,
        'Te leo',
      );
      expect(
        await a.acceptChatMessage(ChatTransport.bluetooth, reply.frame),
        isTrue,
      );
      final third = await a.prepareChatMessage(
        ChatTransport.wifiDirect,
        'Hasta luego',
      );
      expect(
        await b.acceptChatMessage(ChatTransport.wifiDirect, third.frame),
        isTrue,
      );

      final history = await peer('a').loadChat();
      expect(history.map((message) => message.text), [
        'Hola 💛',
        'Te leo',
        'Hasta luego',
      ]);
      expect(history.map((message) => message.state), [
        ChatMessageState.submitted,
        ChatMessageState.received,
        ChatMessageState.unconfirmed,
      ]);
      expect((await peer('b').loadChat()).map((message) => message.id), [
        sms.id,
        reply.id,
        third.id,
      ]);
    },
  );

  test(
    'limits SMS by UTF-8 bytes and keeps the failed submission unconfirmed',
    () async {
      final a = peer('a');
      final b = peer('b');
      await pair(a, b);
      final maxText = '${'é' * 26}a';
      final message = await a.prepareChatMessage(ChatTransport.sms, maxText);
      expect(message.frame, hasLength(160));
      await expectLater(
        a.prepareChatMessage(ChatTransport.sms, 'é' * 27),
        throwsA(isA<TransportException>()),
      );
      await expectLater(
        a.prepareChatMessage(ChatTransport.sms, ' '),
        throwsA(isA<TransportException>()),
      );
      expect(
        (await peer('a').loadChat()).single.state,
        ChatMessageState.unconfirmed,
      );
    },
  );

  test(
    'archives old chat and rejects messages from a revoked relationship',
    () async {
      final a = peer('a');
      final b = peer('b');
      await pair(a, b);
      final message = await a.prepareChatMessage(
        ChatTransport.wifiDirect,
        'Historial anterior',
      );
      expect(
        await b.acceptChatMessage(ChatTransport.wifiDirect, message.frame),
        isTrue,
      );
      final archive = (await a.unlink()).archives.single;
      expect(archive.messages.single.text, 'Historial anterior');
      await a.confirmChatSubmission(message.id);
      expect(
        (await a.load()).archives.single.messages.single.state,
        ChatMessageState.unconfirmed,
      );
      await b.receive(await a.revocationNotice(archive.relationshipId));
      expect(
        await b.acceptChatMessage(ChatTransport.wifiDirect, message.frame),
        isFalse,
      );
      await pair(a, b);
      expect(await peer('b').loadChat(), isEmpty);
      expect(
        (await peer('b').load()).archives.single.messages.single.id,
        message.id,
      );
      expect(
        await b.acceptChatMessage(ChatTransport.wifiDirect, message.frame),
        isFalse,
      );
    },
  );

  testWidgets(
    'opens the private conversation, sends ciphertext and shows authenticated replies',
    (tester) async {
      await tester.runAsync(() => pair(peer('a'), peer('b')));
      const channel = MethodChannel('onlytwo/wifi_direct');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      Future<void> event(String method, Object? args) async {
        await messenger.handlePlatformMessage(
          channel.name,
          const StandardMethodCodec().encodeMethodCall(
            MethodCall(method, args),
          ),
          null,
        );
        await tester.pumpAndSettle();
      }

      await tester.pumpWidget(
        MaterialApp(home: PrivateChatScreen(repository: peer('a'))),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Wi-Fi Direct'));
      await tester.pumpAndSettle();
      expect(find.text('Chat · Wi-Fi Direct'), findsOneWidget);
      await tester.tap(find.text('Crear grupo'));
      await tester.pumpAndSettle();
      expect(calls.map((call) => call.method), ['permission', 'host']);
      await event('state', {
        'phase': 'ready',
        'status': 'Conexión Wi-Fi Direct lista.',
      });

      await tester.enterText(find.byType(TextField), 'Mensaje de ida');
      final send = find.text('Enviar por Wi-Fi Direct');
      await tester.ensureVisible(send);
      await tester.tap(send);
      await tester.pumpAndSettle();
      final wire = calls.last.arguments as String;
      expect(wire, startsWith('OC7:'));
      expect(wire, isNot(contains('Mensaje de ida')));
      expect(find.textContaining('Aceptado por el transporte'), findsOneWidget);

      final reply = await tester.runAsync(() async {
        final b = peer('b');
        expect(
          await b.acceptChatMessage(ChatTransport.wifiDirect, wire),
          isTrue,
        );
        return b.prepareChatMessage(
          ChatTransport.wifiDirect,
          'Vuelta autenticada',
        );
      });
      await event('received', reply!.frame);
      expect(find.text('Vuelta autenticada'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Chat privado'), findsOneWidget);
      expect(find.text('Vuelta autenticada'), findsOneWidget);
      expect(calls.last.method, 'stop');
    },
  );
}
