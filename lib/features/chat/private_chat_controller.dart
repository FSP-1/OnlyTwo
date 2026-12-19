import 'package:flutter/foundation.dart';

import '../couple/couple_activity.dart';
import '../pairing/pairing_repository.dart';
import 'chat_message.dart';
import 'nearby_sync.dart';
import 'sync_control.dart';

class PrivateChatController extends ChangeNotifier {
  PrivateChatController(this._repository, this._transport);

  final PairingRepository _repository;
  final ChatTransport _transport;
  final _nearby = NearbySync();
  bool _disposed = false;
  bool _profileQueued = false;
  DateTime? lastPartnerActivity;
  final _submittedSmsEvents = <String>{};
  List<ChatMessage> messages = const [];
  CoupleActivity activity = const CoupleActivity();

  int get maxTextBytes => _transport.maxTextBytes;

  Future<void> refresh() async {
    if (!_profileQueued && _transport != ChatTransport.sms) {
      _profileQueued = true;
      try {
        await _repository.publishLocalProfile();
      } catch (_) {
        _profileQueued = false;
      }
    }
    final history = await _repository.loadChat();
    final updates = await _repository.loadCoupleActivity();
    if (_disposed) return;
    messages = history;
    activity = updates;
    notifyListeners();
  }

  Future<void> react(String id, CoupleReaction reaction) async {
    await _repository.setChatReaction(id, reaction);
    await refresh();
  }

  Future<void> receive(
    String frame, {
    Future<void> Function(String)? reply,
  }) async {
    final result = await _repository.receiveChatFrame(_transport, frame);
    if (result.control case final control?) {
      if (reply != null) {
        await synchronizeNearby(
          reply,
          received: control,
          receivedSessionId: result.sessionId,
        );
      }
    } else if (result.changed) {
      lastPartnerActivity = DateTime.now();
      await refresh();
    }
  }

  Future<void> send(String text, Future<void> Function(String) submit) async {
    final pending = await _repository.prepareChatMessage(_transport, text);
    try {
      await refresh();
      if (_disposed) {
        throw const TransportException('La pantalla del chat se cerró.');
      }
      await submit(pending.frame);
      await _repository.confirmChatSubmission(pending.id);
    } finally {
      if (!_disposed) await refresh();
    }
  }

  Future<void> queueNearbyMessage(
    String text,
    Future<void> Function(String) submit,
  ) async {
    final error = chatTextError(text, maxTextBytes);
    if (error != null) throw TransportException(error);
    await _repository.enqueueChatMessage(text);
    await refresh();
    // The local copy is already queued. A failed connection can retry it.
    try {
      await synchronizeNearby(submit);
    } catch (error) {
      if (error is Error) rethrow;
    }
  }

  Future<void> synchronizeNearby(
    Future<void> Function(String) submit, {
    SyncControl? received,
    String? receivedSessionId,
  }) async {
    final session = await _repository.loadNearbySync();
    if (session == null ||
        _disposed ||
        (receivedSessionId != null && receivedSessionId != session.sessionId)) {
      return;
    }
    await _nearby.run(
      sessionId: session.sessionId,
      leader: session.leader,
      received: received,
      send: (control) async {
        if (_disposed) {
          throw const TransportException('La pantalla del chat se cerró.');
        }
        final frame = await _repository.prepareSyncControl(
          _transport,
          control,
          sessionId: session.sessionId,
        );
        if (_disposed) {
          throw const TransportException('La pantalla del chat se cerró.');
        }
        await submit(frame);
      },
      batch: ({required receiptsOnly}) async {
        await synchronize(
          submit,
          receiptsOnly: receiptsOnly,
          sessionId: session.sessionId,
        );
      },
      complete: (control) =>
          _repository.completeNearbyRound(session.sessionId, control),
    );
  }

  bool _eligibleMessage(ChatMessage message, {required bool automatic}) =>
      message.needsSync &&
      (message.incoming ||
          (!automatic ||
              _transport != ChatTransport.sms ||
              message.state != ChatMessageState.submitted));

  bool _eligibleEvent(PendingCoupleEvent entry, {required bool automatic}) =>
      entry.pending &&
      (_transport != ChatTransport.sms ||
          (!entry.event.requiresNearby &&
              (!automatic || !_submittedSmsEvents.contains(entry.event.id))));

  Future<bool> hasPendingAutomaticSync() async {
    final history = await _repository.loadChat();
    if (history.any(
      (message) =>
          _eligibleMessage(message, automatic: true) &&
          (message.incoming || _transport.fitsText(message.text)),
    )) {
      return true;
    }
    final activity = await _repository.loadCoupleActivity();
    final entries = [...activity.own.values, ...activity.peer.values];
    if (_transport == ChatTransport.sms) {
      final activeIds = entries
          .where((entry) => entry.pending)
          .map((entry) => entry.event.id)
          .toSet();
      _submittedSmsEvents.retainAll(activeIds);
    }
    return entries.any((entry) => _eligibleEvent(entry, automatic: true));
  }

  Future<
    ({int sent, int skipped, bool albumHeld, bool journalHeld, bool goalsHeld})
  >
  synchronize(
    Future<void> Function(String) submit, {
    bool automatic = false,
    bool receiptsOnly = false,
    String? sessionId,
  }) async {
    final batch = await _repository.loadSyncQueue(sessionId: sessionId);
    final history = batch.messages;
    final pending = [
      ...history.where(
        (message) =>
            message.incoming && _eligibleMessage(message, automatic: automatic),
      ),
      if (!receiptsOnly)
        ...history.where(
          (message) =>
              !message.incoming &&
              _eligibleMessage(message, automatic: automatic),
        ),
    ];
    var sent = 0;
    var skipped = 0;
    var albumHeld = false;
    var journalHeld = false;
    var goalsHeld = false;
    try {
      for (final message in pending) {
        if (_disposed) break;
        final frame = await _repository.prepareChatRetry(
          _transport,
          message.id,
        );
        if (frame == null) {
          if (!message.incoming && !_transport.fitsText(message.text)) {
            skipped++;
          }
          continue;
        }
        if (_disposed) break;
        await submit(frame);
        if (message.incoming) {
          await _repository.confirmChatReceiptSubmission(message.id);
        } else {
          await _repository.confirmChatSubmission(message.id);
        }
        sent++;
      }
      if (!_disposed) {
        final activity = batch.activity;
        final sms = _transport == ChatTransport.sms;
        albumHeld =
            sms &&
            [
              ...activity.peer.values,
              ...activity.own.values,
            ].any((entry) => entry.pending && entry.event.isSharedAlbum);
        journalHeld =
            sms &&
            [
              ...activity.peer.values,
              ...activity.own.values,
            ].any((entry) => entry.pending && entry.event.isJournal);
        goalsHeld =
            sms &&
            [
              ...activity.peer.values,
              ...activity.own.values,
            ].any((entry) => entry.pending && entry.event.isGoal);
        final pendingEvents = [
          for (final entry in activity.peer.values)
            if (_eligibleEvent(entry, automatic: automatic))
              (id: entry.event.id, incoming: true),
          for (final entry in activity.own.values)
            if (!receiptsOnly && _eligibleEvent(entry, automatic: automatic))
              (id: entry.event.id, incoming: false),
        ];
        for (final entry in pendingEvents) {
          if (_disposed) break;
          final frame = await _repository.prepareCoupleRetry(
            _transport,
            entry.id,
            incoming: entry.incoming,
          );
          if (frame == null || _disposed) continue;
          await submit(frame);
          if (entry.incoming) {
            await _repository.confirmCoupleReceiptSubmission(entry.id);
          } else if (sms) {
            _submittedSmsEvents.add(entry.id);
          }
          sent++;
        }
      }
      return (
        sent: sent,
        skipped: skipped,
        albumHeld: albumHeld,
        journalHeld: journalHeld,
        goalsHeld: goalsHeld,
      );
    } finally {
      if (!_disposed) await refresh();
    }
  }

  static String syncStatus(
    ({int sent, int skipped, bool albumHeld, bool journalHeld, bool goalsHeld})
    result,
  ) {
    final status = [
      if (result.skipped > 0)
        'Se enviaron ${result.sent} tramas. ${result.skipped} mensajes requieren un transporte con mayor capacidad.'
      else if (result.sent > 0)
        'Tramas enviadas: ${result.sent}.',
      if (result.albumHeld)
        'Los recuerdos pendientes requieren Bluetooth o Wi-Fi Direct.',
      if (result.goalsHeld)
        'Las metas pendientes requieren Bluetooth o Wi-Fi Direct.',
      if (result.journalHeld)
        'Las entradas pendientes requieren Bluetooth o Wi-Fi Direct.',
    ];
    return status.isEmpty ? 'No hay cambios pendientes.' : status.join(' ');
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
