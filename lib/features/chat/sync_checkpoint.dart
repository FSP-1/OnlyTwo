enum NearbySyncMode { initial, incremental, recovery }

class SyncCheckpoint {
  const SyncCheckpoint({this.lastCompletedRound, this.pendingRound});

  factory SyncCheckpoint.decode(Object? stored) => switch (stored) {
    null => const SyncCheckpoint(),
    [String? lastCompleted, String? pending] => SyncCheckpoint(
      lastCompletedRound: lastCompleted,
      pendingRound: pending,
    ),
    _ => throw const FormatException('Invalid sync checkpoint'),
  };

  final String? lastCompletedRound;
  final String? pendingRound;

  NearbySyncMode get mode => pendingRound != null
      ? NearbySyncMode.recovery
      : lastCompletedRound == null
      ? NearbySyncMode.initial
      : NearbySyncMode.incremental;

  bool get isEmpty => lastCompletedRound == null && pendingRound == null;

  List<String?> encode() => [lastCompletedRound, pendingRound];
}
