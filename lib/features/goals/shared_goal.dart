import 'dart:convert';
import 'dart:typed_data';

const maxGoalTitleBytes = 120;

enum GoalCategory {
  none('Sin categoría'),
  travel('Viajes'),
  home('Hogar'),
  experiences('Experiencias'),
  finances('Finanzas'),
  leisure('Ocio'),
  future('Futuro');

  const GoalCategory(this.label);
  final String label;
}

typedef GoalPlanning = ({
  GoalCategory category,
  bool highPriority,
  bool wish,
  DateTime? due,
});

const defaultGoalPlanning = (
  category: GoalCategory.none,
  highPriority: false,
  wish: false,
  due: null,
);

class GoalDetails {
  const GoalDetails(
    this.title, {
    required this.completed,
    this.planning = defaultGoalPlanning,
  });

  final String title;
  final bool completed;
  final GoalPlanning planning;

  bool get hasPlanning => planning != defaultGoalPlanning;

  int get _flags =>
      planning.category.index |
      (planning.highPriority ? 8 : 0) |
      (planning.wish ? 16 : 0);

  int get _date {
    final due = planning.due;
    return due == null ? 0 : due.year * 10000 + due.month * 100 + due.day;
  }

  Uint8List encodePayload() {
    final text = utf8.encode(title);
    if (!hasPlanning) return Uint8List.fromList(text);
    final bytes = Uint8List(5 + text.length);
    bytes[0] = _flags;
    ByteData.sublistView(bytes).setUint32(1, _date);
    bytes.setRange(5, bytes.length, text);
    return bytes;
  }

  static GoalDetails? decode(
    List<int> bytes, {
    required bool completed,
    GoalPlanning planning = defaultGoalPlanning,
  }) {
    if (bytes.isEmpty || bytes.length > maxGoalTitleBytes) return null;
    final due = planning.due;
    if (due != null && (due.year < 1 || due.year > 9999)) return null;
    try {
      final title = utf8.decode(bytes).trim();
      return title.isEmpty
          ? null
          : GoalDetails(
              title,
              completed: completed,
              planning: (
                category: planning.category,
                highPriority: planning.highPriority,
                wish: planning.wish,
                due: due == null
                    ? null
                    : DateTime.utc(due.year, due.month, due.day),
              ),
            );
    } on FormatException {
      return null;
    }
  }

  static GoalDetails? decodePayload(
    List<int> bytes, {
    required bool completed,
    required bool extended,
  }) {
    if (!extended) return decode(bytes, completed: completed);
    if (bytes.length <= 5 || bytes.length > 5 + maxGoalTitleBytes) return null;
    final packed = ByteData.sublistView(Uint8List.fromList(bytes)).getUint32(1);
    final planning = _decodePlanning(bytes.first, packed);
    if (planning == null || planning == defaultGoalPlanning) return null;
    return decode(bytes.sublist(5), completed: completed, planning: planning);
  }

  static GoalPlanning? _decodePlanning(int flags, int packed) {
    final category = flags & 7;
    if (flags < 0 || flags > 31 || category >= GoalCategory.values.length) {
      return null;
    }
    DateTime? due;
    if (packed != 0) {
      final year = packed ~/ 10000;
      final month = packed ~/ 100 % 100;
      final day = packed % 100;
      if (year < 1 ||
          year > 9999 ||
          month < 1 ||
          month > 12 ||
          day < 1 ||
          day > 31) {
        return null;
      }
      due = DateTime.utc(year, month, day);
      if (due.day != day) return null;
    }
    return (
      category: GoalCategory.values[category],
      highPriority: flags & 8 != 0,
      wish: flags & 16 != 0,
      due: due,
    );
  }
}

class SharedGoal {
  const SharedGoal(this.id, this.details);

  final String id;
  final GoalDetails details;

  List<Object> encode() => [
    id,
    details.title,
    details.completed,
    if (details.hasPlanning) ...[details._flags, details._date],
  ];

  factory SharedGoal.decode(Object? stored) {
    final (id, title, completed, planning) = switch (stored) {
      [String id, String title, bool completed] => (
        id,
        title,
        completed,
        defaultGoalPlanning,
      ),
      [String id, String title, bool completed, int flags, int date] => (
        id,
        title,
        completed,
        GoalDetails._decodePlanning(flags, date),
      ),
      _ => (null, null, null, null),
    };
    if (id != null && title != null && completed != null && planning != null) {
      final details = GoalDetails.decode(
        utf8.encode(title),
        completed: completed,
        planning: planning,
      );
      if (details != null) return SharedGoal(id, details);
    }
    throw const FormatException('Invalid shared goal');
  }
}
