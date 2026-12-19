import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onlytwo/features/chat/chat_message.dart';
import 'package:onlytwo/features/chat/private_chat_controller.dart';
import 'package:onlytwo/features/couple/couple_activity.dart';
import 'package:onlytwo/features/pairing/pairing_repository.dart';

import 'private_chat_test.dart' show pair, peer;
import 'support/sync_scenario.dart';

const _transport = ChatTransport.wifiDirect;

SimulatedNearbyLink _link(PairingRepository a, PairingRepository b) {
  final chatA = PrivateChatController(a, _transport);
  final chatB = PrivateChatController(b, _transport);
  addTearDown(chatA.dispose);
  addTearDown(chatB.dispose);
  return SimulatedNearbyLink(chatA, chatB);
}

Future<void> _sync(PairingRepository a, PairingRepository b) async {
  final chatA = PrivateChatController(a, _transport);
  final chatB = PrivateChatController(b, _transport);
  try {
    final link = SimulatedNearbyLink(chatA, chatB);
    await Future.wait([
      chatA.synchronizeNearby(link.fromA),
      chatB.synchronizeNearby(link.fromB),
    ]);
    await link.drain(frameLimit: 80);
  } finally {
    chatA.dispose();
    chatB.dispose();
  }
}

Future<String> _frame(PairingRepository sender, String scope) async {
  final event = (await sender.loadCoupleActivity()).own[scope]!.event;
  return (await sender.prepareCoupleRetry(
    _transport,
    event.id,
    incoming: false,
  ))!;
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  for (final inviterFirst in [true, false]) {
    test(
      'converges on concurrent edits with inviterFirst=$inviterFirst',
      () async {
        final a = peer('a');
        final b = peer('b');
        await pair(a, b);
        final day = DateTime.utc(2027, 1, 4);
        await a.saveCalendarEvent(day, 'Cena');
        await a.saveGoal('Viajar');
        await _sync(a, b);
        final calendarId = (await a.loadCalendar()).events.single.id;
        final goalId = (await b.loadGoals()).goals.single.id;

        await a.saveCalendarEvent(day, ' Cena ', id: calendarId);
        await b.saveCalendarEvent(day, 'Comida', id: calendarId);
        await a.saveGoal('Viajar en tren', id: goalId);
        await b.saveGoal('Viajar en coche', id: goalId);
        final link = _link(a, b);
        final fromA = await _frame(a, CoupleEvent.goalScope(goalId));
        final fromB = await _frame(b, CoupleEvent.goalScope(goalId));
        if (inviterFirst) {
          await link.fromA(fromA);
          await link.fromB(fromB);
        } else {
          await link.fromB(fromB);
          await link.fromA(fromA);
        }
        await link.drain(frameLimit: 8);
        await _sync(a, b);

        for (final device in ['a', 'b']) {
          final repository = peer(device);
          final calendar = await repository.loadCalendar();
          final goals = await repository.loadGoals();
          expect(calendar.events.single.details.title, 'Comida');
          expect(calendar.pending, 0);
          expect(goals.goals.single.details.title, 'Viajar en tren');
          expect(goals.pending, 0);
        }

        await b.saveGoal('Viajar en barco', id: goalId);
        await _sync(a, b);
        expect(
          (await peer('a').loadGoals()).goals.single.details.title,
          'Viajar en barco',
        );
      },
    );
  }

  test(
    'retains a deletion through delayed delivery, retry and reopening',
    () async {
      final a = peer('a');
      final b = peer('b');
      await pair(a, b);
      final day = DateTime.utc(2027, 1, 4);
      await a.saveCalendarEvent(day, 'Cena');
      await _sync(a, b);
      final id = (await b.loadCalendar()).events.single.id;
      final scope = CoupleEvent.calendarScope(id);

      await a.saveCalendarEvent(day, 'Cena tardía', id: id);
      final delayed = await _frame(a, scope);
      await b.saveCalendarEvent(day, 'Última edición', id: id);
      await a.deleteCalendarEvent(id);
      final deletion = await _frame(a, scope);
      final retriedDeletion = await _frame(a, scope);
      final link = _link(a, b);
      for (final frame in [deletion, delayed, deletion, retriedDeletion]) {
        await link.fromA(frame);
      }
      await link.drain(frameLimit: 8);
      await _sync(a, b);

      for (final device in ['a', 'b']) {
        final calendar = await peer(device).loadCalendar();
        expect(calendar.events, isEmpty);
        expect(calendar.pending, 0);
      }
    },
  );

  test(
    'orders shared albums and isolates private and previous-link data',
    () async {
      final a = peer('a');
      final b = peer('b');
      await pair(a, b);
      await a.saveAlbumCollection('Viajes', {});
      await b.saveAlbumCollection('Citas', {});
      await a.savePrivateJournalEntry('Solo local');
      await a.saveJournalEntry('Entrada A');
      await b.saveJournalEntry('Entrada B');
      await _sync(a, b);
      for (final repository in [a, b]) {
        final album = await repository.loadAlbum();
        expect(album.organization.collections.map((item) => item.name), [
          'Citas',
          'Viajes',
        ]);
      }
      expect(
        (await b.loadJournal()).entries.map((entry) => entry.note.text),
        unorderedEquals(['Entrada A', 'Entrada B']),
      );
      expect(
        (await a.loadJournal()).entries.map((entry) => entry.note.text),
        unorderedEquals(['Entrada A', 'Entrada B', 'Solo local']),
      );

      await b.saveJournalEntry('Vínculo anterior');
      final lateScope = (await b.loadCoupleActivity()).own.values
          .singleWhere(
            (entry) => entry.event.journalNote?.text == 'Vínculo anterior',
          )
          .event
          .scope;
      final late = await _frame(b, lateScope);

      await a.unlink();
      final journal = await a.loadJournal();
      expect(journal.active, isFalse);
      final disconnected = _link(b, a);
      await disconnected.fromA(late);
      await disconnected.drain(frameLimit: 8);
      final c = peer('c');
      await pair(a, c);
      final relinked = _link(b, a);
      await relinked.fromA(late);
      await relinked.drain(frameLimit: 8);
      expect((await a.loadJournal()).entries, isEmpty);
      expect((await c.loadJournal()).entries, isEmpty);
    },
  );
}
