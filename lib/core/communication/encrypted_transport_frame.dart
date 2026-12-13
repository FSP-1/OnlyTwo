import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

const maxSmsPlaintextBytes = 69;
const maxBluetoothPlaintextBytes = 512;
const maxWifiDirectPlaintextBytes = 1024;

enum EncryptedTransport {
  sms('OT5:', 'onlytwo-encrypted-sms-v1', maxSmsPlaintextBytes, 160),
  bluetooth(
    'OT6:',
    'onlytwo-encrypted-bluetooth-v1',
    maxBluetoothPlaintextBytes,
    751,
  ),
  wifiDirect(
    'OT7:',
    'onlytwo-encrypted-wifi-direct-v1',
    maxWifiDirectPlaintextBytes,
    1434,
  ),
  chatSms('OC5:', 'onlytwo-chat-sms-v1', maxSmsPlaintextBytes, 160),
  chatBluetooth(
    'OC6:',
    'onlytwo-chat-bluetooth-v1',
    maxBluetoothPlaintextBytes,
    751,
  ),
  chatWifiDirect(
    'OC7:',
    'onlytwo-chat-wifi-direct-v1',
    maxWifiDirectPlaintextBytes,
    1434,
  );

  const EncryptedTransport(
    this.prefix,
    this.keyContext,
    this.maxPlaintextBytes,
    this.maxWireLength,
  );

  final String prefix;
  final String keyContext;
  final int maxPlaintextBytes;
  final int maxWireLength;
}

const _relationshipBytes = 16;
const _nonceOffset = 20;
const _headerBytes = 32;
const _tagBytes = 16;
const _maxSequence = 0xffffffff;
const _receiveWindow = 64;
final _alphabet = RegExp(r'^[A-Za-z0-9_-]+$');

class TransportException implements Exception {
  const TransportException(this.message);

  final String message;
}

class EncryptedTransportFrame {
  EncryptedTransportFrame._(this._bytes, this._transport);

  final Uint8List _bytes;
  final EncryptedTransport _transport;

  static final _cipher = AesGcm.with256bits();

  int get sequence =>
      ByteData.sublistView(_bytes).getUint32(_relationshipBytes);

  static EncryptedTransportFrame? parse(
    String wire,
    EncryptedTransport transport,
  ) {
    if (!wire.startsWith(transport.prefix) ||
        wire.length < 70 ||
        wire.length > transport.maxWireLength) {
      return null;
    }
    final encoded = wire.substring(transport.prefix.length);
    if (!_alphabet.hasMatch(encoded)) return null;
    try {
      final bytes = base64Url.decode(base64Url.normalize(encoded));
      final plaintextLength = bytes.length - _headerBytes - _tagBytes;
      if (plaintextLength <= 0 || plaintextLength > transport.maxPlaintextBytes) {
        return null;
      }
      final frame = EncryptedTransportFrame._(bytes, transport);
      if (frame.sequence == 0 || frame._encode() != encoded) return null;
      return frame;
    } on FormatException {
      return null;
    }
  }

  static Future<String> seal({
    required List<int> plaintext,
    required EncryptedTransport transport,
    required String relationshipId,
    required String senderRole,
    required List<int> relationshipKey,
    required int sequence,
  }) async {
    if (plaintext.isEmpty || plaintext.length > transport.maxPlaintextBytes) {
      throw TransportException(
        'Escribe entre 1 y ${transport.maxPlaintextBytes} bytes de texto.',
      );
    }
    final relation = _relationBytes(relationshipId);
    final nonce = _cipher.newNonce();
    final header = Uint8List(_headerBytes)
      ..setRange(0, _relationshipBytes, relation)
      ..setRange(_nonceOffset, _headerBytes, nonce);
    ByteData.sublistView(header).setUint32(_relationshipBytes, sequence);
    final box = await _cipher.encrypt(
      plaintext,
      secretKey: await _key(relationshipKey, relation, senderRole, transport),
      nonce: nonce,
      aad: [...ascii.encode(transport.prefix), ...header],
    );
    final frame = EncryptedTransportFrame._(
      Uint8List.fromList([...header, ...box.cipherText, ...box.mac.bytes]),
      transport,
    );
    return '${transport.prefix}${frame._encode()}';
  }

  Future<List<int>?> open({
    required String relationshipId,
    required String senderRole,
    required List<int> relationshipKey,
  }) async {
    final relation = _relationBytes(relationshipId);
    for (var index = 0; index < _relationshipBytes; index++) {
      if (_bytes[index] != relation[index]) return null;
    }
    final tagStart = _bytes.length - _tagBytes;
    final box = SecretBox(
      Uint8List.sublistView(_bytes, _headerBytes, tagStart),
      nonce: Uint8List.sublistView(_bytes, _nonceOffset, _headerBytes),
      mac: Mac(Uint8List.sublistView(_bytes, tagStart)),
    );
    try {
      return await _cipher.decrypt(
        box,
        secretKey: await _key(
          relationshipKey,
          relation,
          senderRole,
          _transport,
        ),
        aad: [...ascii.encode(_transport.prefix), ..._bytes.take(_headerBytes)],
      );
    } on SecretBoxAuthenticationError {
      return null;
    }
  }

  String _encode() => base64Url.encode(_bytes).replaceAll('=', '');

  static List<int> _relationBytes(String id) {
    final hex = id.replaceAll('-', '');
    return List.generate(_relationshipBytes, (index) {
      final offset = index * 2;
      return int.parse(hex.substring(offset, offset + 2), radix: 16);
    });
  }

  static Future<SecretKey> _key(
    List<int> root,
    List<int> relation,
    String role,
    EncryptedTransport transport,
  ) => Hkdf(hmac: Hmac.sha256(), outputLength: 32).deriveKey(
    secretKey: SecretKey(root),
    nonce: relation,
    info: ascii.encode('${transport.keyContext}/$role'),
  );
}

class TransportCounters {
  const TransportCounters(this.sent, this._received);

  factory TransportCounters.decode(Object? data) {
    if (data case [int sent, List<Object?> received]
        when sent >= 0 &&
            sent <= _maxSequence &&
            received.length <= _receiveWindow &&
            received.every(
              (value) => value is int && value > 0 && value <= _maxSequence,
            )) {
      return TransportCounters(sent, List<int>.unmodifiable(received));
    }
    throw const FormatException('Invalid transport counters');
  }

  static const empty = TransportCounters(0, []);
  final int sent;
  final List<int> _received;

  TransportCounters reserve() {
    if (sent == _maxSequence) {
      throw const TransportException(
        'Se agotó el contador de este transporte.',
      );
    }
    return TransportCounters(sent + 1, _received);
  }

  TransportCounters? accepting(int sequence) {
    final high = _received.fold(0, max);
    if (sequence <= high - _receiveWindow || _received.contains(sequence)) {
      return null;
    }
    final floor = max(high, sequence) - _receiveWindow;
    return TransportCounters(sent, [
      ..._received.where((value) => value > floor),
      sequence,
    ]);
  }

  List<Object> toJson() => [sent, _received];
}
