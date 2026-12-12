import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

const maxBackupFileBytes = 16 * 1024 * 1024;

class LocalBackup {
  static const minPasswordLength = 12;
  static const _version = 'OnlyTwo Backup v1\n';
  static const _saltLength = 16;
  static const _nonceLength = 12;
  static const _tagLength = 16;
  static const _iterations = 600000;
  static const _overhead =
      _version.length + _saltLength + _nonceLength + _tagLength;

  static bool validPassword(String password) =>
      password.trim().runes.length >= minPasswordLength;

  static Future<Uint8List> encrypt(String json, String password) {
    if (!validPassword(password)) {
      throw const FormatException(
        'Usa una contraseña de al menos 12 caracteres.',
      );
    }
    return Isolate.run(() => _encrypt(json, password));
  }

  static Future<String> decrypt(Uint8List file, String password) {
    if (file.length <= _overhead || file.length > maxBackupFileBytes) {
      throw const FormatException('El tamaño de la copia no es válido.');
    }
    return Isolate.run(() => _decrypt(file, password));
  }

  static Future<SecretKey> _key(String password, List<int> salt) => Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: _iterations,
    bits: 256,
  ).deriveKey(secretKey: SecretKey(utf8.encode(password)), nonce: salt);

  static Future<Uint8List> _encrypt(String json, String password) async {
    final payload = utf8.encode(json);
    if (payload.length > maxBackupFileBytes - _overhead) {
      throw const FormatException('La copia supera el límite de 16 MiB.');
    }
    final random = Random.secure();
    final salt = List<int>.generate(_saltLength, (_) => random.nextInt(256));
    final cipher = AesGcm.with256bits();
    final box = await cipher.encrypt(
      payload,
      secretKey: await _key(password, salt),
      aad: _version.codeUnits,
    );
    return (BytesBuilder(copy: false)
          ..add(_version.codeUnits)
          ..add(salt)
          ..add(box.nonce)
          ..add(box.mac.bytes)
          ..add(box.cipherText))
        .takeBytes();
  }

  static Future<String> _decrypt(Uint8List file, String password) async {
    if (String.fromCharCodes(file.take(_version.length)) != _version) {
      throw const FormatException(
        'Selecciona una copia cifrada de OnlyTwo compatible.',
      );
    }
    final nonceStart = _version.length + _saltLength;
    final tagStart = nonceStart + _nonceLength;
    final salt = Uint8List.sublistView(file, _version.length, nonceStart);
    final box = SecretBox(
      Uint8List.sublistView(file, _overhead),
      nonce: Uint8List.sublistView(file, nonceStart, tagStart),
      mac: Mac(Uint8List.sublistView(file, tagStart, _overhead)),
    );
    try {
      final result = await AesGcm.with256bits().decrypt(
        box,
        secretKey: await _key(password, salt),
        aad: _version.codeUnits,
      );
      return utf8.decode(result);
    } on SecretBoxAuthenticationError {
      throw const FormatException(
        'La contraseña es incorrecta o la copia está dañada.',
      );
    }
  }
}
