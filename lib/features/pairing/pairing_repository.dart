import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:uuid/uuid.dart';

import '../identity/local_identity_repository.dart';
import 'pairing_protocol.dart';

export 'pairing_protocol.dart' show PairingException, maxPairingCodeLength;

enum PairingStage {
  idle,
  waitingForResponse,
  verify,
  awaitingConfirmation,
  active,
}

class PairingView {
  const PairingView(
    this.stage, {
    this.outgoing,
    this.verificationCode,
    this.peerId,
    this.response,
  });

  final PairingStage stage;
  final String? outgoing;
  final String? verificationCode;
  final String? peerId;
  final String? response;
}

class PairingRepository {
  PairingRepository({
    required this._identity,
    this._storageKey = 'onlytwo.pairing',
    this._clock = DateTime.now,
  });

  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(resetOnError: false),
  );
  static const _lifetime = Duration(minutes: 15);
  static const _clockTolerance = Duration(minutes: 1);

  final LocalIdentityRepository _identity;
  final String _storageKey;
  final DateTime Function() _clock;
  Future<void> _tail = Future.value();

  int get _now => _clock().millisecondsSinceEpoch;

  Future<T> _serial<T>(Future<T> Function() action) {
    final result = _tail.then((_) => action());
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<PairingView> load() => _serial(() async {
    return _view(await _current());
  });

  Future<PairingView> begin() => _serial(() async {
    if (await _current() != null) {
      throw const PairingException('Ya hay una vinculación en curso o activa.');
    }
    final seed = _newSeed();
    final invite = await _makeOffer(
      role: PairingRole.inviter,
      sessionId: const Uuid().v4(),
      expiresAt: _now + _lifetime.inMilliseconds,
      seed: seed,
    );
    return _save(
      _Session(invite: invite, role: PairingRole.inviter, seed: seed),
    );
  });

  Future<PairingView> receive(String input) => _serial(() async {
    final packet = PairingPacket.parse(input);
    final current = await _current();
    if (current?.active ?? false) {
      throw const PairingException('Esta instalación ya está vinculada.');
    }
    switch (packet.kind) {
      case 'invite' when current == null:
        return _acceptInvite(packet);
      case 'response'
          when current != null &&
              current.role == PairingRole.inviter &&
              current.response == null:
        return _acceptResponse(current, packet);
      case 'confirm' when current != null && current.proof != null:
        return _activate(current, packet);
      default:
        throw const PairingException(
          'El código no corresponde al paso actual.',
        );
    }
  });

  Future<PairingView> approve() => _serial(() async {
    final current = await _current();
    if (current == null ||
        current.active ||
        current.response == null ||
        current.proof != null) {
      throw const PairingException(
        'La vinculación no está lista para aprobarse.',
      );
    }
    final secrets = await current.secrets();
    final proof = await secrets.approve(
      current.invite.sessionId,
      current.role,
      _identity,
    );
    return _save(current.withProof(proof));
  });

  Future<PairingView> _acceptInvite(PairingPacket packet) async {
    final invite = PairingOffer(packet, PairingRole.inviter);
    _checkExpiry(invite);
    final self = await _identity.load();
    if (invite.installationId == self.installationId ||
        base64Encode(invite.signingKey) == self.signingPublicKey) {
      throw const PairingException(
        'La invitación pertenece a esta instalación.',
      );
    }
    await invite.verify();
    final seed = _newSeed();
    final response = await _makeOffer(
      role: PairingRole.responder,
      sessionId: invite.sessionId,
      expiresAt: invite.expiresAt,
      seed: seed,
      inviteHash: await invite.packet.digest(),
    );
    return _save(
      _Session(
        invite: invite,
        response: response,
        role: PairingRole.responder,
        seed: seed,
      ),
    );
  }

  Future<PairingView> _acceptResponse(
    _Session current,
    PairingPacket packet,
  ) async {
    final response = PairingOffer(packet, PairingRole.responder);
    final invite = current.invite;
    if (response.sessionId != invite.sessionId ||
        response.expiresAt != invite.expiresAt ||
        response.installationId == invite.installationId ||
        base64Encode(response.signingKey) == base64Encode(invite.signingKey) ||
        response.invitationHash != await invite.packet.digest()) {
      throw const PairingException(
        'La respuesta no corresponde a esta invitación.',
      );
    }
    await response.verify();
    return _save(
      _Session(
        invite: invite,
        response: response,
        role: current.role,
        seed: current.seed,
      ),
    );
  }

  Future<PairingView> _activate(
    _Session current,
    PairingPacket confirmation,
  ) async {
    final secrets = await current.secrets();
    await secrets.verifyConfirmation(
      confirmation,
      current.peer!,
      current.role.peer,
    );
    return _save(
      _Session(
        invite: current.invite,
        response: current.response,
        role: current.role,
        proof: current.proof,
        relationshipKey: await secrets.relationshipKey(),
      ),
    );
  }

  Future<PairingOffer> _makeOffer({
    required PairingRole role,
    required String sessionId,
    required int expiresAt,
    required List<int> seed,
    String inviteHash = '',
  }) async {
    final profile = await _identity.load();
    final ephemeral = await X25519().newKeyPairFromSeed(seed);
    final packet = await PairingPacket.sign([
      role == PairingRole.inviter ? 'invite' : 'response',
      sessionId,
      profile.installationId,
      profile.signingPublicKey,
      profile.agreementPublicKey,
      base64Encode((await ephemeral.extractPublicKey()).bytes),
      expiresAt,
      inviteHash,
    ], _identity);
    return PairingOffer(packet, role);
  }

  List<int> _newSeed() {
    final random = Random.secure();
    return List.generate(32, (_) => random.nextInt(256));
  }

  void _checkExpiry(PairingOffer invite) {
    final remaining = invite.expiresAt - _now;
    if (remaining <= 0 ||
        remaining > (_lifetime + _clockTolerance).inMilliseconds) {
      throw const PairingException(
        'La invitación ha caducado o los relojes no coinciden.',
      );
    }
  }

  Future<_Session?> _current() async {
    final stored = await _storage.read(key: _storageKey);
    if (stored == null) return null;
    final session = _Session.decode(stored);
    if (!session.active && session.invite.expiresAt <= _now) {
      await _storage.delete(key: _storageKey);
      return null;
    }
    return session;
  }

  Future<PairingView> _save(_Session session) async {
    final view = await _view(session);
    _checkExpiry(session.invite);
    await _storage.write(key: _storageKey, value: session.encode());
    return view;
  }

  Future<PairingView> _view(_Session? session) async {
    if (session == null) return const PairingView(PairingStage.idle);
    final peerId = session.peer?.installationId;
    if (session.active) {
      return PairingView(
        PairingStage.active,
        outgoing: session.proof!.token,
        peerId: peerId,
      );
    }
    final responseToSend = session.role == PairingRole.responder
        ? session.response!.packet.token
        : null;
    if (session.response == null) {
      return PairingView(
        PairingStage.waitingForResponse,
        outgoing: session.invite.packet.token,
      );
    }
    final verification = await (await session.secrets()).verificationCode();
    if (session.proof != null) {
      return PairingView(
        PairingStage.awaitingConfirmation,
        outgoing: session.proof!.token,
        verificationCode: verification,
        peerId: peerId,
        response: responseToSend,
      );
    }
    return PairingView(
      PairingStage.verify,
      outgoing: responseToSend,
      verificationCode: verification,
      peerId: peerId,
    );
  }
}

class _Session {
  const _Session({
    required this.invite,
    required this.role,
    this.response,
    this.seed,
    this.proof,
    this.relationshipKey,
  });

  factory _Session.decode(String stored) {
    final data = jsonDecode(stored);
    if (data
        case {
          'version': 1,
          'role': String role,
          'invite': String invite,
          'response': String? response,
          'ephemeralSeed': String? seed,
          'proof': String? proof,
          'relationshipKey': String? key,
        }
        when (key == null && seed != null ||
                key != null && seed == null && proof != null) &&
            (response != null || (role == 'inviter' && proof == null))) {
      final seedBytes = seed == null ? null : base64Decode(seed);
      if ((seedBytes ?? base64Decode(key!)).length != 32) {
        throw const FormatException('Invalid pairing secret length');
      }
      return _Session(
        role: PairingRole.values.byName(role),
        invite: PairingOffer(PairingPacket.parse(invite), PairingRole.inviter),
        response: response == null
            ? null
            : PairingOffer(
                PairingPacket.parse(response),
                PairingRole.responder,
              ),
        seed: seedBytes,
        proof: proof == null ? null : PairingPacket.parse(proof),
        relationshipKey: key,
      );
    }
    throw const FormatException('Invalid pairing state');
  }

  final PairingOffer invite;
  final PairingOffer? response;
  final PairingRole role;
  final List<int>? seed;
  final PairingPacket? proof;
  final String? relationshipKey;

  bool get active => relationshipKey != null;
  PairingOffer? get peer => role == PairingRole.inviter ? response : invite;

  _Session withProof(PairingPacket proof) => _Session(
    invite: invite,
    response: response,
    role: role,
    seed: seed,
    proof: proof,
  );

  Future<PairingSecrets> secrets() => PairingSecrets.derive(
    invite: invite,
    response: response!,
    role: role,
    seed: seed!,
  );

  String encode() => jsonEncode({
    'version': 1,
    'role': role.name,
    'invite': invite.packet.token,
    'response': response?.packet.token,
    'ephemeralSeed': seed == null ? null : base64Encode(seed!),
    'proof': proof?.token,
    'relationshipKey': relationshipKey,
  });
}
