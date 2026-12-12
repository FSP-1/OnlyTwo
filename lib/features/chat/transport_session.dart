import 'dart:async';

import 'package:flutter/widgets.dart';

import '../pairing/pairing_repository.dart';
import 'chat_message.dart';
import 'private_chat_controller.dart';

class TransportSession extends ChangeNotifier {
  TransportSession(this.transport);

  final ChatTransport transport;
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
    this.interval = const Duration(seconds: 10),
  }) {
    _subscription = repository.changes.listen((_) => _evaluate());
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
  final Duration interval;

  late final StreamSubscription<bool> _subscription;
  late final AppLifecycleListener _lifecycle;
  Timer? _timer;
  bool _disposed = false;
  bool _checking = false;
  bool _changedWhileChecking = false;
  bool _sending = false;

  bool get _eligible {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    return !_disposed &&
        isReady() &&
        !isBusy() &&
        !_sending &&
        (lifecycle == null || lifecycle == AppLifecycleState.resumed);
  }

  void configurationChanged() => _evaluate();

  void _evaluate() {
    if (_disposed) return;
    session.update(ready: isReady(), lastActivity: chat.lastPartnerActivity);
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
        _timer ??= Timer(interval, () {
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
      if (await hasPending() &&
          !_disposed &&
          isReady() &&
          !isBusy() &&
          (WidgetsBinding.instance.lifecycleState == null ||
              WidgetsBinding.instance.lifecycleState ==
                  AppLifecycleState.resumed)) {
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
    model.removeListener(_evaluate);
    chat.removeListener(_evaluate);
    unawaited(_subscription.cancel());
    _lifecycle.dispose();
  }
}
