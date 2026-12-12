import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onlytwo/features/identity/local_identity_repository.dart';
import 'package:onlytwo/features/pairing/pairing_repository.dart';
import 'package:onlytwo/features/timeline/relationship_milestone.dart';
import 'package:onlytwo/main.dart';

import 'private_chat_test.dart' show pair, peer;

PairingRepository _fixedPeer(String name) => PairingRepository(
  identity: LocalIdentityRepository(storageKey: 'identity.$name'),
  storageKey: 'pairing.$name',
  clock: () => DateTime(2026, 12, 12, 12),
);

final _photo = base64Decode(
  '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRofHh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/2wBDAQkJCQwLDBgNDRgyIRwhMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjL/wAARCAACAAIDASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwD1Siiisz3D/9k=',
);

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test(
    'builds a dated timeline and preserves visible milestones on unlink',
    () async {
      final a = _fixedPeer('a');
      final b = _fixedPeer('b');
      expect((await a.loadTimeline()).active, isFalse);
      await pair(a, b);
      final linked = (await a.loadTimeline()).milestones.single;
      expect(linked.kind, MilestoneKind.linked);
      final civilDay = DateTime.utc(linked.day.year + 1, 2, 1);
      await a.saveCalendarEvent(civilDay, 'Un viaje');
      await a.saveCalendarEvent(civilDay, 'Cita borrada');
      final deleted = (await a.loadCalendar()).events.singleWhere(
        (event) => event.details.title == 'Cita borrada',
      );
      await a.deleteCalendarEvent(deleted.id);
      await a.addAlbumPhoto(_photo, 'En el parque');
      await a.saveJournalEntry('Solo dentro del diario');
      await a.enqueueChatMessage('Solo dentro del chat');

      final milestones = (await peer('a').loadTimeline()).milestones;
      expect(milestones.map((milestone) => milestone.kind), [
        MilestoneKind.calendar,
        MilestoneKind.journal,
        MilestoneKind.photo,
        MilestoneKind.linked,
      ]);
      expect(milestones.first.day, civilDay);
      expect(milestones.map((milestone) => milestone.title), [
        'Un viaje',
        null,
        'En el parque',
        null,
      ]);

      final archive = (await a.unlink()).archives.single;
      final restored = (await peer('a').load()).archives.single.timeline;
      expect(
        restored.map((milestone) => milestone.kind),
        contains(MilestoneKind.unlinked),
      );
      expect(restored.first.title, 'Un viaje');
      expect((await a.loadTimeline()).milestones, isEmpty);
      await b.receive(await a.revocationNotice(archive.relationshipId));
      await pair(a, b);
      expect(
        (await a.loadTimeline()).milestones.single.kind,
        MilestoneKind.linked,
      );
    },
  );

  test('reads old relationship archives without the timeline field', () async {
    final a = _fixedPeer('a');
    final b = _fixedPeer('b');
    await pair(a, b);
    await a.addAlbumPhoto(_photo, 'Recuerdo anterior');
    await a.unlink();
    const storage = FlutterSecureStorage();
    const key = 'pairing.a';
    final stored =
        jsonDecode((await storage.read(key: key))!) as Map<String, dynamic>;
    (stored['archives'] as List).single.remove('relationshipDates');
    await storage.write(key: key, value: jsonEncode(stored));
    final milestones = (await peer('a').load()).archives.single.timeline;
    expect(milestones.map((entry) => entry.kind), [
      MilestoneKind.unlinked,
      MilestoneKind.photo,
    ]);
    expect(milestones.last.title, 'Recuerdo anterior');
  });

  testWidgets('opens the timeline through Inicio', (tester) async {
    await tester.runAsync(() async {
      final a = PairingRepository(identity: LocalIdentityRepository());
      await pair(a, peer('b'));
      await a.saveCalendarEvent(DateTime.utc(2090, 5, 28), 'Viaje juntos');
    });
    await tester.pumpWidget(const OnlyTwoApp());
    await tester.pumpAndSettle();
    final shortcut = find.text('Línea del tiempo');
    await tester.scrollUntilVisible(shortcut.hitTestable(), 160);
    await tester.tap(shortcut);
    await tester.pumpAndSettle();
    expect(find.text('Viaje juntos'), findsOneWidget);
    expect(find.text('Inicio del vínculo'), findsOneWidget);
  });
}
