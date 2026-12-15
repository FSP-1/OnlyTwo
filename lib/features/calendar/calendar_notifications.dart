import '../../core/notifications/local_notifications.dart';
import '../pairing/pairing_repository.dart';
import 'shared_calendar_event.dart';

/// The shared calendar supplies only the appointment ID and its civil date.
/// The notification core owns permissions, scheduling and observation.
class CalendarNotifications {
  CalendarNotifications(this._repository, this._notifications) {
    _observer = _notifications.observe(
      scope: _scope,
      changes: _repository.changes.map((change) => !change.active),
      currentRevisions: _appointmentDays,
    );
  }

  static const _scope = 'calendar';
  final PairingRepository _repository;
  final LocalNotifications _notifications;
  late final NotificationObserver _observer;

  Future<DateTime?> time(SharedCalendarEvent event) =>
      _notifications.time(_scope, event.id);

  Future<void> schedule(
    SharedCalendarEvent event,
    DateTime time, {
    required bool english,
  }) async {
    if (CalendarDetails.civilDay(time) != event.details.day ||
        !time.isAfter(DateTime.now())) {
      throw const TransportException(
        'Elige una hora futura para el recordatorio.',
      );
    }
    if (!await _notifications.requestPermission()) {
      throw const TransportException(
        'Las notificaciones de OnlyTwo están desactivadas.',
      );
    }
    final days = await _appointmentDays();
    if (days[event.id] != event.details.packedDay) {
      throw const TransportException(
        'La cita cambió. Vuelve a abrir el recordatorio.',
      );
    }
    await _notifications.schedule(
      _scope,
      id: event.id,
      revision: event.details.packedDay,
      time: time,
      english: english,
    );
  }

  Future<void> cancel(SharedCalendarEvent event) =>
      _notifications.cancel(_scope, event.id);

  Future<Map<String, int>> _appointmentDays() async => {
    for (final event in (await _repository.loadCalendar()).events)
      if (!event.isAnniversary) event.id: event.details.packedDay,
  };

  void dispose() => _observer.dispose();
}
