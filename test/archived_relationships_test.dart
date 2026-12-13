import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onlytwo/features/chat/chat_message.dart';
import 'package:onlytwo/features/couple/couple_activity.dart';
import 'package:onlytwo/features/pairing/pairing_repository.dart';
import 'package:onlytwo/features/pairing/pairing_screen.dart';

import 'private_chat_test.dart' show pair, peer;

const _transport = ChatTransport.wifiDirect;

Future<String> _receiveAndReact(
  PairingRepository local,
  PairingRepository remote,
  String text,
) async {
  final incoming = await remote.prepareChatMessage(_transport, text);
  expect(await local.acceptChatMessage(_transport, incoming.frame), isTrue);
  await local.setChatReaction(incoming.id, CoupleReaction.heart);
  return incoming.id;
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('restores archived reactions and keeps the archive out of a new relationship', () async {
    final a = peer('a');
    final b = peer('b');
    await pair(a, b);
    final id = await _receiveAndReact(a, b, 'Del primer vínculo');
    final delayed = await b.prepareChatMessage(_transport, 'Llegó tarde');
    final archive = (await a.unlink()).archives.single;
    expect(archive.reactions, {id: CoupleReaction.heart});
    final restored = (await peer('a').load()).archives.single;
    expect(restored.reactions, archive.reactions);
    expect(restored.messages.single.text, 'Del primer vínculo');
    await b.receive(await a.revocationNotice(archive.relationshipId));

    final c = peer('c');
    await pair(a, c);
    expect(await a.acceptChatMessage(_transport, delayed.frame), isFalse);
    expect(await a.loadChat(), isEmpty);
    expect((await a.loadCoupleActivity()).isEmpty, isTrue);
    final newMessage = await c.prepareChatMessage(
      _transport,
      'Del segundo vínculo',
    );
    expect(await a.acceptChatMessage(_transport, newMessage.frame), isTrue);
    expect((await a.load()).archives.single.messages.single.id, id);
  });

  test('reads earlier archives without a reactions field', () async {
    final a = peer('a');
    final b = peer('b');
    await pair(a, b);
    await _receiveAndReact(a, b, 'Mensaje antiguo');
    await a.unlink();
    const storage = FlutterSecureStorage();
    const key = 'pairing.a';
    final stored =
        jsonDecode((await storage.read(key: key))!) as Map<String, dynamic>;
    (stored['archives'] as List).single.remove('reactions');
    await storage.write(key: key, value: jsonEncode(stored));
    final restored = (await peer('a').load()).archives.single;
    expect(restored.reactions, isEmpty);
    expect(restored.messages.single.text, 'Mensaje antiguo');
  });

  testWidgets(
    'opens one archived relationship and displays a read-only conversation',
    (tester) async {
      late String olderId;
      late String newerId;
      await tester.runAsync(() async {
        final a = peer('a');
        final b = peer('b');
        await pair(a, b);
        await _receiveAndReact(a, b, 'Conversación anterior');
        final older = (await a.unlink()).archives.single;
        olderId = older.relationshipId;
        await b.receive(await a.revocationNotice(olderId));
        final c = peer('c');
        await pair(a, c);
        await _receiveAndReact(a, c, 'Conversación reciente');
        final archives = (await a.unlink()).archives;
        newerId = archives.first.relationshipId;
      });
      String? copied;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        const MethodChannel('onlytwo/sensitive_clipboard'),
        (call) async {
          if (call.method == 'copy') {
            copied = call.arguments as String;
          }
          return null;
        },
      );
      addTearDown(
        () => messenger.setMockMethodCallHandler(
          const MethodChannel('onlytwo/sensitive_clipboard'),
          null,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(home: PairingScreen(repository: peer('a'))),
      );
      await tester.pumpAndSettle();
      final index = find.text('Relaciones archivadas');
      await tester.scrollUntilVisible(
        index,
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(index);
      await tester.pumpAndSettle();
      final newer = find.byKey(ValueKey(newerId));
      final older = find.byKey(ValueKey(olderId));
      expect(
        tester.getTopLeft(newer).dy,
        lessThan(tester.getTopLeft(older).dy),
      );
      await tester.tap(older);
      await tester.pumpAndSettle();
      expect(find.textContaining('Solo lectura'), findsOneWidget);
      await tester.tap(find.text('Copiar aviso de desvinculación'));
      await tester.pumpAndSettle();
      expect(copied, isNotNull);
      await tester.tap(find.text('Conversación archivada'));
      await tester.pumpAndSettle();
      expect(find.text('Conversación anterior'), findsOneWidget);
      expect(find.text('Conversación reciente'), findsNothing);
      expect(find.text(CoupleReaction.heart.emoji), findsOneWidget);
      expect(find.byTooltip('Reaccionar'), findsNothing);
      expect(find.byType(TextField), findsNothing);
    },
  );
}
