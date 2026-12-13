import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onlytwo/features/calendar/shared_calendar_screen.dart';
import 'package:onlytwo/features/chat/chat_message.dart';
import 'package:onlytwo/features/identity/local_identity_repository.dart';
import 'package:onlytwo/features/pairing/pairing_repository.dart';
import 'package:onlytwo/main.dart';

import 'private_chat_test.dart' show pair, peer;

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('preserves the date and a maximum-length title through an SMS and its receipt', () async {
    final a = peer('a');
    final b = peer('b');
    await pair(a, b);
    final title = 'é' * 13;
    await expectLater(
      a.saveCalendarEvent(DateTime(2026, 12, 15), '${title}a'),
      throwsA(isA<TransportException>()),
    );
    await a.saveCalendarEvent(DateTime(2026, 12, 15, 23, 55), title);
    final change = (await a.loadCoupleActivity()).own.values.single.event;
    final frame = (await a.prepareCoupleRetry(
      ChatTransport.sms,
      change.id,
      incoming: false,
    ))!;
    expect(frame, hasLength(160));
    expect((await peer('a').loadCalendar()).pending, 1);
    expect(await b.acceptChatMessage(ChatTransport.sms, frame), isTrue);
    expect(await b.acceptChatMessage(ChatTransport.sms, frame), isFalse);
    final calendar = await peer('b').loadCalendar();
    expect(calendar.events.single.details.title, title);
    expect(calendar.events.single.details.day, DateTime.utc(2026, 12, 15));
    expect(await b.loadChat(), isEmpty);
    final receipt = (await b.prepareCoupleRetry(
      ChatTransport.bluetooth,
      change.id,
      incoming: true,
    ))!;
    expect(await a.acceptChatMessage(ChatTransport.bluetooth, receipt), isTrue);
    expect((await peer('a').loadCalendar()).pending, 0);
  });

  test('converges on simultaneous edits and gives deletion priority over a concurrent edit', () async {
    final a = peer('a');
    final b = peer('b');
    await pair(a, b);

    Future<String> latest(PairingRepository repo) async {
      final entries = (await repo.loadCoupleActivity()).own.values;
      final change = entries.single.event;
      return (await repo.prepareCoupleRetry(
        ChatTransport.wifiDirect,
        change.id,
        incoming: false,
      ))!;
    }

    final day = DateTime.utc(2026, 12, 15);
    await a.saveCalendarEvent(day, 'Cita inicial');
    final id = (await a.loadCalendar()).events.single.id;
    final original = await latest(a);
    await b.acceptChatMessage(ChatTransport.wifiDirect, original);
    await a.saveCalendarEvent(day, 'Cambio de A', id: id);
    await b.saveCalendarEvent(
      day.add(const Duration(days: 1)),
      'Cambio de B',
      id: id,
    );
    final editA = await latest(a);
    final editB = await latest(b);
    await a.acceptChatMessage(ChatTransport.wifiDirect, editB);
    await b.acceptChatMessage(ChatTransport.wifiDirect, editA);
    expect((await a.loadCalendar()).events.single.details.title, 'Cambio de A');
    expect((await b.loadCalendar()).events.single.details.day, day);

    await a.saveCalendarEvent(day, 'Nueva edición', id: id);
    await b.deleteCalendarEvent(id);
    await a.saveCalendarEvent(day, 'Edición atrasada', id: id);
    final competing = await latest(a);
    final deletion = await latest(b);
    await a.acceptChatMessage(ChatTransport.wifiDirect, deletion);
    await b.acceptChatMessage(ChatTransport.wifiDirect, competing);
    expect((await a.loadCalendar()).events, isEmpty);
    expect((await b.loadCalendar()).events, isEmpty);
    expect(
      await b.acceptChatMessage(ChatTransport.wifiDirect, original),
      isFalse,
    );
    expect((await peer('b').loadCalendar()).events, isEmpty);
    final archive = (await a.unlink()).archives.single;
    await b.receive(await a.revocationNotice(archive.relationshipId));
    expect(
      await b.acceptChatMessage(ChatTransport.wifiDirect, competing),
      isFalse,
    );
    await pair(a, b);
    expect((await peer('a').loadCalendar()).events, isEmpty);
  });

  testWidgets(
    'creates, edits, marks the day, and deletes a calendar event offline',
    (tester) async {
      await tester.runAsync(() => pair(peer('a'), peer('b')));
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('es', 'ES'),
          supportedLocales: const [Locale('es', 'ES')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: SharedCalendarScreen(
            repository: peer('a'),
            clock: () => DateTime(2026, 12, 15, 12),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining(
          RegExp(r'^diciembre( de)? 2026$', caseSensitive: false),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Añadir cita'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), 'Cena');
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(find.text('Cena'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('15 de diciembre de 2026, con citas')),
        findsOneWidget,
      );
      expect(find.text('1 cambio pendiente de sincronizar'), findsOneWidget);

      await tester.tap(find.byTooltip('Opciones de Cena'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Editar'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), 'Comida');
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(find.text('Comida'), findsOneWidget);

      await tester.tap(find.byTooltip('Opciones de Comida'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Eliminar'));
      await tester.pumpAndSettle();
      expect(find.text('No hay citas para este día.'), findsOneWidget);
    },
  );

  testWidgets('opens the calendar through the active couple dashboard', (
    tester,
  ) async {
    await tester.runAsync(
      () => pair(
        PairingRepository(identity: LocalIdentityRepository()),
        peer('b'),
      ),
    );
    await tester.pumpWidget(const OnlyTwoApp());
    await tester.pumpAndSettle();
    final shortcut = find.text('Calendario');
    await tester.scrollUntilVisible(shortcut.hitTestable(), 160);
    await tester.pumpAndSettle();
    await tester.tap(shortcut);
    await tester.pumpAndSettle();
    expect(find.text('Calendario compartido'), findsOneWidget);
  });
}
