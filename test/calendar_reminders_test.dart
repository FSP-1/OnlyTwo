import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onlytwo/core/notifications/local_notifications.dart';
import 'package:onlytwo/features/calendar/calendar_notifications.dart';
import 'package:onlytwo/features/pairing/pairing_repository.dart';

import 'private_chat_test.dart' show pair, peer;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('onlytwo/local_notifications');

  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test(
    'keeps reminder data local and drops the previous day and deleted events',
    () async {
      final a = peer('a');
      await pair(a, peer('b'));
      final date = DateTime.utc(2090, 5, 6);
      await a.saveCalendarEvent(date, 'Cita privada');
      final event = (await a.loadCalendar()).events.single;
      final calls = <MethodCall>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var granted = false;
      Completer<MethodCall>? nextReconciliation;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        final next = nextReconciliation;
        if (call.method == 'reconcile' && next != null && !next.isCompleted) {
          next.complete(call);
        }
        return call.method == 'permission' ? granted : null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final reminders = CalendarNotifications(a, const LocalNotifications());
      addTearDown(reminders.dispose);
      final when = DateTime(2090, 5, 6, 12);
      await expectLater(
        reminders.schedule(event, when, english: false),
        throwsA(isA<TransportException>()),
      );
      expect(calls.where((call) => call.method == 'schedule'), isEmpty);

      granted = true;
      await reminders.schedule(event, when, english: false);
      await reminders.schedule(
        event,
        when.add(const Duration(hours: 1)),
        english: true,
      );
      final schedules = calls
          .where((call) => call.method == 'schedule')
          .toList();
      expect(schedules.first.arguments, {
        'id': event.id,
        'scope': 'calendar',
        'revision': 20900506,
        'time': when.millisecondsSinceEpoch,
        'english': false,
      });
      expect(schedules.last.arguments, {
        'id': event.id,
        'scope': 'calendar',
        'revision': 20900506,
        'time': when.add(const Duration(hours: 1)).millisecondsSinceEpoch,
        'english': true,
      });
      await reminders.cancel(event);
      expect(calls.last.method, 'cancel');
      expect(calls.last.arguments, {'scope': 'calendar', 'id': event.id});
      expect((await a.loadCalendar()).pending, 1);

      nextReconciliation = Completer<MethodCall>();
      await a.saveCalendarEvent(
        DateTime.utc(2090, 5, 7),
        'Cita privada',
        id: event.id,
      );
      final moved = await nextReconciliation.future.timeout(
        const Duration(seconds: 3),
      );
      expect(moved.arguments, {
        'scope': 'calendar',
        'revisions': {event.id: 20900507},
      });
      await expectLater(
        reminders.schedule(event, when, english: false),
        throwsA(isA<TransportException>()),
      );

      nextReconciliation = Completer<MethodCall>();
      await a.deleteCalendarEvent(event.id);
      final deleted = await nextReconciliation.future.timeout(
        const Duration(seconds: 3),
      );
      expect(deleted.arguments, {
        'scope': 'calendar',
        'revisions': <String, int>{},
      });
    },
  );

  test('each observer registers and reconciles only its own source', () async {
    const notifications = LocalNotifications();
    final calendar = StreamController<bool>.broadcast();
    final goals = StreamController<bool>.broadcast();
    addTearDown(calendar.close);
    addTearDown(goals.close);

    final calls = <Map<Object?, Object?>>[];
    final started = Completer<void>();
    final updated = Completer<void>();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      final args = call.arguments as Map<Object?, Object?>;
      calls.add(args);
      if (calls.length == 2) started.complete();
      if (calls.length == 3) updated.complete();
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    var calendarRevisions = {'appointment': 1};
    final appointmentObserver = notifications.observe(
      scope: 'calendar',
      changes: calendar.stream,
      currentRevisions: () async => calendarRevisions,
    );
    final goalsObserver = notifications.observe(
      scope: 'goals',
      changes: goals.stream,
      currentRevisions: () async => {'goal': 7},
    );
    addTearDown(appointmentObserver.dispose);
    addTearDown(goalsObserver.dispose);

    await started.future;
    calendarRevisions = {'appointment': 2};
    calendar.add(false);
    await updated.future;
    expect(calls, [
      {
        'scope': 'calendar',
        'revisions': {'appointment': 1},
      },
      {
        'scope': 'goals',
        'revisions': {'goal': 7},
      },
      {
        'scope': 'calendar',
        'revisions': {'appointment': 2},
      },
    ]);
  });
}
