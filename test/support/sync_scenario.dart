import 'dart:async';
import 'dart:collection';
import 'dart:math';

import 'package:onlytwo/features/chat/private_chat_controller.dart';

List<String> syntheticMessages({
  required int seed,
  required int count,
  required String author,
}) {
  final random = Random(seed);
  const fragments = [
    'Hola',
    'Córdoba',
    'See you',
    '💛',
    'mañana\npor la tarde',
  ];
  return List.generate(count, (index) {
    final fragment = fragments[random.nextInt(fragments.length)];
    return '$author-$index $fragment ${random.nextInt(100000)}';
  });
}

/// Delivers frames in order without platform channels or physical radios.
class SimulatedNearbyLink {
  SimulatedNearbyLink(this.a, this.b);

  final PrivateChatController a;
  final PrivateChatController b;
  final _pending = Queue<({bool fromA, String frame})>();
  int framesDelivered = 0;

  Future<void> fromA(String frame) async =>
      _pending.add((fromA: true, frame: frame));

  Future<void> fromB(String frame) async =>
      _pending.add((fromA: false, frame: frame));

  Future<void> drain({
    required int frameLimit,
    FutureOr<void> Function(String)? onFrame,
  }) async {
    while (_pending.isNotEmpty) {
      if (framesDelivered >= frameLimit) {
        throw StateError('The simulated exchange exceeded $frameLimit frames.');
      }
      final next = _pending.removeFirst();
      if (onFrame != null) await onFrame(next.frame);
      final receiver = next.fromA ? b : a;
      await receiver.receive(next.frame, reply: next.fromA ? fromB : fromA);
      framesDelivered++;
    }
  }
}
