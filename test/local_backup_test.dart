import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onlytwo/features/backup/local_backup.dart';
import 'package:onlytwo/features/chat/chat_message.dart';
import 'package:onlytwo/features/identity/local_identity_repository.dart';
import 'package:onlytwo/features/pairing/pairing_repository.dart';
import 'package:onlytwo/features/timeline/relationship_milestone.dart';
import 'package:onlytwo/main.dart';

import 'private_chat_test.dart' show pair, peer;

const _password = 'prueba larga 2026';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test(
    'encrypts the snapshot and rejects wrong passwords and modified bytes',
    () async {
      const history = '{"format":"onlytwo-history-v1","relationships":[]}';
      expect(
        () => LocalBackup.encrypt(history, 'corta'),
        throwsFormatException,
      );
      final file = await LocalBackup.encrypt(history, _password);
      expect(latin1.decode(file), isNot(contains('relationships')));
      expect(await LocalBackup.decrypt(file, _password), history);
      await expectLater(
        LocalBackup.decrypt(file, 'otra frase de prueba'),
        throwsFormatException,
      );
      final modified = Uint8List.fromList(file);
      modified[modified.length - 1] ^= 1;
      await expectLater(
        LocalBackup.decrypt(modified, _password),
        throwsFormatException,
      );
      expect(
        () => LocalBackup.decrypt(Uint8List(20), _password),
        throwsFormatException,
      );
    },
  );

  test('exports content only and restores atomically without replacing an active relationship', () async {
    final a = peer('a');
    final b = peer('b');
    await pair(a, b);
    await a.saveGoal('Compartir una escapada');
    final older = (await a.unlink()).archives.single;
    expect(older.endedLocally, isTrue);
    await b.receive(await a.revocationNotice(older.relationshipId));
    await pair(a, b);
    final pending = await b.prepareChatMessage(
      ChatTransport.wifiDirect,
      'Una conversación',
    );
    await a.acceptChatMessage(ChatTransport.wifiDirect, pending.frame);
    await a.saveJournalEntry('Una entrada privada');
    final document = await a.exportHistory();
    final parsed = jsonDecode(document) as Map<String, dynamic>;
    final entries = parsed['relationships'] as List;
    expect(entries, hasLength(2));
    expect((entries.first as Map)['capturedWhileActive'], isTrue);
    expect((entries.last as Map)['noticeContext'], isNull);
    expect(document, isNot(contains('relationshipKey')));
    expect(document, isNot(contains('ephemeralSeed')));
    expect(document, isNot(contains('response')));
    expect(await a.restoreHistory(document), 0);

    final destination = peer('c');
    await pair(destination, peer('d'));
    await destination.enqueueChatMessage('Pendiente de la relación actual');
    final invalid = jsonEncode({
      ...parsed,
      'relationships': [...entries, {}],
    });
    await expectLater(
      destination.restoreHistory(invalid),
      throwsFormatException,
    );
    expect((await destination.load()).archives, isEmpty);
    final encrypted = await LocalBackup.encrypt(document, _password);
    final decrypted = await LocalBackup.decrypt(encrypted, _password);
    expect(await destination.restoreHistory(decrypted), 2);
    expect(await destination.restoreHistory(document), 0);
    expect((await destination.load()).stage, PairingStage.active);
    expect(
      (await destination.loadChat()).single.text,
      'Pendiente de la relación actual',
    );
    final archives = (await peer('c').load()).archives;
    final snapshot = archives.singleWhere(
      (archive) => archive.capturedWhileActive,
    );
    expect(snapshot.messages.single.text, 'Una conversación');
    expect(snapshot.messages.single.receiptPending, isFalse);
    expect(snapshot.journal.single.note.text, 'Una entrada privada');
    expect(
      snapshot.timeline.map((milestone) => milestone.kind),
      isNot(contains(MilestoneKind.unlinked)),
    );
    final recovered = archives.singleWhere(
      (archive) => archive.relationshipId == older.relationshipId,
    );
    expect(recovered.goals.single.details.title, 'Compartir una escapada');
    await expectLater(
      destination.revocationNotice(older.relationshipId),
      throwsA(isA<PairingException>()),
    );
  });

  testWidgets(
    'opens Datos y copias from Ajustes and exports after confirmation',
    (tester) async {
      await tester.runAsync(() async {
        final local = PairingRepository(identity: LocalIdentityRepository());
        await pair(local, peer('b'));
        await local.saveGoal('Un deseo exportado');
      });
      const channel = MethodChannel('onlytwo/backup_documents');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return call.method == 'save' ? true : null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      await tester.pumpWidget(const OnlyTwoApp());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ajustes'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Datos y copias'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Datos y copias'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Exportar datos en JSON'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(
        find.text('Cualquiera que abra el archivo podrá leer su contenido.'),
        findsOneWidget,
      );
      expect(calls, isEmpty);
      await tester.tap(find.text('Exportar'));
      await tester.pumpAndSettle();
      expect(calls.single.method, 'save');
      final args = calls.single.arguments as Map;
      expect(args['name'], 'OnlyTwo-datos.json');
      expect(
        utf8.decode(args['contents'] as Uint8List),
        contains('Un deseo exportado'),
      );
      expect(find.text('Exportación guardada.'), findsOneWidget);
      await tester.tap(find.text('Restaurar copia'));
      await tester.pumpAndSettle();
      expect(calls.last.method, 'open');
      expect(find.text('Abrir copia cifrada'), findsNothing);
    },
  );
}
