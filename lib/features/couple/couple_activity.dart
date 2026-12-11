import 'dart:convert';
import 'dart:typed_data';

import 'package:uuid/uuid.dart';

import '../calendar/shared_calendar_event.dart';

enum CoupleMood {
  none('Sin estado', ''),
  happy('De buen ánimo', '😊'),
  calm('Con calma', '🌿'),
  talk('Con ganas de hablar', '💬'),
  hardDay('Día difícil', '💙'),
  space('Necesito espacio', '🌙');

  const CoupleMood(this.label, this.emoji);
  final String label;
  final String emoji;
}

enum CoupleReaction {
  none('Quitar reacción', ''),
  heart('Me encanta', '❤️'),
  hug('Abrazo', '🤗'),
  smile('Sonrisa', '😊');

  const CoupleReaction(this.label, this.emoji);
  final String label;
  final String emoji;
}

class CoupleEvent {
  const CoupleEvent({
    required this.id,
    required this.revision,
    required this.value,
    this.target,
  }) : isCalendar = false,
       details = null;

  const CoupleEvent.calendar({
    required this.id,
    required this.revision,
    required String this.target,
    this.details,
  }) : isCalendar = true,
       value = details == null ? 0 : 1;

  static const _marker = 0xff;
  static const _moodType = 1;
  static const _reactionType = 2;
  static const _calendarType = 3;
  static const _headerLength = 23;
  static const _uuidLength = 16;

  final String id;
  final int revision;
  final int value;
  final String? target;

  final bool isCalendar;
  final CalendarDetails? details;

  static String calendarScope(String id) => 'calendar:$id';

  String get scope => isCalendar ? calendarScope(target!) : target ?? '';
  CoupleMood get mood => CoupleMood.values[value];
  CoupleReaction get reaction => CoupleReaction.values[value];

  static bool matches(List<int> bytes) =>
      bytes.length > _uuidLength && bytes[_uuidLength] == _marker;

  static CoupleEvent? decode(List<int> bytes) {
    if (!matches(bytes) || bytes.length < _headerLength || !_isUuid(bytes, 0)) {
      return null;
    }
    final value = bytes[22];
    final revision = ByteData.sublistView(Uint8List.fromList(bytes))
        .getUint32(18);
    if (revision == 0) return null;
    switch (bytes[17]) {
      case _moodType
          when bytes.length == _headerLength &&
              value < CoupleMood.values.length:
        return CoupleEvent(
          id: Uuid.unparse(bytes),
          revision: revision,
          value: value,
        );
      case _reactionType
          when bytes.length == _headerLength + _uuidLength &&
              value < CoupleReaction.values.length &&
              _isUuid(bytes, _headerLength):
        return CoupleEvent(
          id: Uuid.unparse(bytes),
          revision: revision,
          value: value,
          target: Uuid.unparse(bytes, offset: _headerLength),
        );
      case _calendarType
          when bytes.length >= _headerLength + _uuidLength &&
              _isUuid(bytes, _headerLength):
        final dataOffset = _headerLength + _uuidLength;
        CalendarDetails? details;
        if (value == 1 && bytes.length > dataOffset + 4) {
          final packedDay = ByteData.sublistView(Uint8List.fromList(bytes))
              .getUint32(dataOffset);
          details = CalendarDetails.fromWire(
            packedDay,
            bytes.sublist(dataOffset + 4),
          );
          if (details == null) return null;
        } else if (value != 0 || bytes.length != dataOffset) {
          return null;
        }
        return CoupleEvent.calendar(
          id: Uuid.unparse(bytes),
          revision: revision,
          target: Uuid.unparse(bytes, offset: _headerLength),
          details: details,
        );
      default:
        return null;
    }
  }

  Uint8List encode() {
    final targetId = target;
    final calendar = details;
    final title = calendar == null
        ? const <int>[]
        : utf8.encode(calendar.title);
    final dataOffset = _headerLength + (targetId == null ? 0 : _uuidLength);
    final bytes = Uint8List(
      dataOffset + (calendar == null ? 0 : 4 + title.length),
    );
    bytes.setRange(0, _uuidLength, Uuid.parse(id));
    bytes[16] = _marker;
    bytes[17] = isCalendar
        ? _calendarType
        : targetId == null
        ? _moodType
        : _reactionType;
    final numbers = ByteData.sublistView(bytes);
    numbers.setUint32(18, revision);
    bytes[22] = value;
    if (targetId != null) {
      bytes.setRange(_headerLength, dataOffset, Uuid.parse(targetId));
    }
    if (calendar != null) {
      numbers.setUint32(dataOffset, calendar.packedDay);
      bytes.setRange(dataOffset + 4, bytes.length, title);
    }
    return bytes;
  }

  static bool _isUuid(List<int> bytes, int offset) =>
      bytes[offset + 6] & 0xf0 == 0x40 && bytes[offset + 8] & 0xc0 == 0x80;
}

class PendingCoupleEvent {
  const PendingCoupleEvent(this.event, {required this.pending});

  factory PendingCoupleEvent.decode(Object? stored) {
    if (stored case [String encoded, bool pending]) {
      final event = CoupleEvent.decode(base64Decode(encoded));
      if (event != null) return PendingCoupleEvent(event, pending: pending);
    }
    throw const FormatException('Invalid couple activity entry');
  }

  final CoupleEvent event;
  final bool pending;

  List<Object> encode() => [base64Encode(event.encode()), pending];
}

class CoupleActivity {
  const CoupleActivity({this.own = const {}, this.peer = const {}});

  factory CoupleActivity.decode(Object? stored) {
    if (stored case [List<Object?> own, List<Object?> peer]) {
      return CoupleActivity(own: _decodeEvents(own), peer: _decodeEvents(peer));
    }
    throw const FormatException('Invalid couple activity');
  }

  final Map<String, PendingCoupleEvent> own;
  final Map<String, PendingCoupleEvent> peer;

  CoupleMood get ownMood => own['']?.event.mood ?? CoupleMood.none;
  CoupleMood get peerMood => peer['']?.event.mood ?? CoupleMood.none;
  bool get ownMoodPending => own['']?.pending ?? false;
  bool get isEmpty => own.isEmpty && peer.isEmpty;

  CoupleReaction reactionFor(String id, {required bool incoming}) =>
      (incoming ? own : peer)[id]?.event.reaction ?? CoupleReaction.none;

  CoupleEvent? calendarEvent(String id, {required bool ownWinsTie}) {
    final scope = CoupleEvent.calendarScope(id);
    final local = own[scope]?.event;
    final remote = peer[scope]?.event;
    if (local == null) return remote;
    if (remote == null) return local;
    if (local.details == null && remote.details != null) return local;
    if (remote.details == null && local.details != null) return remote;
    if (local.revision == remote.revision) return ownWinsTie ? local : remote;
    return local.revision > remote.revision ? local : remote;
  }

  List<SharedCalendarEvent> calendarEvents({required bool ownWinsTie}) {
    final ids = {
      for (final entry in [...own.values, ...peer.values])
        if (entry.event.isCalendar) entry.event.target!,
    };
    final events = <SharedCalendarEvent>[];
    for (final id in ids) {
      final details = calendarEvent(id, ownWinsTie: ownWinsTie)?.details;
      if (details != null) events.add(SharedCalendarEvent(id, details));
    }
    events.sort((left, right) {
      final byDay = left.details.day.compareTo(right.details.day);
      if (byDay != 0) return byDay;
      final byTitle = left.details.title.compareTo(right.details.title);
      return byTitle == 0 ? left.id.compareTo(right.id) : byTitle;
    });
    return List.unmodifiable(events);
  }

  CoupleActivity set(
    CoupleEvent event, {
    required bool incoming,
    required bool pending,
  }) {
    final entry = PendingCoupleEvent(event, pending: pending);
    return incoming
        ? CoupleActivity(
            own: own,
            peer: Map.unmodifiable({...peer, event.scope: entry}),
          )
        : CoupleActivity(
            own: Map.unmodifiable({...own, event.scope: entry}),
            peer: peer,
          );
  }

  static Map<String, PendingCoupleEvent> _decodeEvents(List<Object?> values) =>
      Map.unmodifiable({
        for (final entry in values.map(PendingCoupleEvent.decode))
          entry.event.scope: entry,
      });

  List<Object> encode() => [
    own.values.map((entry) => entry.encode()).toList(),
    peer.values.map((entry) => entry.encode()).toList(),
  ];
}
