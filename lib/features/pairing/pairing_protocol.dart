import 'dart:convert';

import 'package:cryptography/cryptography.dart';

import '../identity/local_identity_repository.dart';

const _version = 'onlytwo-pairing-v1';
const maxPairingCodeLength = 2048;

enum PairingRole {
  inviter,
  responder;

  PairingRole get peer => this == inviter ? responder : inviter;
}

class PairingException implements Exception {
  const PairingException(this.message);

  final String message;
}

class PairingPacket {
  const PairingPacket._(this.token, this.body, this.signature);

  factory PairingPacket.parse(String input) {
    try {
      if (input.length > maxPairingCodeLength * 2) {
        throw const FormatException();
      }
      final token = input.trim();
      if (token.length > maxPairingCodeLength) throw const FormatException();
      final decoded = jsonDecode(utf8.decode(base64Url.decode(token)));
      if (decoded case [List<Object?> body, String signature]) {
        if (body.length >= 2 &&
            body.first == _version &&
            _encode(body, signature) == token) {
          return PairingPacket._(token, body, _bytes(signature, 64));
        }
      }
      throw const FormatException();
    } on FormatException {
      throw const PairingException('El código de vinculación no es válido.');
    }
  }

  static Future<PairingPacket> sign(
    List<Object?> fields,
    LocalIdentityRepository identity,
  ) async {
    final body = [_version, ...fields];
    final signature = await identity.sign(utf8.encode(jsonEncode(body)));
    return PairingPacket._(
      _encode(body, base64Encode(signature)),
      body,
      signature,
    );
  }

  static String _encode(List<Object?> body, String signature) =>
      base64Url.encode(utf8.encode(jsonEncode([body, signature])));

  final String token;
  final List<Object?> body;
  final List<int> signature;

  Object? get kind => body[1];

  Future<bool> verifies(List<int> signingKey) => Ed25519().verify(
    utf8.encode(jsonEncode(body)),
    signature: Signature(
      signature,
      publicKey: SimplePublicKey(signingKey, type: KeyPairType.ed25519),
    ),
  );

  Future<String> digest() async =>
      base64Encode((await Sha256().hash(utf8.encode(token))).bytes);
}

class PairingOffer {
  PairingOffer(PairingPacket packet, PairingRole role) : packet = packet {
    final expectedKind = role == PairingRole.inviter ? 'invite' : 'response';
    if (packet.body
        case [
          _version,
          String kind,
          String session,
          String installation,
          String signing,
          String agreement,
          String ephemeral,
          int expiry,
          String inviteHash,
        ]
        when kind == expectedKind &&
            _uuid.hasMatch(session) &&
            _uuid.hasMatch(installation)) {
      sessionId = session;
      installationId = installation;
      signingKey = _bytes(signing, 32);
      _bytes(agreement, 32);
      ephemeralKey = _bytes(ephemeral, 32);
      expiresAt = expiry;
      invitationHash = inviteHash;
      if (role == PairingRole.responder) {
        _bytes(inviteHash, 32);
      } else if (inviteHash.isNotEmpty) {
        throw _invalid;
      }
    } else {
      throw _invalid;
    }
  }

  static const _invalid = PairingException(
    'La invitación o respuesta no es válida.',
  );
  static final _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
  );

  final PairingPacket packet;
  late final String sessionId;
  late final String installationId;
  late final List<int> signingKey;
  late final List<int> ephemeralKey;
  late final int expiresAt;
  late final String invitationHash;

  Future<void> verify() async {
    if (!await packet.verifies(signingKey)) throw _invalid;
  }
}

class PairingSecrets {
  const PairingSecrets._(this._agreement, this._transcript);

  static Future<PairingSecrets> derive({
    required PairingOffer invite,
    required PairingOffer response,
    required PairingRole role,
    required List<int> seed,
  }) async {
    final peer = role == PairingRole.inviter ? response : invite;
    final algorithm = X25519();
    final ownKeyPair = await algorithm.newKeyPairFromSeed(seed);
    final agreement = await algorithm.sharedSecretKey(
      keyPair: ownKeyPair,
      remotePublicKey: SimplePublicKey(
        peer.ephemeralKey,
        type: KeyPairType.x25519,
      ),
    );
    final secret = await agreement.extractBytes();
    if (secret.every((byte) => byte == 0)) {
      throw const PairingException(
        'La clave de la otra instalación no es válida.',
      );
    }
    final transcript = await Sha256().hash(
      utf8.encode(jsonEncode([invite.packet.token, response.packet.token])),
    );
    return PairingSecrets._(agreement, transcript.bytes);
  }

  final SecretKey _agreement;
  final List<int> _transcript;

  Future<SecretKey> _key(String label, int size) =>
      Hkdf(hmac: Hmac.sha256(), outputLength: size).deriveKey(
        secretKey: _agreement,
        nonce: _transcript,
        info: utf8.encode('$_version/$label'),
      );

  Future<String> verificationCode() async {
    final bytes = await (await _key('verification', 16)).extractBytes();
    final hex = bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    return RegExp(r'.{4}')
        .allMatches(hex.toUpperCase())
        .map((part) => part[0]!)
        .join(' ');
  }

  Future<String> relationshipKey() async =>
      base64Encode(await (await _key('relationship', 32)).extractBytes());

  Future<Mac> _confirmation(PairingRole role) async =>
      Hmac.sha256().calculateMac(
        utf8.encode('$_version/confirm/${role.name}'),
        secretKey: await _key('confirmation', 32),
      );

  Future<PairingPacket> approve(
    String sessionId,
    PairingRole role,
    LocalIdentityRepository identity,
  ) async => PairingPacket.sign([
    'confirm',
    sessionId,
    role.name,
    base64Encode((await _confirmation(role)).bytes),
  ], identity);

  Future<void> verifyConfirmation(
    PairingPacket packet,
    PairingOffer peer,
    PairingRole peerRole,
  ) async {
    if (packet.body
        case [_version, 'confirm', String session, String role, String proof]
        when session == peer.sessionId && role == peerRole.name) {
      final supplied = Mac(_bytes(proof, 32));
      if (supplied == await _confirmation(peerRole) &&
          await packet.verifies(peer.signingKey)) {
        return;
      }
    }
    throw const PairingException(
      'La confirmación no corresponde a la otra instalación.',
    );
  }
}

List<int> _bytes(String encoded, int length) {
  try {
    final bytes = base64Decode(encoded);
    if (bytes.length == length && base64Encode(bytes) == encoded) return bytes;
  } on FormatException {
    // All invalid encodings are reported as invalid pairing codes.
  }
  throw const PairingException('El código de vinculación no es válido.');
}
