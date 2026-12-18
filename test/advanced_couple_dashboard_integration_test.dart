import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onlytwo/features/chat/chat_message.dart';
import 'package:onlytwo/features/couple/couple_activity.dart';
import 'package:onlytwo/features/home/couple_home_screen.dart';
import 'package:onlytwo/features/identity/local_identity_repository.dart';
import 'package:onlytwo/features/pairing/pairing_repository.dart';

import 'private_chat_test.dart' show pair;
import 'shared_album_test.dart' show sampleAlbumJpeg;

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  testWidgets(
    'uses synced activity in Home and restores the local dashboard layout',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1700));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final now = DateTime(2026, 12, 18, 12);
      LocalIdentityRepository identity(String name) =>
          LocalIdentityRepository(storageKey: 'identity.$name');
      PairingRepository profile(String name) => PairingRepository(
        identity: identity(name),
        storageKey: 'pairing.$name',
        clock: () => now,
      );

      await tester.runAsync(() async {
        final a = profile('a');
        final b = profile('b');
        await pair(a, b);
        await a.saveAnniversary(DateTime.utc(2020, 2, 29));
        await a.saveCalendarEvent(DateTime.utc(2026, 12, 25), 'Cena');
        await a.addAlbumPhoto(sampleAlbumJpeg, 'Recuerdo nuevo');
        await a.saveJournalEntry('Una entrada');
        await a.savePrivateJournalEntry('Reservada');
        await a.saveGoal('Viaje');
        await a.setGoalCompleted((await a.loadGoals()).goals.single.id, true);
        const transport = ChatTransport.wifiDirect;
        for (final entry in (await a.loadCoupleActivity()).own.values) {
          final wire = await a.prepareCoupleRetry(
            transport,
            entry.event.id,
            incoming: false,
          );
          if (wire != null) await b.acceptChatMessage(transport, wire);
        }
      });
      final b = profile('b');
      Widget home() => MaterialApp(
        home: CoupleHomeScreen(
          repository: b,
          identity: identity('b'),
          clock: () => now,
          onChat: () {},
          onCouple: () {},
          onStatistics: () {},
        ),
      );
      await tester.pumpWidget(home());
      await tester.pumpAndSettle();
      expect(find.text('6 años · 9 meses'), findsOneWidget);
      expect(find.text('Cena'), findsOneWidget);
      expect(find.text('En 7 días'), findsOneWidget);
      expect(find.text('Recuerdo nuevo'), findsOneWidget);
      expect(find.text('1 / 1'), findsOneWidget);

      await tester.tap(find.text('Enviar un abrazo'));
      await tester.pumpAndSettle();
      final pending = (await b.loadCoupleActivity()).own.values;
      expect(pending.single.event.gesture, CoupleGesture.hug);
      expect(pending.single.pending, isTrue);

      await tester.tap(find.text('Personalizar Inicio'));
      await tester.pumpAndSettle();
      final dialog = find.byType(AlertDialog);
      Finder row(String title) => find.descendant(
        of: dialog,
        matching: find.widgetWithText(ListTile, title),
      );
      final promote = find.descendant(
        of: row('Resumen compartido'),
        matching: find.byTooltip('Subir bloque'),
      );
      await tester.tap(promote);
      await tester.pumpAndSettle();
      await tester.tap(promote);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: row('Recuerdos recientes'),
          matching: find.byType(Checkbox),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(home());
      await tester.pumpAndSettle();
      expect(find.text('Recuerdos recientes'), findsNothing);
      expect(
        tester.getTopLeft(find.text('Resumen compartido')).dy,
        lessThan(tester.getTopLeft(find.text('Cómo estamos')).dy),
      );
    },
  );
}
