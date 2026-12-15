import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onlytwo/features/calendar/shared_calendar_screen.dart';

import 'private_chat_test.dart' show pair, peer;

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  testWidgets(
    'keeps the selection while changing calendar views across a year boundary',
    (tester) async {
      await tester.runAsync(() async {
        final a = peer('a');
        await pair(a, peer('b'));
        await a.saveCalendarEvent(DateTime.utc(2026, 12, 1), 'Primera cita');
        await a.saveCalendarEvent(DateTime.utc(2026, 12, 31), 'Cena');
        await a.saveCalendarEvent(DateTime.utc(2027, 1, 1), 'Paseo');
        await a.saveAnniversary(DateTime.utc(2020, 1, 1));
      });
      await tester.pumpWidget(
        MaterialApp(
          home: SharedCalendarScreen(
            repository: peer('a'),
            clock: () => DateTime(2026, 12, 31),
          ),
        ),
      );
      await tester.pumpAndSettle();

      Future<void> tap(Finder finder) async {
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      expect(find.text('Cena'), findsOneWidget);
      expect(find.text('Paseo'), findsNothing);
      await tap(find.text('Semana'));
      expect(find.text('Cena'), findsOneWidget);
      expect(find.text('Paseo'), findsOneWidget);
      expect(find.text('Aniversario'), findsOneWidget);
      expect(find.text('Primera cita'), findsNothing);

      await tap(find.text('Día'));
      expect(find.text('Cena'), findsOneWidget);
      expect(find.text('Paseo'), findsNothing);
      await tap(find.byTooltip('Día siguiente'));
      expect(find.text('Cena'), findsNothing);
      expect(find.text('Paseo'), findsOneWidget);

      await tap(find.text('Agenda'));
      expect(find.text('Paseo'), findsOneWidget);
      await tap(find.byTooltip('Mes anterior'));
      expect(find.text('Primera cita'), findsOneWidget);
      expect(find.text('Cena'), findsOneWidget);
      expect(
        tester.getCenter(find.text('Primera cita')).dy,
        lessThan(tester.getCenter(find.text('Cena')).dy),
      );
    },
  );
}
