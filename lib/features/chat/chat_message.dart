import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../../core/communication/encrypted_transport_frame.dart';

const _messageIdBytes = 16;

enum ChatTransport {
  sms(EncryptedTransport.chatSms),
  bluetooth(EncryptedTransport.chatBluetooth),
  wifiDirect(EncryptedTransport.chatWifiDirect);

  const ChatTransport(this.encryption);

  final EncryptedTransport encryption;

  int get maxTextBytes => encryption.maxPlaintextBytes - _messageIdBytes;
}

enum ChatMessageState { received, unconfirmed, submitted }

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.text,
    required this.localTime,
    required this.state,
  });

  factory ChatMessage.decode(Object? stored) {
    if (stored case [String id, String text, int timestamp, String state]) {
      return ChatMessage(
        id: id,
        text: text,
        localTime: DateTime.fromMillisecondsSinceEpoch(timestamp),
        state: ChatMessageState.values.byName(state),
      );
    }
    throw const FormatException('Invalid chat message');
  }

  final String id;
  final String text;
  final DateTime localTime;
  final ChatMessageState state;

  bool get incoming => state == ChatMessageState.received;

  ChatMessage submitted() => ChatMessage(
    id: id,
    text: text,
    localTime: localTime,
    state: ChatMessageState.submitted,
  );

  List<Object> encode() => [
    id,
    text,
    localTime.millisecondsSinceEpoch,
    state.name,
  ];

  static List<ChatMessage> decodeHistory(Object? value) {
    if (value is List<Object?>) {
      return List.unmodifiable(value.map(ChatMessage.decode));
    }
    throw const FormatException('Invalid chat history');
  }
}

class ChatPayload {
  const ChatPayload(this.id, this.text);

  final String id;
  final String text;

  static ChatPayload? decode(List<int> plaintext) {
    if (plaintext.length <= _messageIdBytes ||
        plaintext[6] & 0xf0 != 0x40 ||
        plaintext[8] & 0xc0 != 0x80) {
      return null;
    }
    try {
      final text = utf8.decode(plaintext.sublist(_messageIdBytes));
      if (text.trim().isEmpty) return null;
      return ChatPayload(Uuid.unparse(plaintext), text);
    } on FormatException {
      return null;
    }
  }

  List<int> encode(ChatTransport transport) {
    final bytes = utf8.encode(text);
    if (text.trim().isEmpty || bytes.length > transport.maxTextBytes) {
      throw TransportException(
        'Escribe entre 1 y ${transport.maxTextBytes} bytes de texto.',
      );
    }
    return [...Uuid.parse(id), ...bytes];
  }
}
