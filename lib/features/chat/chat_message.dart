import 'dart:convert';

import 'package:flutter/widgets.dart' show StringCharacters;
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

  bool fitsText(String text) => utf8.encode(text).length <= maxTextBytes;
}

String? chatTextError(String text, int limit) {
  if (text.trim().isEmpty || text.characters.length > limit) {
    return 'Escribe entre 1 y $limit caracteres.';
  }
  if (utf8.encode(text).length > limit) {
    return 'Acorta el mensaje para enviarlo por este transporte.';
  }
  return null;
}

enum ChatMessageState { received, unconfirmed, submitted, delivered }

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.text,
    required this.localTime,
    required this.state,
    this.receiptPending = false,
  });

  factory ChatMessage.decode(Object? stored) {
    if (stored
        case [
          String id,
          String text,
          int timestamp,
          String state,
          ...List<Object?> extra,
        ]
        when extra.isEmpty || (extra.length == 1 && extra.single is bool)) {
      return ChatMessage(
        id: id,
        text: text,
        localTime: DateTime.fromMillisecondsSinceEpoch(timestamp),
        state: ChatMessageState.values.byName(state),
        receiptPending: extra.isNotEmpty && extra.single == true,
      );
    }
    throw const FormatException('Invalid chat message');
  }

  final String id;
  final String text;
  final DateTime localTime;
  final ChatMessageState state;
  final bool receiptPending;

  bool get incoming => state == ChatMessageState.received;

  bool get needsSync =>
      incoming ? receiptPending : state != ChatMessageState.delivered;

  ChatMessage update(ChatMessageState state, {bool receiptPending = false}) =>
      ChatMessage(
        id: id,
        text: text,
        localTime: localTime,
        state: state,
        receiptPending: receiptPending,
      );

  List<Object> encode() => [
    id,
    text,
    localTime.millisecondsSinceEpoch,
    state.name,
    if (receiptPending) true,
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
    if (plaintext.length < _messageIdBytes ||
        plaintext[6] & 0xf0 != 0x40 ||
        plaintext[8] & 0xc0 != 0x80) {
      return null;
    }
    try {
      if (plaintext.length == _messageIdBytes) {
        return ChatPayload(Uuid.unparse(plaintext), '');
      }
      final text = utf8.decode(plaintext.sublist(_messageIdBytes));
      if (text.trim().isEmpty) return null;
      return ChatPayload(Uuid.unparse(plaintext), text);
    } on FormatException {
      return null;
    }
  }

  bool get isReceipt => text.isEmpty;

  List<int> encodeReceipt() => Uuid.parse(id);

  List<int> encode(ChatTransport transport) {
    final error = chatTextError(text, transport.maxTextBytes);
    if (error != null) throw TransportException(error);
    return [...Uuid.parse(id), ...utf8.encode(text)];
  }
}
