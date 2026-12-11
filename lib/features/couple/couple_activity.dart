import 'dart:convert';
import 'dart:typed_data';

import 'package:uuid/uuid.dart';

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
  });

  static const _marker = 0xff;
  static const _moodType = 1;
  static const _reactionType = 2;
  static const _headerLength = 23;
  static const _uuidLength = 16;

  final String id;
  final int revision;
  final int value;
  final String? target;

  String get scope => target ?? '';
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
      default:
        return null;
    }
  }

  Uint8List encode() {
    final message = target;
    final bytes = Uint8List(
      _headerLength + (message == null ? 0 : _uuidLength),
    );
    bytes.setRange(0, _uuidLength, Uuid.parse(id));
    bytes[16] = _marker;
    bytes[17] = message == null ? _moodType : _reactionType;
    ByteData.sublistView(bytes).setUint32(18, revision);
    bytes[22] = value;
    if (message != null) {
      bytes.setRange(_headerLength, bytes.length, Uuid.parse(message));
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
