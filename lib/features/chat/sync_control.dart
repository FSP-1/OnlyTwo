import 'dart:convert';

import 'package:uuid/uuid.dart';

enum SyncStep { request, offer, ready, turn, done }

// Control packets are shorter than the minimum chat payload.
class SyncControl {
  const SyncControl(this.step, this.round);

  factory SyncControl.create(SyncStep step) =>
      SyncControl(step, Uuid.parse(const Uuid().v4()).sublist(0, 12));

  final SyncStep step;
  final List<int> round;

  String get roundId => base64Url.encode(round);

  bool sameRound(SyncControl other) {
    for (var index = 0; index < round.length; index++) {
      if (round[index] != other.round[index]) return false;
    }
    return true;
  }

  SyncControl next(SyncStep step) => SyncControl(step, round);

  List<int> encode() => [0x53, 0x01, step.index, ...round];

  static SyncControl? decode(List<int> bytes) {
    if (bytes.length != 15 ||
        bytes[0] != 0x53 ||
        bytes[1] != 0x01 ||
        bytes[2] >= SyncStep.values.length) {
      return null;
    }
    return SyncControl(SyncStep.values[bytes[2]], bytes.sublist(3));
  }
}
