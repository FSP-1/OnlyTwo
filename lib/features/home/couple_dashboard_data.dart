import '../album/album_photo.dart';
import '../calendar/shared_calendar_event.dart';
import '../statistics/relationship_statistics.dart';

class CoupleDashboardData {
  const CoupleDashboardData({
    required this.events,
    required this.recentPhotos,
    required this.statistics,
  });

  final List<SharedCalendarEvent> events;
  final List<AlbumPhoto> recentPhotos;
  final RelationshipStatistics statistics;

  SharedCalendarEvent? get anniversary =>
      events.where((event) => event.isAnniversary).firstOrNull;

  SharedCalendarEvent? nextAppointment(DateTime today) => events
      .where(
        (event) => !event.isAnniversary && !event.details.day.isBefore(today),
      )
      .firstOrNull;

  DateTime? nextAnniversary(DateTime today) {
    final event = anniversary;
    if (event == null) return null;
    final original = event.details.day;
    if (original.isAfter(today)) return original;
    final thisYear = event.dayIn(today.year);
    if (thisYear != null && !thisYear.isBefore(today)) return thisYear;
    return today.year < 9999 ? event.dayIn(today.year + 1) : null;
  }
}

int completedRelationshipMonths(DateTime start, DateTime today) {
  final months = (today.year - start.year) * 12 + today.month - start.month;
  if (months <= 0) return 0;
  final lastDay = DateTime.utc(today.year, today.month + 1, 0).day;
  final anniversaryDay = start.day > lastDay ? lastDay : start.day;
  return today.day < anniversaryDay ? months - 1 : months;
}
