import '../integration/shared_item_link.dart';

enum MilestoneKind {
  linked,
  calendar,
  photo,
  journal,
  unlinked,
  anniversary,
  goal,
}

class RelationshipMilestone {
  RelationshipMilestone(
    this.kind,
    DateTime date, {
    this.title,
    this.source,
    this.relatedCount = 0,
  }) : day = DateTime.utc(date.year, date.month, date.day);

  final MilestoneKind kind;
  final DateTime day;
  final String? title;
  final SharedItemRef? source;
  final int relatedCount;

  List<Object?> encode() => [kind.name, day.millisecondsSinceEpoch, title];

  factory RelationshipMilestone.decode(Object? stored) {
    if (stored case [String kind, int day, String? title]) {
      final match = MilestoneKind.values
          .where((value) => value.name == kind)
          .firstOrNull;
      if (match != null) {
        return RelationshipMilestone(
          match,
          DateTime.fromMillisecondsSinceEpoch(day, isUtc: true),
          title: title,
        );
      }
    }
    throw const FormatException('Invalid relationship milestone');
  }

  static int newestFirst(RelationshipMilestone a, RelationshipMilestone b) {
    final date = b.day.compareTo(a.day);
    if (date != 0) return date;
    final type = b.kind.index.compareTo(a.kind.index);
    return type == 0 ? (a.title ?? '').compareTo(b.title ?? '') : type;
  }
}
