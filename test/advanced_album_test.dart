import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onlytwo/features/album/shared_album_screen.dart';
import 'package:onlytwo/features/chat/chat_message.dart';

import 'private_chat_test.dart' show pair, peer;
import 'shared_album_test.dart' show sampleAlbumJpeg;

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('organizes received photos locally and cleans up references on remote deletion', () async {
    final a = peer('a');
    final b = peer('b');
    await pair(a, b);
    await a.addAlbumPhoto(sampleAlbumJpeg, 'Viaje');
    final photo = (await a.loadAlbum()).photos.single;
    const transport = ChatTransport.wifiDirect;

    Future<void> transfer() async {
      final entries = (await a.loadCoupleActivity()).own.values;
      for (final entry in entries) {
        final wire = await a.prepareCoupleRetry(
          transport,
          entry.event.id,
          incoming: false,
        );
        if (wire != null) await b.acceptChatMessage(transport, wire);
      }
    }

    await transfer();
    await b.saveAlbumCollection('Vacaciones', {photo.id});
    await b.setAlbumFavorite(photo.id, true);

    final stored = await peer('b').loadAlbum();
    expect(stored.pending, 0);
    expect(stored.photos.single.id, photo.id);
    expect(stored.organization.favorites, {photo.id});
    expect(stored.organization.collections.single.photoIds, {photo.id});
    expect((await a.loadAlbum()).organization.isEmpty, isTrue);

    await a.removeAlbumPhoto(photo.id);
    await transfer();
    final archive = (await b.unlink()).archives.single;
    expect(archive.photos, isEmpty);
    expect(archive.albumOrganization.favorites, isEmpty);
    final persisted = (await peer(
      'b',
    ).load()).archives.single.albumOrganization;
    expect(persisted.collections.single.name, 'Vacaciones');
    expect(persisted.collections.single.photoIds, isEmpty);
  });

  testWidgets(
    'creates an album, filters favorites and opens the zoomable viewer',
    (tester) async {
      await tester.runAsync(() async {
        final a = peer('a');
        await pair(a, peer('b'));
        await a.addAlbumPhoto(sampleAlbumJpeg, 'Playa');
        await a.addAlbumPhoto(sampleAlbumJpeg, 'Montaña');
      });
      final a = peer('a');
      await tester.pumpWidget(
        MaterialApp(home: SharedAlbumScreen(repository: a)),
      );
      await tester.pumpAndSettle();

      Future<void> tap(Finder finder) async {
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      final beach = find.ancestor(
        of: find.text('Playa'),
        matching: find.byType(Card),
      );
      await tap(
        find.descendant(
          of: beach,
          matching: find.byTooltip('Añadir a favoritos'),
        ),
      );
      await tap(find.text('Favoritos'));
      expect(find.text('Playa'), findsOneWidget);
      final captionTile = find.ancestor(
        of: find.text('Playa'),
        matching: find.byType(ListTile),
      );
      expect(
        (tester.widget<ListTile>(captionTile).subtitle! as Text).maxLines,
        1,
      );
      await tap(find.byType(Image));
      expect(find.byType(InteractiveViewer), findsOneWidget);
      Navigator.of(tester.element(find.byType(InteractiveViewer))).pop();
      await tester.pumpAndSettle();

      await tap(find.text('Álbumes'));
      await tap(find.text('Crear álbum'));
      await tester.enterText(find.byType(TextFormField), 'Verano');
      await tester.pumpAndSettle();
      await tap(find.text('Guardar'));
      await tap(find.text('Verano'));
      await tap(find.text('Añadir fotos'));
      expect(find.byType(GridView), findsOneWidget);
      final checks = find.byType(Checkbox);
      expect(checks, findsNWidgets(2));
      await tap(checks.first);
      await tap(checks.last);
      await tap(find.text('Añadir selección (2)'));
      expect(find.text('Playa'), findsOneWidget);
      expect((await a.loadAlbum()).photos, hasLength(2));

      const channel = MethodChannel('onlytwo/album_picker');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'pickMultiple');
        return [sampleAlbumJpeg, sampleAlbumJpeg];
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tap(find.text('Añadir fotos'));
      await tap(find.text('Importar del móvil'));
      final imported = await a.loadAlbum();
      expect(imported.photos, hasLength(4));
      expect(imported.organization.collections.single.photoIds, hasLength(4));
      expect(imported.pending, 4);
    },
  );
}
