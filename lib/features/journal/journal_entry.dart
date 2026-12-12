import 'dart:convert';

const maxJournalTextBytes = 440;

class JournalNote {
  const JournalNote(this.createdSeconds, this.text);

  final int createdSeconds;
  final String text;
  DateTime get createdAt =>
      DateTime.fromMillisecondsSinceEpoch(createdSeconds * 1000);

  static JournalNote? decode(int seconds, List<int> bytes) {
    if (seconds < 0 ||
        seconds > 0xffffffff ||
        bytes.isEmpty ||
        bytes.length > maxJournalTextBytes) {
      return null;
    }
    try {
      final text = utf8.decode(bytes);
      return text.trim().isEmpty ? null : JournalNote(seconds, text);
    } on FormatException {
      return null;
    }
  }
}

class JournalEntry {
  const JournalEntry(this.id, this.note, {required this.incoming});

  final String id;
  final JournalNote note;
  final bool incoming;

  List<Object> encode() => [id, note.createdSeconds, note.text, incoming];

  factory JournalEntry.decode(Object? stored) {
    if (stored case [String id, int seconds, String text, bool incoming]) {
      final note = JournalNote.decode(seconds, utf8.encode(text));
      if (note != null) return JournalEntry(id, note, incoming: incoming);
    }
    throw const FormatException('Invalid journal entry');
  }
}
