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

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
