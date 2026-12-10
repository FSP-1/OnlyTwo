import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

const maxSmsPlaintextBytes = 69;
const _prefix = 'OT5:';
const _relationshipBytes = 16;
const _nonceOffset = 20;
const _headerBytes = 32;
const _tagBytes = 16;
const _maxSequence = 0xffffffff;
const _receiveWindow = 64;
final _alphabet = RegExp(r'^[A-Za-z0-9_-]+$');

class SmsTransportException implements Exception {
  const SmsTransportException(this.message);

  final String message;
}

class EncryptedSmsFrame {
  EncryptedSmsFrame._(this._bytes);

  final Uint8List _bytes;

  static final _cipher = AesGcm.with256bits();

  int get sequence =>
      ByteData.sublistView(_bytes).getUint32(_relationshipBytes);

  static EncryptedSmsFrame? parse(String wire) {
    if (!wire.startsWith(_prefix) || wire.length < 70 || wire.length > 160) {
      return null;
    }
    final encoded = wire.substring(_prefix.length);
    if (!_alphabet.hasMatch(encoded)) return null;
    try {
      final bytes = base64Url.decode(base64Url.normalize(encoded));
      final frame = EncryptedSmsFrame._(bytes);
      if (frame.sequence == 0 || frame._encode() != encoded) return null;
      return frame;
    } on FormatException {
      return null;
    }
  }

  static Future<String> seal({
    required String text,
    required String relationshipId,
    required String senderRole,
    required List<int> relationshipKey,
    required int sequence,
  }) async {
    final plaintext = utf8.encode(text);
    if (plaintext.isEmpty || plaintext.length > maxSmsPlaintextBytes) {
      throw const SmsTransportException('Escribe entre 1 y 69 bytes de texto.');
    }
    final relation = _relationBytes(relationshipId);
    final nonce = _cipher.newNonce();
    final header = Uint8List(_headerBytes)
      ..setRange(0, _relationshipBytes, relation)
      ..setRange(_nonceOffset, _headerBytes, nonce);
    ByteData.sublistView(header).setUint32(_relationshipBytes, sequence);
    final box = await _cipher.encrypt(
      plaintext,
      secretKey: await _key(relationshipKey, relation, senderRole),
      nonce: nonce,
      aad: [...ascii.encode(_prefix), ...header],
    );
    final frame = EncryptedSmsFrame._(
      Uint8List.fromList([...header, ...box.cipherText, ...box.mac.bytes]),
    );
    return '$_prefix${frame._encode()}';
  }

  Future<String?> open({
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
      final plaintext = await _cipher.decrypt(
        box,
        secretKey: await _key(relationshipKey, relation, senderRole),
        aad: [...ascii.encode(_prefix), ..._bytes.take(_headerBytes)],
      );
      return utf8.decode(plaintext);
    } on SecretBoxAuthenticationError {
      return null;
    } on FormatException {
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
  ) => Hkdf(hmac: Hmac.sha256(), outputLength: 32).deriveKey(
    secretKey: SecretKey(root),
    nonce: relation,
    info: ascii.encode('onlytwo-encrypted-sms-v1/$role'),
  );
}

class SmsCounters {
  const SmsCounters(this.sent, this._received);

  factory SmsCounters.decode(Object? data) {
    if (data case [int sent, List<Object?> received]
        when sent >= 0 &&
            sent <= _maxSequence &&
            received.length <= _receiveWindow &&
            received.every(
              (value) => value is int && value > 0 && value <= _maxSequence,
            )) {
      return SmsCounters(sent, List<int>.unmodifiable(received));
    }
    throw const FormatException('Invalid SMS counters');
  }

  static const empty = SmsCounters(0, []);
  final int sent;
  final List<int> _received;

  SmsCounters reserve() {
    if (sent == _maxSequence) {
      throw const SmsTransportException(
        'Se agotó el contador de SMS de este vínculo.',
      );
    }
    return SmsCounters(sent + 1, _received);
  }

  SmsCounters? accepting(int sequence) {
    final high = _received.fold(0, max);
    if (sequence <= high - _receiveWindow || _received.contains(sequence)) {
      return null;
    }
    final floor = max(high, sequence) - _receiveWindow;
    return SmsCounters(sent, [
      ..._received.where((value) => value > floor),
      sequence,
    ]);
  }

  List<Object> toJson() => [sent, _received];
}
