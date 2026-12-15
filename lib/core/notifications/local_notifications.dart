import 'dart:async';

import 'package:flutter/services.dart';

/// Platform operations shared by notification sources. A scope owns only its
/// own scheduled notifications and can reconcile them independently.
class LocalNotifications {
  const LocalNotifications();

  static const _channel = MethodChannel('onlytwo/local_notifications');

  Future<bool> requestPermission() async =>
      await _channel.invokeMethod<bool>('permission') == true;

  Future<DateTime?> time(String scope, String id) async {
    final millis = await _channel.invokeMethod<int>('time', {
      'scope': scope,
      'id': id,
    });
    return millis == null ? null : DateTime.fromMillisecondsSinceEpoch(millis);
  }

  Future<void> schedule(
    String scope, {
    required String id,
    required int revision,
    required DateTime time,
    required bool english,
  }) => _channel.invokeMethod<void>('schedule', {
    'scope': scope,
    'id': id,
    'revision': revision,
    'time': time.millisecondsSinceEpoch,
    'english': english,
  });

  Future<void> cancel(String scope, String id) =>
      _channel.invokeMethod<void>('cancel', {'scope': scope, 'id': id});

  Future<void> _reconcile(String scope, Map<String, int> revisions) =>
      _channel.invokeMethod<void>('reconcile', {
        'scope': scope,
        'revisions': revisions,
      });

  NotificationObserver observe({
    required String scope,
    required Stream<bool> changes,
    required Future<Map<String, int>> Function() currentRevisions,
  }) => NotificationObserver._(this, scope, changes, currentRevisions);
}

class NotificationObserver {
  NotificationObserver._(
    this._notifications,
    this._scope,
    Stream<bool> changes,
    this._currentRevisions,
  ) {
    _subscription = changes.listen((immediate) {
      _generation++;
      _refresh?.cancel();
      if (immediate) {
        unawaited(_reconcileInBackground());
      } else {
        _refresh = Timer(
          const Duration(milliseconds: 350),
          _reconcileInBackground,
        );
      }
    });
    unawaited(_reconcileInBackground());
  }

  final LocalNotifications _notifications;
  final String _scope;
  final Future<Map<String, int>> Function() _currentRevisions;
  late final StreamSubscription<bool> _subscription;
  Timer? _refresh;
  bool _disposed = false;
  int _generation = 0;

  Future<void> _reconcile() async {
    if (_disposed) return;
    final generation = ++_generation;
    final revisions = await _currentRevisions();
    if (_disposed || generation != _generation) return;
    await _notifications._reconcile(_scope, revisions);
  }

  Future<void> _reconcileInBackground() async {
    try {
      await _reconcile();
    } on Exception {
      // A later source update can retry an unavailable platform service.
    }
  }

  void dispose() {
    _disposed = true;
    _refresh?.cancel();
    unawaited(_subscription.cancel());
  }
}
