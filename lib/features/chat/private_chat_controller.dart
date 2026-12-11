import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../pairing/pairing_repository.dart';
import 'chat_message.dart';

class PrivateChatController extends ChangeNotifier {
  PrivateChatController(this._repository, this._transport);

  final PairingRepository _repository;
  final ChatTransport _transport;
  bool _disposed = false;
  List<ChatMessage> messages = const [];

  int get maxTextBytes => _transport.maxTextBytes;

  Future<void> refresh() async {
    final history = await _repository.loadChat();
    if (_disposed) return;
    messages = history;
    notifyListeners();
  }

  Future<void> receive(String frame) async {
    if (await _repository.acceptChatMessage(_transport, frame)) {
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

  Future<({int sent, int skipped})> synchronize(
    Future<void> Function(String) submit,
  ) async {
    final history = await _repository.loadChat();
    final pending = [
      ...history.where((message) => message.incoming && message.needsSync),
      ...history.where((message) => !message.incoming && message.needsSync),
    ];
    var sent = 0;
    var skipped = 0;
    try {
      for (final message in pending) {
        if (_disposed) break;
        final frame = await _repository.prepareChatRetry(
          _transport,
          message.id,
        );
        if (frame == null) {
          if (!message.incoming &&
              utf8.encode(message.text).length > maxTextBytes) {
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
      return (sent: sent, skipped: skipped);
    } finally {
      if (!_disposed) await refresh();
    }
  }

  static String syncStatus(({int sent, int skipped}) result) {
    if (result.skipped > 0) {
      return 'Se enviaron ${result.sent} tramas. ${result.skipped} mensajes requieren un transporte con mayor capacidad.';
    }
    return result.sent == 0
        ? 'No hay mensajes ni acuses pendientes.'
        : 'Tramas enviadas: ${result.sent}.';
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
