import 'sync_control.dart';

typedef SyncBatch = Future<void> Function({required bool receiptsOnly});

/// The inviter sends first. Before starting or retrying a round, it waits
/// for the responder to confirm that its previous outbound batch has ended.
class NearbySync {
  NearbySync({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;
  static const _retryDelay = Duration(seconds: 6);
  Future<void> _tail = Future.value();
  String? _sessionId;
  SyncControl? _state;
  DateTime? _retryAt;

  Future<void> run({
    required String sessionId,
    required bool leader,
    required Future<void> Function(SyncControl) send,
    required SyncBatch batch,
    required Future<void> Function(SyncControl) complete,
    SyncControl? received,
  }) {
    final work = _tail.then((_) async {
      if (_sessionId != sessionId) {
        _sessionId = sessionId;
        _state = null;
        _retryAt = null;
      }
      try {
        await _run(leader, send, batch, complete, received);
      } catch (_) {
        _state = null;
        _retryAt = null;
        rethrow;
      }
    });
    _tail = work.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return work;
  }

  Future<void> _run(
    bool leader,
    Future<void> Function(SyncControl) send,
    SyncBatch batch,
    Future<void> Function(SyncControl) complete,
    SyncControl? received,
  ) async {
    final state = _state;
    if (received == null || (leader && received.step == SyncStep.request)) {
      final deadline = _retryAt;
      if (deadline != null && _clock().isBefore(deadline)) return;
      final proposal = SyncControl.create(
        leader ? SyncStep.offer : SyncStep.request,
      );
      await send(proposal);
      if (leader) _state = proposal;
      _retryAt = _clock().add(_retryDelay);
      return;
    }
    if (!leader && received.step == SyncStep.offer) {
      await send(received.next(SyncStep.ready));
      _state = received;
      _retryAt = _clock().add(_retryDelay);
      return;
    }
    if (state == null || !state.sameRound(received)) return;

    if (leader &&
        state.step == SyncStep.offer &&
        received.step == SyncStep.ready) {
      await batch(receiptsOnly: false);
      final turn = received.next(SyncStep.turn);
      await send(turn);
      _state = turn;
      _retryAt = _clock().add(_retryDelay);
    } else if (!leader &&
        state.step == SyncStep.offer &&
        received.step == SyncStep.turn) {
      _state = null;
      await batch(receiptsOnly: false);
      await send(received.next(SyncStep.done));
      await complete(received);
      _retryAt = null;
    } else if (leader &&
        state.step == SyncStep.turn &&
        received.step == SyncStep.done) {
      _state = null;
      _retryAt = null;
      await batch(receiptsOnly: true);
      await complete(received);
    }
  }
}
