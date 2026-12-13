import 'dart:convert';

const maxCalendarTitleBytes = 26;

class CalendarDetails {
  const CalendarDetails({required this.day, required this.title});

  final DateTime day;
  final String title;

  int get packedDay => day.year * 10000 + day.month * 100 + day.day;

  static DateTime civilDay(DateTime value) =>
      DateTime.utc(value.year, value.month, value.day);

  static CalendarDetails? fromWire(int packedDay, List<int> titleBytes) {
    final year = packedDay ~/ 10000;
    final month = packedDay ~/ 100 % 100;
    final day = packedDay % 100;
    if (year < 1 ||
        year > 9999 ||
        month < 1 ||
        month > 12 ||
        day < 1 ||
        day > 31) {
      return null;
    }
    final date = DateTime.utc(year, month, day);
    if (date.day != day ||
        titleBytes.isEmpty ||
        titleBytes.length > maxCalendarTitleBytes) {
      return null;
    }
    try {
      final title = utf8.decode(titleBytes);
      if (title.trim().isEmpty) return null;
      return CalendarDetails(day: date, title: title);
    } on FormatException {
      return null;
    }
  }
}

const anniversaryEventId = 'c573948b-16cf-4e31-9023-b795b1046f10';

class SharedCalendarEvent {
  const SharedCalendarEvent(this.id, this.details);

  final String id;
  final CalendarDetails details;

  bool get isAnniversary => id == anniversaryEventId;

  DateTime? dayIn(int year) {
    final original = details.day;
    if (!isAnniversary) return original.year == year ? original : null;
    if (year < original.year) return null;
    final lastDay = DateTime.utc(year, original.month + 1, 0).day;
    return DateTime.utc(
      year,
      original.month,
      original.day > lastDay ? lastDay : original.day,
    );
  }
}
