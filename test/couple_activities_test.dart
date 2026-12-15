import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onlytwo/features/activities/couple_activities_screen.dart';
import 'package:onlytwo/features/activities/couple_prompts.dart';
import 'package:onlytwo/features/journal/journal_entry.dart';

import 'private_chat_test.dart' show pair, peer;

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test(
    'picks the same question during a civil day and rotates without repeats',
    () {
      final date = DateTime(2026, 12, 15, 23, 59);
      final first = coupleQuestionFor(date);
      expect(coupleQuestionFor(DateTime.utc(2026, 12, 15)), first);
      expect(coupleQuestionFor(DateTime(2026, 12, 16)), isNot(first));
      expect({
        for (var index = 0; index < coupleQuestions.length; index++)
          coupleQuestionFor(date, offset: index),
      }, hasLength(coupleQuestions.length));
    },
  );

  test('keeps a private response on the device when editing, exporting and archiving', () async {
    final a = peer('a');
    final b = peer('b');
    await pair(a, b);
    final day = DateTime.utc(2026, 12, 15);
    final details = (title: 'Una pregunta', day: day, photoId: null);
    await a.savePrivateJournalEntry('Respuesta reservada', details: details);
    final entry = (await peer('a').loadJournal()).entries.single;
    expect(entry.localOnly, isTrue);
    await a.savePrivateJournalEntry(
      'Respuesta revisada',
      id: entry.id,
      details: details,
    );

    expect((await a.loadJournal()).pending, 0);
    expect(
      (await a.loadCoupleActivity()).own.values.where(
        (item) => item.event.isJournal,
      ),
      isEmpty,
    );
    expect((await b.loadJournal()).entries, isEmpty);
    await a.saveJournalEntry('Respuesta compartida', details: details);
    expect((await a.loadJournal()).pending, 1);

    Future<List<JournalEntry>> exportedJournal() async {
      final document =
          jsonDecode(await a.exportHistory()) as Map<String, dynamic>;
      final relationship = (document['relationships'] as List).single as Map;
      return (relationship['journal'] as List)
          .map(JournalEntry.decode)
          .toList();
    }

    expect((await exportedJournal()).single.note.text, 'Respuesta compartida');
    await a.unlink();
    final archive = (await peer('a').load()).archives.single;
    expect(
      archive.journal.singleWhere((item) => item.localOnly).note.text,
      'Respuesta revisada',
    );
    expect((await exportedJournal()).single.note.text, 'Respuesta compartida');
  });

  testWidgets('rotates prompts, saves a private answer and plans an activity', (
    tester,
  ) async {
    await tester.runAsync(() => pair(peer('a'), peer('b')));
    final a = peer('a');
    final day = DateTime(2026, 12, 15);
    await tester.pumpWidget(
      MaterialApp(
        home: CoupleActivitiesScreen(repository: a, clock: () => day),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(coupleQuestionFor(day)), findsOneWidget);
    await tester.tap(find.text('Otra pregunta'));
    await tester.pumpAndSettle();
    final next = coupleQuestionFor(day, offset: 1);
    expect(find.text(next), findsOneWidget);

    await tester.tap(find.text('Responder en privado'));
    await tester.pumpAndSettle();
    expect(find.text('Solo en este móvil'), findsOneWidget);
    expect(find.text(next), findsOneWidget);
    expect((await a.loadJournal()).entries, isEmpty);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Entrada'),
      'Mi respuesta',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    final entry = (await a.loadJournal()).entries.single;
    expect(entry.localOnly, isTrue);
    expect(entry.note.details.title, next);

    final activity = find.byTooltip('Añadir actividad a Metas').first;
    await tester.ensureVisible(activity);
    await tester.tap(activity);
    await tester.pumpAndSettle();
    expect((await a.loadGoals()).goals, isEmpty);
    expect(find.text(coupleActivities.first.title), findsWidgets);
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(
      (await a.loadGoals()).goals.single.details.title,
      coupleActivities.first.title,
    );
  });
}
