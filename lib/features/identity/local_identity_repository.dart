import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:uuid/uuid.dart';

class LocalProfile {
  const LocalProfile({
    required this.installationId,
    required this.displayName,
    required this.signingPublicKey,
    required this.agreementPublicKey,
  });

  final String installationId;
  final String displayName;
  final String signingPublicKey;
  final String agreementPublicKey;

  static const int maxNameLength = 40;

  static bool isValidName(String name) =>
      name.runes.length <= maxNameLength &&
      !name.runes.any((rune) => rune < 32 || (rune >= 127 && rune <= 159));
}

class LocalIdentityRepository {
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(resetOnError: false),
  );
  LocalIdentityRepository({this._storageKey = 'onlytwo.local_identity'});

  final String _storageKey;

  Future<List<int>> sign(List<int> message) async {
    await _loading;
    final stored = await _storage.read(key: _storageKey);
    if (stored == null) throw StateError('Local identity is missing');
    final record = _IdentityRecord.decode(stored);
    final algorithm = Ed25519();
    final pair = await algorithm.newKeyPairFromSeed(record.signingSeed);
    return (await algorithm.sign(message, keyPair: pair)).bytes;
  }

  Future<LocalProfile>? _loading;

  Future<LocalProfile> load() =>
      _loading ??= _readOrCreate().whenComplete(() => _loading = null);

  Future<LocalProfile> _readOrCreate() async {
    final stored = await _storage.read(key: _storageKey);
    if (stored != null) return _IdentityRecord.decode(stored).toProfile();

    final random = Random.secure();
    final record = _IdentityRecord(
      installationId: const Uuid().v4(),
      displayName: '',
      signingSeed: List.generate(32, (_) => random.nextInt(256)),
      agreementSeed: List.generate(32, (_) => random.nextInt(256)),
    );
    final profile = await record.toProfile();
    await _storage.write(key: _storageKey, value: record.encode());
    return profile;
  }

  Future<LocalProfile> saveDisplayName(String input) async {
    final displayName = input.trim();
    if (!LocalProfile.isValidName(displayName)) {
      throw ArgumentError('Invalid display name');
    }

    await _loading;
    final stored = await _storage.read(key: _storageKey);
    if (stored == null) throw StateError('Local identity is missing');

    final current = _IdentityRecord.decode(stored);
    final updated = _IdentityRecord(
      installationId: current.installationId,
      displayName: displayName,
      signingSeed: current.signingSeed,
      agreementSeed: current.agreementSeed,
    );
    final profile = await updated.toProfile();
    await _storage.write(key: _storageKey, value: updated.encode());
    return profile;
  }
}

class _IdentityRecord {
  const _IdentityRecord({
    required this.installationId,
    required this.displayName,
    required this.signingSeed,
    required this.agreementSeed,
  });

  factory _IdentityRecord.decode(String encoded) {
    final value = jsonDecode(encoded);
    if (value is! Map<String, dynamic> || value['version'] != 1) {
      throw const FormatException('Unsupported local identity record');
    }
    final id = value['installationId'];
    final name = value['displayName'];
    if (id is! String ||
        !_uuidV4.hasMatch(id) ||
        name is! String ||
        !LocalProfile.isValidName(name)) {
      throw const FormatException('Invalid local identity profile');
    }
    return _IdentityRecord(
      installationId: id,
      displayName: name,
      signingSeed: _decodeSeed(value['signingSeed']),
      agreementSeed: _decodeSeed(value['agreementSeed']),
    );
  }

  static final _uuidV4 = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
  );

  final String installationId;
  final String displayName;
  final List<int> signingSeed;
  final List<int> agreementSeed;

  static List<int> _decodeSeed(Object? value) {
    if (value is String) {
      final seed = base64Decode(value);
      if (seed.length == 32) return seed;
    }
    throw const FormatException('Invalid local key');
  }

  String encode() => jsonEncode({
    'version': 1,
    'installationId': installationId,
    'displayName': displayName,
    'signingSeed': base64Encode(signingSeed),
    'agreementSeed': base64Encode(agreementSeed),
  });

  Future<LocalProfile> toProfile() async {
    final signing = await Ed25519().newKeyPairFromSeed(signingSeed);
    final agreement = await X25519().newKeyPairFromSeed(agreementSeed);
    return LocalProfile(
      installationId: installationId,
      displayName: displayName,
      signingPublicKey: base64Encode((await signing.extractPublicKey()).bytes),
      agreementPublicKey: base64Encode(
        (await agreement.extractPublicKey()).bytes,
      ),
    );
  }
}
