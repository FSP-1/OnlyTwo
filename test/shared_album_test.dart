import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onlytwo/features/album/shared_album_screen.dart';
import 'package:onlytwo/features/chat/private_chat_controller.dart';
import 'package:onlytwo/features/chat/chat_message.dart';
import 'package:onlytwo/features/pairing/pairing_repository.dart';

import 'private_chat_test.dart' show pair, peer;

final sampleAlbumJpeg = base64Decode(
  '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRofHh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/2wBDAQkJCQwLDBgNDRgyIRwhMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjL/wAARCAACAAIDASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwD1Siiisz3D/9k=',
);

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test(
    'recovers fragments across transports and waits for every receipt',
    () async {
      final sender = peer('a');
      final receiver = peer('b');
      await pair(sender, receiver);
      await sender.addAlbumPhoto(sampleAlbumJpeg, 'Un día juntos');
      final events = (await sender.loadCoupleActivity()).own.values
          .map((entry) => entry.event)
          .toList();
      expect(events.length, 2);
      final sms = PrivateChatController(sender, ChatTransport.sms);
      addTearDown(sms.dispose);
      final held = await sms.synchronize(
        (_) async => fail('Album sent via SMS'),
      );
      expect(held.albumHeld, isTrue);
      expect(
        await sender.prepareCoupleRetry(
          ChatTransport.sms,
          events.last.id,
          incoming: false,
        ),
        isNull,
      );

      final last = (await sender.prepareCoupleRetry(
        ChatTransport.bluetooth,
        events.last.id,
        incoming: false,
      ))!;
      expect(
        await receiver.acceptChatMessage(ChatTransport.bluetooth, last),
        isFalse,
      );
      expect((await peer('b').loadAlbum()).photos, isEmpty);
      final receipt = (await receiver.prepareCoupleRetry(
        ChatTransport.bluetooth,
        events.last.id,
        incoming: true,
      ))!;
      expect(
        await sender.acceptChatMessage(ChatTransport.bluetooth, receipt),
        isTrue,
      );
      expect((await sender.loadAlbum()).pending, 1);

      final first = (await sender.prepareCoupleRetry(
        ChatTransport.wifiDirect,
        events.first.id,
        incoming: false,
      ))!;
      expect(
        await receiver.acceptChatMessage(ChatTransport.wifiDirect, first),
        isTrue,
      );
      expect(
        await receiver.acceptChatMessage(ChatTransport.wifiDirect, first),
        isFalse,
      );
      final received = (await peer('b').loadAlbum()).photos.single;
      expect(received.image, sampleAlbumJpeg);
      expect(received.caption, 'Un día juntos');
      expect(received.incoming, isTrue);

      final firstReceipt = (await receiver.prepareCoupleRetry(
        ChatTransport.wifiDirect,
        events.first.id,
        incoming: true,
      ))!;
      expect(
        await sender.acceptChatMessage(ChatTransport.wifiDirect, firstReceipt),
        isTrue,
      );
      expect((await peer('a').loadAlbum()).pending, 0);
      expect(
        (await receiver.unlink()).archives.single.photos.single.id,
        received.id,
      );
      expect(
        (await peer('b').load()).archives.single.photos.single.image,
        sampleAlbumJpeg,
      );
      expect((await peer('b').loadAlbum()).photos, isEmpty);
    },
  );

  test('owner removal supersedes delayed fragments and archives complete photos only', () async {
    final sender = peer('a');
    final receiver = peer('b');
    await pair(sender, receiver);
    final invalid = Uint8List.fromList(sampleAlbumJpeg);
    final frame = invalid.indexOf(0xc0);
    invalid[frame + 4] = 2;
    await expectLater(
      sender.addAlbumPhoto(invalid, ''),
      throwsA(isA<TransportException>()),
    );
    await expectLater(
      sender.addAlbumPhoto(sampleAlbumJpeg, 'é' * 41),
      throwsA(isA<TransportException>()),
    );
    await sender.addAlbumPhoto(sampleAlbumJpeg, 'Para quitar');
    final photo = (await sender.loadAlbum()).photos.single;
    await expectLater(
      receiver.removeAlbumPhoto(photo.id),
      throwsA(isA<TransportException>()),
    );

    final events = (await sender.loadCoupleActivity()).own.values
        .map((entry) => entry.event.id)
        .toList();
    final partial = (await sender.prepareCoupleRetry(
      ChatTransport.bluetooth,
      events.first,
      incoming: false,
    ))!;
    final delayed = (await sender.prepareCoupleRetry(
      ChatTransport.wifiDirect,
      events.last,
      incoming: false,
    ))!;
    await receiver.acceptChatMessage(ChatTransport.bluetooth, partial);
    await sender.removeAlbumPhoto(photo.id);
    final tombstone =
        (await sender.loadCoupleActivity()).own.values.single.event;
    final removal = (await sender.prepareCoupleRetry(
      ChatTransport.bluetooth,
      tombstone.id,
      incoming: false,
    ))!;
    expect(
      await receiver.acceptChatMessage(ChatTransport.bluetooth, removal),
      isTrue,
    );
    expect(
      await receiver.acceptChatMessage(ChatTransport.wifiDirect, delayed),
      isFalse,
    );
    expect((await receiver.loadAlbum()).photos, isEmpty);

    await sender.addAlbumPhoto(sampleAlbumJpeg, 'Incompleta al archivar');
    final fragment = (await sender.loadCoupleActivity()).own.values
        .firstWhere((entry) => entry.event.albumPart != null)
        .event;
    final incomplete = (await sender.prepareCoupleRetry(
      ChatTransport.bluetooth,
      fragment.id,
      incoming: false,
    ))!;
    await receiver.acceptChatMessage(ChatTransport.bluetooth, incomplete);
    expect((await receiver.unlink()).archives.single.photos, isEmpty);
  });

  testWidgets('picks a photo with a caption and shows it queued', (
    tester,
  ) async {
    await tester.runAsync(() => pair(peer('a'), peer('b')));
    final repository = peer('a');
    const picker = MethodChannel('onlytwo/album_picker');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(picker, (call) async {
      expect(call.method, 'pick');
      return sampleAlbumJpeg;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(picker, null));
    await tester.pumpWidget(
      MaterialApp(home: SharedAlbumScreen(repository: repository)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Añadir foto'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.enterText(find.byType(TextField), 'Nuestro viaje');
    await tester.tap(find.text('Guardar foto'));
    await tester.pumpAndSettle();
    expect(find.text('Nuestro viaje'), findsOneWidget);
    expect(find.text('1 cambio pendiente'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
  });
}
