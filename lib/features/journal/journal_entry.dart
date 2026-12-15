import 'dart:convert';
import 'dart:typed_data';

import 'package:uuid/uuid.dart';

const maxJournalTextBytes = 440;
const maxJournalTitleBytes = 80;
// Bluetooth plaintext is 512 bytes. The event header, creation timestamp and
// versioned journal fields take 49 bytes before title, body and optional photo.
const _maxExtendedContentBytes = 463;
const _extendedHeaderBytes = 6;
const _photoIdBytes = 16;
final _journalPhotoId = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
);

typedef JournalDetails = ({String title, DateTime? day, String? photoId});
const defaultJournalDetails = (title: '', day: null, photoId: null);

class JournalNote {
  const JournalNote(
    this.createdSeconds,
    this.text, {
    this.details = defaultJournalDetails,
  });

  final int createdSeconds;
  final String text;
  final JournalDetails details;

  bool get extended => details != defaultJournalDetails;
  DateTime get createdAt =>
      DateTime.fromMillisecondsSinceEpoch(createdSeconds * 1000);

  DateTime get entryDate {
    final day = details.day;
    return day == null ? createdAt : DateTime(day.year, day.month, day.day);
  }

  static int textLimit(String title, {required bool hasPhoto}) {
    final budget =
        _maxExtendedContentBytes -
        utf8.encode(title.trim()).length -
        (hasPhoto ? _photoIdBytes : 0);
    return budget < maxJournalTextBytes ? budget : maxJournalTextBytes;
  }

  static JournalNote? decode(
    int seconds,
    List<int> bytes, {
    JournalDetails details = defaultJournalDetails,
  }) {
    final title = details.title.trim();
    final day = details.day;
    final photo = details.photoId;
    if (seconds < 0 ||
        seconds > 0xffffffff ||
        bytes.isEmpty ||
        utf8.encode(title).length > maxJournalTitleBytes ||
        bytes.length > textLimit(title, hasPhoto: photo != null) ||
        (day != null && (day.year < 1 || day.year > 9999)) ||
        (photo != null && !_journalPhotoId.hasMatch(photo))) {
      return null;
    }
    try {
      final text = utf8.decode(bytes);
      if (text.trim().isEmpty) return null;
      return JournalNote(
        seconds,
        text,
        details: (
          title: title,
          day: day == null ? null : DateTime.utc(day.year, day.month, day.day),
          photoId: photo,
        ),
      );
    } on FormatException {
      return null;
    }
  }

  Uint8List payload() {
    final body = utf8.encode(text);
    if (!extended) return Uint8List.fromList(body);
    final day = details.day;
    final photo = details.photoId;
    final title = utf8.encode(details.title);
    final header = Uint8List(_extendedHeaderBytes);
    ByteData.sublistView(header).setUint32(
      0,
      day == null ? 0 : day.year * 10000 + day.month * 100 + day.day,
    );
    header[4] = title.length;
    header[5] = photo == null ? 0 : 1;
    return Uint8List.fromList([
      ...header,
      ...title,
      if (photo != null) ...Uuid.parse(photo),
      ...body,
    ]);
  }

  static JournalNote? decodePayload(
    int seconds,
    List<int> bytes, {
    required bool extended,
  }) {
    if (!extended) return decode(seconds, bytes);
    if (bytes.length <= _extendedHeaderBytes ||
        bytes.length > _extendedHeaderBytes + _maxExtendedContentBytes ||
        bytes[5] > 1) {
      return null;
    }
    final titleEnd = _extendedHeaderBytes + bytes[4];
    final hasPhoto = bytes[5] == 1;
    final textStart = titleEnd + (hasPhoto ? _photoIdBytes : 0);
    if (bytes[4] > maxJournalTitleBytes || textStart >= bytes.length) {
      return null;
    }
    final packed = ByteData.sublistView(Uint8List.fromList(bytes)).getUint32(0);
    DateTime? day;
    if (packed != 0) {
      final year = packed ~/ 10000;
      final month = packed ~/ 100 % 100;
      final number = packed % 100;
      if (year < 1 ||
          year > 9999 ||
          month < 1 ||
          month > 12 ||
          number < 1 ||
          number > 31) {
        return null;
      }
      day = DateTime.utc(year, month, number);
      if (day.day != number) return null;
    }
    try {
      final details = (
        title: utf8.decode(bytes.sublist(_extendedHeaderBytes, titleEnd)),
        day: day,
        photoId: hasPhoto ? Uuid.unparse(bytes, offset: titleEnd) : null,
      );
      final note = decode(seconds, bytes.sublist(textStart), details: details);
      return note?.extended == true ? note : null;
    } on FormatException {
      return null;
    }
  }
}

class JournalEntry {
  const JournalEntry(
    this.id,
    this.note, {
    required this.incoming,
    this.localOnly = false,
  });

  final String id;
  final JournalNote note;
  final bool incoming;
  final bool localOnly;

  static int newestFirst(JournalEntry a, JournalEntry b) {
    final date = b.note.entryDate.compareTo(a.note.entryDate);
    if (date != 0) return date;
    final created = b.note.createdSeconds.compareTo(a.note.createdSeconds);
    return created == 0 ? a.id.compareTo(b.id) : created;
  }

  List<Object> encode() => [
    id,
    note.createdSeconds,
    note.extended ? base64Encode(note.payload()) : note.text,
    incoming,
    if (localOnly) ...[note.extended, 'private'] else if (note.extended) true,
  ];

  factory JournalEntry.decode(Object? stored) {
    if (stored case [String id, int seconds, String text, bool incoming]) {
      final note = JournalNote.decode(seconds, utf8.encode(text));
      if (note != null) return JournalEntry(id, note, incoming: incoming);
    } else if (stored case [
      String id,
      int seconds,
      String payload,
      bool incoming,
      true,
    ]) {
      final note = JournalNote.decodePayload(
        seconds,
        base64Decode(payload),
        extended: true,
      );
      if (note != null) return JournalEntry(id, note, incoming: incoming);
    }
    if (stored case [
      String id,
      int seconds,
      String content,
      false,
      bool extended,
      'private',
    ]) {
      final note = extended
          ? JournalNote.decodePayload(
              seconds,
              base64Decode(content),
              extended: true,
            )
          : JournalNote.decode(seconds, utf8.encode(content));
      if (note != null) {
        return JournalEntry(id, note, incoming: false, localOnly: true);
      }
    }
    throw const FormatException('Invalid journal entry');
  }
}
