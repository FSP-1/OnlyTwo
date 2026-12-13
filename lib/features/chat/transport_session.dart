import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/l10n/onlytwo_localization.dart';
import '../pairing/pairing_repository.dart';
import 'chat_message.dart';
import 'private_chat_controller.dart';

final _sentFrames = RegExp(r'^Tramas enviadas: (\d+)\.');

String localizedTransportStatus(BuildContext context, String status) {
  final sent = _sentFrames.firstMatch(status);
  if (sent == null) return tr(context, status);
  final summary = tr(context, 'Tramas enviadas: {n}.', {'n': sent[1]!});
  final detail = status.substring(sent.end).trim();
  return detail.isEmpty ? summary : '$summary ${tr(context, detail)}';
}

class TransportSession extends ChangeNotifier {
  TransportSession(this.transport, {required this.activity});

  final ChatTransport transport;
  final Listenable activity;
  bool _ready = false;
  DateTime? _lastActivity;

  String get label => switch (transport) {
    ChatTransport.sms => 'SMS',
    ChatTransport.bluetooth => 'Bluetooth',
    ChatTransport.wifiDirect => 'Wi-Fi Direct',
  };

  bool get ready => _ready;
  DateTime? get lastActivity => _lastActivity;

  void update({required bool ready, required DateTime? lastActivity}) {
    if (_ready == ready && _lastActivity == lastActivity) return;
    _ready = ready;
    _lastActivity = lastActivity;
    notifyListeners();
  }
}

class PendingTransportSync {
  PendingTransportSync({
    required PairingRepository repository,
    required this.session,
    required this.model,
    required this.chat,
    required this.isReady,
    required this.isBusy,
    required this.hasPending,
    required this.synchronize,
  }) {
    _subscription = repository.changes.listen((change) {
      if (change.wakeSync) {
        _recordActivity();
      } else {
        _evaluate();
      }
    });
    session.activity.addListener(_recordActivity);
    _lifecycle = AppLifecycleListener(onStateChange: (_) => _evaluate());
    model.addListener(_evaluate);
    chat.addListener(_evaluate);
    _evaluate();
  }

  final TransportSession session;
  final Listenable model;
  final PrivateChatController chat;
  final bool Function() isReady;
  final bool Function() isBusy;
  final Future<bool> Function() hasPending;
  final Future<bool> Function() synchronize;
  static const _interval = Duration(seconds: 3);
  static const _idleTimeout = Duration(seconds: 10);

  late final StreamSubscription<RelationshipChange> _subscription;
  late final AppLifecycleListener _lifecycle;
  Timer? _timer;
  Timer? _idleTimer;
  bool _wasReady = false;
  bool _disposed = false;
  bool _checking = false;
  bool _changedWhileChecking = false;
  bool _sending = false;

  bool get _eligible => !_sending && _canRun;

  bool get _canRun {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    return !_disposed &&
        _idleTimer != null &&
        isReady() &&
        !isBusy() &&
        (lifecycle == null || lifecycle == AppLifecycleState.resumed);
  }

  void configurationChanged() => _recordActivity();

  void _openActivityWindow() {
    _idleTimer?.cancel();
    _idleTimer = Timer(_idleTimeout, () {
      _idleTimer = null;
      _stopTimer();
    });
  }

  void _recordActivity() {
    if (_disposed) return;
    _openActivityWindow();
    _evaluate();
  }

  void _evaluate() {
    if (_disposed) return;
    final ready = isReady();
    if (ready && !_wasReady) _openActivityWindow();
    _wasReady = ready;
    session.update(ready: ready, lastActivity: chat.lastPartnerActivity);
    if (!_eligible) {
      _stopTimer();
      return;
    }
    if (_checking) {
      _changedWhileChecking = true;
      return;
    }
    unawaited(_schedule());
  }

  Future<void> _schedule() async {
    _checking = true;
    try {
      final pending = await hasPending();
      if (!_eligible || !pending) {
        _stopTimer();
      } else {
        _timer ??= Timer(_interval, () {
          _timer = null;
          unawaited(_send());
        });
      }
    } catch (_) {
      _stopTimer();
    } finally {
      _checking = false;
      if (_changedWhileChecking) {
        _changedWhileChecking = false;
        _evaluate();
      }
    }
  }

  Future<void> _send() async {
    if (!_eligible) return;
    _sending = true;
    try {
      if (await hasPending() && _canRun) {
        await synchronize();
      }
    } catch (_) {
      // The transport remains selected and pending work can be retried.
    } finally {
      _sending = false;
      _evaluate();
    }
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  void dispose() {
    _disposed = true;
    _stopTimer();
    _idleTimer?.cancel();
    session.activity.removeListener(_recordActivity);
    model.removeListener(_evaluate);
    chat.removeListener(_evaluate);
    unawaited(_subscription.cancel());
    _lifecycle.dispose();
  }
}
