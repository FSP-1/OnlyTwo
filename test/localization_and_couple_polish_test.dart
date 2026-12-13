import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onlytwo/core/l10n/onlytwo_localization.dart';
import 'package:onlytwo/features/calendar/shared_calendar_event.dart';
import 'package:onlytwo/features/chat/chat_history.dart';
import 'package:onlytwo/features/chat/chat_message.dart';
import 'package:onlytwo/features/home/couple_home_screen.dart';
import 'package:onlytwo/features/identity/local_identity_repository.dart';
import 'package:onlytwo/features/pairing/pairing_repository.dart';
import 'package:onlytwo/features/timeline/relationship_milestone.dart';
import 'package:onlytwo/features/timeline/relationship_timeline_screen.dart';
import 'package:onlytwo/main.dart';

import 'private_chat_test.dart' show pair, peer;

final _photo = base64Decode(
  '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRofHh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/2wBDAQkJCQwLDBgNDRgyIRwhMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjL/wAARCAACAAIDASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwD1Siiisz3D/9k=',
);

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('shares profiles only inside the relationship and keeps the previous version until complete', () async {
    final identity = LocalIdentityRepository(storageKey: 'identity.a');
    final a = PairingRepository(identity: identity, storageKey: 'pairing.a');
    final b = peer('b');
    await pair(a, b);
    Future<void> transfer({required bool withPhoto}) async {
      await identity.saveProfile(
        withPhoto ? 'Ana María' : 'Ana',
        birthday: DateTime(2000, 3, 5),
        photo: withPhoto ? _photo : null,
      );
      await a.publishLocalProfile();
      final parts = (await a.loadCoupleActivity())
          .profileParts(incoming: false)
          .toList()
          .reversed
          .toList();
      expect(parts.length, withPhoto ? greaterThan(1) : 1);
      expect(
        await a.prepareCoupleRetry(
          ChatTransport.sms,
          parts.first.event.id,
          incoming: false,
        ),
        isNull,
      );
      for (final (index, entry) in parts.indexed) {
        final wire = (await a.prepareCoupleRetry(
          ChatTransport.wifiDirect,
          entry.event.id,
          incoming: false,
        ))!;
        await b.acceptChatMessage(ChatTransport.wifiDirect, wire);
        if (index < parts.length - 1) {
          expect(
            (await b.loadCoupleActivity())
                .sharedProfile(incoming: true)
                ?.profile
                .name,
            'Ana',
          );
        }
      }
    }

    await transfer(withPhoto: false);
    await transfer(withPhoto: true);
    final profile = (await b.loadCoupleActivity())
        .sharedProfile(incoming: true)!
        .profile;
    expect(profile.name, 'Ana María');
    expect(profile.photo, _photo);
    expect((await b.loadAlbum()).photos, isEmpty);
    expect(
      (await b.loadTimeline()).milestones.where(
        (m) => m.kind == MilestoneKind.photo,
      ),
      isEmpty,
    );
    await b.unlink();
    expect(
      (await b.loadCoupleActivity()).sharedProfile(incoming: true),
      isNull,
    );
  });

  test(
    'synchronizes one recurring anniversary and updates it without duplicates',
    () async {
      final a = peer('a');
      final b = peer('b');
      await pair(a, b);
      for (final day in [DateTime.utc(2024, 2, 29), DateTime.utc(2024, 3, 1)]) {
        await a.saveAnniversary(day);
        final event = (await a.loadCoupleActivity()).own.values.single.event;
        final wire = (await a.prepareCoupleRetry(
          ChatTransport.sms,
          event.id,
          incoming: false,
        ))!;
        expect(await b.acceptChatMessage(ChatTransport.sms, wire), isTrue);
        final anniversary = (await b.loadCalendar()).events.single;
        expect(anniversary.id, anniversaryEventId);
        expect(anniversary.details.day, day);
        expect(anniversary.dayIn(2023), isNull);
        expect(
          anniversary.dayIn(2025),
          day.month == 2 ? DateTime.utc(2025, 2, 28) : DateTime.utc(2025, 3, 1),
        );
        expect(
          (await b.loadTimeline()).milestones
              .singleWhere((value) => value.kind == MilestoneKind.anniversary)
              .day,
          day,
        );
      }
    },
  );

  testWidgets(
    'sets the language from Ajustes and uses the selected date conventions',
    (tester) async {
      await tester.runAsync(() => LocalIdentityRepository().load());
      await tester.pumpWidget(const OnlyTwoApp());
      await tester.pumpAndSettle();
      expect(find.text('Nuestro espacio'), findsOneWidget);
      await tester.tap(find.text('Ajustes'));
      await tester.pumpAndSettle();
      final ownLanguage = find.byType(DropdownButton<String>);
      await tester.scrollUntilVisible(
        ownLanguage.hitTestable(),
        160,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(ownLanguage);
      await tester.pumpAndSettle();
      await tester.tap(find.text('English').last);
      await tester.pumpAndSettle();
      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Language'), findsOneWidget);
      expect(find.text('Save profile'), findsOneWidget);
      final screen = tester.element(find.text('Language'));
      expect(
        MaterialLocalizations.of(screen)
            .formatCompactDate(DateTime(2026, 12, 31)),
        '12/31/2026',
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(const OnlyTwoApp());
      await tester.pumpAndSettle();
      expect(find.text('Our space'), findsOneWidget);
    },
  );

  testWidgets(
    'filters timeline milestones and shows a horizontal scroll view in Spanish',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('es', 'ES'),
          supportedLocales: const [Locale('es', 'ES'), Locale('en', 'US')],
          localizationsDelegates: const [
            OnlyTwoLocalization.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: RelationshipTimelineScreen.archived(
            milestones: [
              RelationshipMilestone(
                MilestoneKind.calendar,
                DateTime.utc(2026, 12, 31),
                title: 'Cena',
              ),
              RelationshipMilestone(
                MilestoneKind.linked,
                DateTime.utc(2026, 12, 13),
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('31 de diciembre de 2026'), findsOneWidget);
      final screen = tester.element(find.text('Cena'));
      expect(
        MaterialLocalizations.of(screen)
            .formatCompactDate(DateTime(2026, 12, 31)),
        '31/12/2026',
      );
      await tester.tap(find.byTooltip('Vista horizontal'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<ListView>(find.byKey(const ValueKey('timeline-horizontal')))
            .scrollDirection,
        Axis.horizontal,
      );
      await tester.tap(find.byType(DropdownButton<MilestoneKind>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Inicio del vínculo').last);
      await tester.pumpAndSettle();
      expect(find.text('Cena'), findsNothing);
      expect(find.textContaining('13 de diciembre de 2026'), findsOneWidget);
    },
  );

  testWidgets(
    'shows the received profile picture in the emblem and the partner name in chat',
    (tester) async {
      await tester.runAsync(() async {
        final identity = LocalIdentityRepository(storageKey: 'identity.b');
        final b = PairingRepository(
          identity: identity,
          storageKey: 'pairing.b',
        );
        final a = peer('a');
        await pair(a, b);
        await identity.saveProfile('Sara', birthday: null, photo: _photo);
        await b.publishLocalProfile();
        for (final part in (await b.loadCoupleActivity()).profileParts(
          incoming: false,
        )) {
          final wire = (await b.prepareCoupleRetry(
            ChatTransport.bluetooth,
            part.event.id,
            incoming: false,
          ))!;
          await a.acceptChatMessage(ChatTransport.bluetooth, wire);
        }
      });
      final a = peer('a');
      await tester.pumpWidget(
        MaterialApp(
          home: CoupleHomeScreen(
            repository: a,
            identity: LocalIdentityRepository(storageKey: 'identity.a'),
            onChat: () {},
            onCouple: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widgetList<CircleAvatar>(find.byType(CircleAvatar))
            .where((avatar) => avatar.backgroundImage is MemoryImage),
        hasLength(1),
      );
      final summary = await tester.runAsync(
        () => peer('a').loadCoupleSummary(),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ChatHistory(
              activity: summary!.activity,
              messages: [
                ChatMessage(
                  id: 'sample',
                  text: 'Hola',
                  localTime: DateTime(2026, 12, 31),
                  state: ChatMessageState.received,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Sara'), findsOneWidget);
      expect(find.text('Hola'), findsOneWidget);
    },
  );
}
