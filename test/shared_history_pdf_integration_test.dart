import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onlytwo/features/backup/local_backup_screen.dart';
import 'package:onlytwo/features/chat/chat_message.dart';

import 'private_chat_test.dart' show pair, peer;
import 'shared_album_test.dart' show sampleAlbumJpeg;

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  testWidgets(
    'exports the chosen archived relationship through the document picker',
    (tester) async {
      await tester.runAsync(() async {
        final a = peer('a');
        final b = peer('b');
        await pair(a, b);
        await a.saveCalendarEvent(DateTime(2026, 12, 19), 'Cita de Córdoba');
        await a.saveGoal('Viajar a Málaga');
        await a.addAlbumPhoto(sampleAlbumJpeg, 'Recuerdo con fotografía');
        await a.savePrivateJournalEntry('SECRETO LOCAL');
        await a.enqueueChatMessage('MENSAJE EN COLA');
        const transport = ChatTransport.wifiDirect;
        final incoming = await b.prepareChatMessage(
          transport,
          'Conversación recibida',
        );
        await a.acceptChatMessage(transport, incoming.frame);
        for (var index = 1; index <= 26; index++) {
          await a.saveJournalEntry(
            'Capítulo $index. Una entrada compartida sobre nuestra historia.',
          );
        }
        await a.unlink();
        await pair(a, peer('c'));
        await a.saveJournalEntry('OTRA RELACIÓN');
      });

      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const channel = MethodChannel('onlytwo/backup_documents');
      Map<Object?, Object?>? saved;
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'save');
        saved = call.arguments as Map<Object?, Object?>;
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      await tester.pumpWidget(
        MaterialApp(home: LocalBackupScreen(repository: peer('a'))),
      );
      await tester.tap(find.text('Exportar historial en PDF'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(saved, isNull);
      await tester.tap(find.byType(DropdownButton<int>));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.tap(find.textContaining('Relación archivada').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.tap(find.text('Exportar PDF'));
      for (var index = 0; index < 60 && saved == null; index++) {
        await tester.pump(const Duration(milliseconds: 20));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
      }
      await tester.pumpAndSettle();
      expect(find.text('PDF guardado.'), findsOneWidget);
      expect(saved!['name'], 'OnlyTwo-historial.pdf');
      final bytes = saved!['contents'] as Uint8List;
      final structure = latin1.decode(bytes);
      expect(structure.startsWith('%PDF-'), isTrue);
      expect(RegExp(r'/Subtype\s*/Image\b').hasMatch(structure), isTrue);
      expect(
        RegExp(r'/Type\s*/Page\b').allMatches(structure).length,
        greaterThan(1),
      );

      const fixture = String.fromEnvironment('ONLYTWO_PDF_TEST_OUTPUT');
      if (fixture.isNotEmpty) {
        await tester.runAsync(() => File(fixture).writeAsBytes(bytes));
      }
    },
  );
}
