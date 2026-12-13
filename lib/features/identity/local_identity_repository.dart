import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:uuid/uuid.dart';

import '../album/album_photo.dart';

enum ProfileSetup { profile, tutorial, ready }

class LocalProfile {
  const LocalProfile({
    required this.installationId,
    required this.displayName,
    required this.signingPublicKey,
    required this.agreementPublicKey,
    this.birthday,
    this.photo,
    this.setup = ProfileSetup.ready,
  });

  final String installationId;
  final String displayName;
  final String signingPublicKey;
  final String agreementPublicKey;
  final DateTime? birthday;
  final Uint8List? photo;
  final ProfileSetup setup;

  static DateTime civilDate(DateTime value) =>
      DateTime.utc(value.year, value.month, value.day);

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

  Future<LocalProfile> loadForStartup() =>
      _loading ??= _readOrCreate(firstRun: true)
          .whenComplete(() => _loading = null);

  Future<LocalProfile> _readOrCreate({bool firstRun = false}) async {
    final stored = await _storage.read(key: _storageKey);
    if (stored != null) return _IdentityRecord.decode(stored).toProfile();

    final random = Random.secure();
    final record = _IdentityRecord(
      installationId: const Uuid().v4(),
      displayName: '',
      setup: firstRun ? ProfileSetup.profile : ProfileSetup.ready,
      signingSeed: List.generate(32, (_) => random.nextInt(256)),
      agreementSeed: List.generate(32, (_) => random.nextInt(256)),
    );
    final profile = await record.toProfile();
    await _storage.write(key: _storageKey, value: record.encode());
    return profile;
  }

  Future<LocalProfile> saveDisplayName(String input) => _edit((current) {
    final name = input.trim();
    if (!LocalProfile.isValidName(name)) {
      throw ArgumentError('Invalid display name');
    }
    return current.withProfile(
      name,
      current.birthday,
      current.photo,
      current.setup,
    );
  });

  Future<LocalProfile> saveProfile(
    String input, {
    required DateTime? birthday,
    required Uint8List? photo,
  }) => _edit((current) {
    final name = input.trim();
    final day = birthday == null ? null : LocalProfile.civilDate(birthday);
    final onboarding = current.setup == ProfileSetup.profile;
    final today = LocalProfile.civilDate(DateTime.now());
    if (!LocalProfile.isValidName(name) ||
        name.isEmpty ||
        (onboarding && day == null) ||
        (day != null && (day.year < 1900 || day.isAfter(today))) ||
        (photo != null && !AlbumPhoto.supportsImage(photo))) {
      throw ArgumentError('Invalid profile');
    }
    return current.withProfile(
      name,
      day,
      photo,
      onboarding ? ProfileSetup.tutorial : current.setup,
    );
  });

  Future<LocalProfile> finishTutorial() => _edit((current) {
    if (current.setup == ProfileSetup.profile) {
      throw StateError('The profile is incomplete');
    }
    return current.withProfile(
      current.displayName,
      current.birthday,
      current.photo,
      ProfileSetup.ready,
    );
  });

  Future<void> _writes = Future.value();

  Future<LocalProfile> _edit(_IdentityRecord Function(_IdentityRecord) change) {
    final operation = _writes.then((_) async {
      await _loading;
      final stored = await _storage.read(key: _storageKey);
      if (stored == null) throw StateError('Local identity is missing');
      final updated = change(_IdentityRecord.decode(stored));
      final profile = await updated.toProfile();
      await _storage.write(key: _storageKey, value: updated.encode());
      return profile;
    });
    _writes = operation.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return operation;
  }
}

class _IdentityRecord {
  const _IdentityRecord({
    required this.installationId,
    required this.displayName,
    required this.signingSeed,
    required this.agreementSeed,
    this.birthday,
    this.photo,
    this.setup = ProfileSetup.ready,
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
      birthday: switch (value['birthday']) {
        final int ms => DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true),
        _ => null,
      },
      photo: switch (value['photo']) {
        final String encoded => base64Decode(encoded),
        _ => null,
      },
      setup:
          ProfileSetup.values.asNameMap()[value['setup']] ?? ProfileSetup.ready,
    );
  }

  static final _uuidV4 = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
  );

  final String installationId;
  final String displayName;
  final List<int> signingSeed;
  final List<int> agreementSeed;
  final DateTime? birthday;
  final Uint8List? photo;
  final ProfileSetup setup;

  _IdentityRecord withProfile(
    String name,
    DateTime? birthday,
    Uint8List? photo,
    ProfileSetup setup,
  ) => _IdentityRecord(
    installationId: installationId,
    displayName: name,
    signingSeed: signingSeed,
    agreementSeed: agreementSeed,
    birthday: birthday,
    photo: photo,
    setup: setup,
  );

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
    if (birthday != null) 'birthday': birthday!.millisecondsSinceEpoch,
    if (photo != null) 'photo': base64Encode(photo!),
    'setup': setup.name,
  });

  Future<LocalProfile> toProfile() async {
    final signing = await Ed25519().newKeyPairFromSeed(signingSeed);
    final agreement = await X25519().newKeyPairFromSeed(agreementSeed);
    return LocalProfile(
      installationId: installationId,
      displayName: displayName,
      birthday: birthday,
      photo: photo,
      setup: setup,
      signingPublicKey: base64Encode((await signing.extractPublicKey()).bytes),
      agreementPublicKey: base64Encode(
        (await agreement.extractPublicKey()).bytes,
      ),
    );
  }
}
