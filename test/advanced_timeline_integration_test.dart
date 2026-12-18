import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onlytwo/core/navigation/home_navigation.dart';
import 'package:onlytwo/features/integration/shared_item_link.dart';
import 'package:onlytwo/features/timeline/relationship_timeline_screen.dart';

import 'private_chat_test.dart' show pair, peer;

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  testWidgets('opens the source and a linked goal from the advanced timeline', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final a = peer('a');
      await pair(a, peer('b'));
      await a.saveCalendarEvent(DateTime(2027, 8, 15), 'Salida');
      await a.saveCalendarEvent(DateTime(2027, 8, 15), 'Cita ajena');
      await a.saveGoal('Viaje');
      await a.saveGoal('Otra meta');
      await a.saveJournalEntry(
        'Volvimos a la costa',
        details: (
          title: 'Nuestro primer viaje',
          day: DateTime.utc(2025, 12, 18),
          photoId: null,
        ),
      );
      await a.savePrivateJournalEntry(
        'Nota privada',
        details: (
          title: 'Privada',
          day: DateTime.utc(2025, 12, 18),
          photoId: null,
        ),
      );
      final event = (await a.loadCalendar()).events.singleWhere(
        (item) => item.details.title == 'Salida',
      );
      final goal = (await a.loadGoals()).goals.singleWhere(
        (item) => item.details.title == 'Viaje',
      );
      await a.setItemLink(
        (kind: SharedItemKind.calendar, id: event.id),
        (kind: SharedItemKind.goal, id: goal.id),
        linked: true,
      );
    });
    final a = peer('a');
    var selectedHome = false;
    await tester.pumpWidget(
      MaterialApp(
        builder: (_, child) => HomeNavigation(
          selectHome: () => selectedHome = true,
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => RelationshipTimelineScreen(
                    repository: a,
                    clock: () => DateTime(2026, 12, 18),
                  ),
                ),
              ),
              child: const Text('Abrir historia'),
            ),
          ),
        ),
      ),
    );
    Future<void> openHistory() async {
      await tester.tap(find.text('Abrir historia'));
      await tester.pumpAndSettle();
    }

    await openHistory();
    expect(find.textContaining('Próximamente'), findsWidgets);

    await tester.tap(find.text('Con vínculos'));
    await tester.pumpAndSettle();
    expect(find.text('Salida'), findsOneWidget);
    expect(find.text('Cita ajena'), findsNothing);
    await tester.tap(find.byTooltip('Elementos vinculados'));
    await tester.pumpAndSettle();
    final dialogScroll = find
        .descendant(
          of: find.descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(ListView),
          ),
          matching: find.byType(Scrollable),
        )
        .first;
    final destination = find.text('Viaje').hitTestable();
    await tester.scrollUntilVisible(destination, 90, scrollable: dialogScroll);
    await tester.tap(destination);
    await tester.pumpAndSettle();
    expect(find.text('Metas compartidas'), findsOneWidget);
    expect(find.text('Viaje'), findsOneWidget);
    expect(find.text('Otra meta'), findsNothing);
    await tester.tap(find.byTooltip('Elementos vinculados'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ir a Inicio'));
    await tester.pumpAndSettle();
    expect(selectedHome, isTrue);
    expect(find.text('Abrir historia'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    await openHistory();
    await tester.tap(find.text('Con vínculos'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Salida'));
    await tester.pumpAndSettle();
    expect(find.text('Calendario compartido'), findsOneWidget);
    expect(find.text('Salida'), findsOneWidget);
    expect(find.text('Cita ajena'), findsNothing);
    Navigator.of(tester.element(find.text('Calendario compartido'))).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Con vínculos'));
    await tester.tap(find.text('Un día como hoy'));
    await tester.pumpAndSettle();
    expect(find.text('Nuestro primer viaje'), findsOneWidget);
    expect(find.text('Privada'), findsNothing);
    await tester.tap(find.byTooltip('Vista de tarjetas'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('timeline-cards')), findsOneWidget);
    await tester.tap(find.text('Nuestro primer viaje'));
    await tester.pumpAndSettle();
    expect(find.text('Leer entrada'), findsOneWidget);
    expect(
      find.widgetWithText(SelectableText, 'Volvimos a la costa'),
      findsOneWidget,
    );
  });
}
