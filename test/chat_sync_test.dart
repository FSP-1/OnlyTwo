import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onlytwo/features/chat/chat_message.dart';
import 'package:onlytwo/features/chat/private_chat_controller.dart';
import 'package:onlytwo/features/chat/private_chat_screen.dart';
import 'package:onlytwo/features/chat/sync_control.dart';

import 'private_chat_test.dart' show pair, peer;

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('recovers the queue and a lost receipt without duplicating across transports', () async {
    final a = peer('a');
    final b = peer('b');
    await pair(a, b);
    await a.enqueueChatMessage('En cola');
    final id = (await peer('a').loadChat()).single.id;
    final first = (await a.prepareChatRetry(ChatTransport.sms, id))!;
    expect(await b.acceptChatMessage(ChatTransport.sms, first), isTrue);
    await a.confirmChatSubmission(id);
    expect((await a.loadChat()).single.state, ChatMessageState.submitted);
    expect((await peer('b').loadChat()).single.receiptPending, isTrue);

    expect(await b.prepareChatRetry(ChatTransport.wifiDirect, id), isNotNull);
    await b.confirmChatReceiptSubmission(id);
    expect((await b.loadChat()).single.receiptPending, isFalse);
    final retry = (await a.prepareChatRetry(ChatTransport.bluetooth, id))!;
    expect(await b.acceptChatMessage(ChatTransport.bluetooth, retry), isFalse);
    expect((await b.loadChat()).single.receiptPending, isTrue);
    final receipt = (await b.prepareChatRetry(ChatTransport.bluetooth, id))!;
    expect(
      await b.acceptChatMessage(ChatTransport.bluetooth, receipt),
      isFalse,
    );
    expect(await a.acceptChatMessage(ChatTransport.bluetooth, receipt), isTrue);
    expect(
      await a.acceptChatMessage(ChatTransport.bluetooth, receipt),
      isFalse,
    );
    expect(
      (await peer('a').loadChat()).single.state,
      ChatMessageState.delivered,
    );
    expect(await a.prepareChatRetry(ChatTransport.sms, id), isNull);
  });

  test(
    'leaves oversized messages pending and blocks retries after unlink',
    () async {
      final a = peer('a');
      final b = peer('b');
      await pair(a, b);
      await a.enqueueChatMessage('é' * 40);
      final id = (await a.loadChat()).single.id;
      expect(await a.prepareChatRetry(ChatTransport.sms, id), isNull);
      expect((await a.loadChat()).single.needsSync, isTrue);
      final frame = (await a.prepareChatRetry(ChatTransport.bluetooth, id))!;
      expect(await b.acceptChatMessage(ChatTransport.bluetooth, frame), isTrue);
      final receipt = (await b.prepareChatRetry(ChatTransport.bluetooth, id))!;
      final archive = (await a.unlink()).archives.single;
      expect(await a.prepareChatRetry(ChatTransport.bluetooth, id), isNull);
      expect(
        await a.acceptChatMessage(ChatTransport.bluetooth, receipt),
        isFalse,
      );
      expect(archive.messages.single.id, id);
    },
  );

  test(
    'an interrupted batch resumes and the peer keeps one copy of each message',
    () async {
      final a = peer('a');
      final b = peer('b');
      await pair(a, b);
      await a.enqueueChatMessage('Primero');
      await a.enqueueChatMessage('Segundo');
      final sender = PrivateChatController(a, ChatTransport.wifiDirect);
      addTearDown(sender.dispose);

      var attempts = 0;
      await expectLater(
        sender.synchronize((wire) async {
          if (++attempts == 2) throw StateError('Connection interrupted');
          await b.acceptChatMessage(ChatTransport.wifiDirect, wire);
        }),
        throwsStateError,
      );

      expect((await peer('a').loadChat()).map((entry) => entry.state), [
        ChatMessageState.submitted,
        ChatMessageState.unconfirmed,
      ]);
      await sender.synchronize((wire) async {
        await b.acceptChatMessage(ChatTransport.wifiDirect, wire);
      });
      final receiver = PrivateChatController(b, ChatTransport.bluetooth);
      addTearDown(receiver.dispose);
      final result = await receiver.synchronize((wire) async {
        await a.acceptChatMessage(ChatTransport.bluetooth, wire);
      });
      expect(result.sent, 2);
      expect((await b.loadChat()).map((entry) => entry.text), [
        'Primero',
        'Segundo',
      ]);
      expect(
        (await a.loadChat()).every(
          (entry) => entry.state == ChatMessageState.delivered,
        ),
        isTrue,
      );
    },
  );

  for (final transport in [ChatTransport.bluetooth, ChatTransport.wifiDirect]) {
    test(
      'exchanges both pending batches in role order over ${transport.name}',
      () async {
        final a = peer('a');
        final b = peer('b');
        await pair(a, b);
        await a.enqueueChatMessage('Primero A');
        await b.enqueueChatMessage('Después B');
        final chatA = PrivateChatController(a, transport);
        final chatB = PrivateChatController(b, transport);
        addTearDown(chatA.dispose);
        addTearDown(chatB.dispose);

        final wire = <({bool fromA, String frame})>[];
        Future<void> fromA(String frame) async =>
            wire.add((fromA: true, frame: frame));
        Future<void> fromB(String frame) async =>
            wire.add((fromA: false, frame: frame));

        // Both request sync before either has received a frame.
        await Future.wait([
          chatA.synchronizeNearby(fromA),
          chatB.synchronizeNearby(fromB),
        ]);
        final arrivals = <String>[];
        while (wire.isNotEmpty) {
          final next = wire.removeAt(0);
          if (next.fromA) {
            await chatB.receive(next.frame, reply: fromB);
          } else {
            await chatA.receive(next.frame, reply: fromA);
          }
          final target = next.fromA ? b : a;
          for (final entry in (await target.loadChat()).where(
            (entry) => entry.incoming,
          )) {
            if (!arrivals.contains(entry.text)) arrivals.add(entry.text);
          }
        }

        expect(arrivals, ['Primero A', 'Después B']);
        for (final repository in [a, b]) {
          final history = await repository.loadChat();
          expect(
            history.where((entry) => !entry.incoming).single.state,
            ChatMessageState.delivered,
          );
          expect(
            history.where((entry) => entry.incoming).single.receiptPending,
            isFalse,
          );
        }
      },
    );
  }

  testWidgets(
    'queues before opening a transport and shows delivered only after an ack',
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
      await tester.enterText(find.byType(TextField), 'Guardado sin radio');
      await tester.pump();
      await tester.tap(find.byTooltip('Enviar mensaje'));
      await tester.pumpAndSettle();
      expect(calls, isEmpty);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
      expect(find.text('Guardado sin radio'), findsOneWidget);

      await tester.tap(find.byTooltip('Buscar en el chat'));
      await tester.pumpAndSettle();
      final search = find.widgetWithText(TextField, 'Buscar en el chat');
      await tester.enterText(search, 'SIN RADIO');
      await tester.pumpAndSettle();
      expect(find.text('No hay mensajes que coincidan.'), findsNothing);
      expect(find.byKey(const ValueKey('chat-search-results')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('chat-search-results')),
          matching: find.text('Guardado sin radio'),
        ),
        findsOneWidget,
      );
      await tester.enterText(search, 'Sin coincidencia');
      await tester.pumpAndSettle();
      expect(find.text('No hay mensajes que coincidan.'), findsOneWidget);
      await tester.tap(find.byTooltip('Cerrar'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Configurar transporte'));
      await tester.pumpAndSettle();
      final transport = find.text('Wi-Fi Direct');
      await tester.tap(transport);
      await tester.pumpAndSettle();
      expect(find.text('Ajustes Wi-Fi'), findsNothing);
      await tester.tap(find.text('Configurar transporte'));
      await tester.pumpAndSettle();
      expect(find.text('Ajustes Wi-Fi'), findsOneWidget);
      await event('state', {'phase': 'ready', 'status': 'Listo'});
      expect(find.text('Ajustes Wi-Fi'), findsNothing);
      expect(find.text('Crear grupo'), findsNothing);
      expect(find.text('Buscar móviles'), findsNothing);
      final sync = find.text('Sincronizar');
      await tester.ensureVisible(sync);
      await tester.tap(sync);
      await tester.pumpAndSettle();
      expect(calls.last.method, 'send');
      expect(find.textContaining('Entregado'), findsNothing);

      final ready = await tester.runAsync(() async {
        final b = peer('b');
        final offer = await b.receiveChatFrame(
          ChatTransport.wifiDirect,
          calls.last.arguments as String,
        );
        expect(offer.control?.step, SyncStep.offer);
        return b.prepareSyncControl(
          ChatTransport.wifiDirect,
          offer.control!.next(SyncStep.ready),
        );
      });
      final beforeReady = calls.length;
      await event('received', ready);
      final receipt = await tester.runAsync(() async {
        final b = peer('b');
        expect(
          await b.acceptChatMessage(
            ChatTransport.wifiDirect,
            calls[beforeReady].arguments as String,
          ),
          isTrue,
        );
        final id = (await b.loadChat()).single.id;
        return b.prepareChatRetry(ChatTransport.wifiDirect, id);
      });
      await event('received', receipt);
      final bubble = find.text('Guardado sin radio');
      if (bubble.evaluate().isNotEmpty) await tester.ensureVisible(bubble);
      expect(find.textContaining('Entregado'), findsOneWidget);
      await event('state', {'phase': 'idle', 'status': 'Conexión cerrada'});
      expect(find.text('Configurar transporte'), findsOneWidget);
      expect(find.text('Ajustes Wi-Fi'), findsNothing);
    },
  );
}
