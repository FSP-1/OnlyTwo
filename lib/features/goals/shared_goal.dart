import 'dart:convert';

const maxGoalTitleBytes = 120;

class GoalDetails {
  const GoalDetails(this.title, {required this.completed});

  final String title;
  final bool completed;

  static GoalDetails? decode(List<int> bytes, {required bool completed}) {
    if (bytes.isEmpty || bytes.length > maxGoalTitleBytes) return null;
    try {
      final title = utf8.decode(bytes).trim();
      return title.isEmpty ? null : GoalDetails(title, completed: completed);
    } on FormatException {
      return null;
    }
  }
}

class SharedGoal {
  const SharedGoal(this.id, this.details);

  final String id;
  final GoalDetails details;

  List<Object> encode() => [id, details.title, details.completed];

  factory SharedGoal.decode(Object? stored) {
    if (stored case [String id, String title, bool completed]) {
      final details = GoalDetails.decode(
        utf8.encode(title),
        completed: completed,
      );
      if (details != null) return SharedGoal(id, details);
    }
    throw const FormatException('Invalid shared goal');
  }
}
