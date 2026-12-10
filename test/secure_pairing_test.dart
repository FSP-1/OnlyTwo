import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onlytwo/features/identity/local_identity_repository.dart';
import 'package:onlytwo/features/pairing/pairing_repository.dart';
import 'package:onlytwo/features/pairing/pairing_protocol.dart'
    show PairingPacket;

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  PairingRepository peer(String name, {DateTime Function()? clock}) =>
      PairingRepository(
        identity: LocalIdentityRepository(storageKey: 'identity.$name'),
        storageKey: 'pairing.$name',
        clock: clock ?? DateTime.now,
      );

  test(
    'two peers verify the same code and activate only after mutual approval',
    () async {
      final a = peer('a');
      final b = peer('b');
      final invite = await a.begin();
      final answered = await b.receive(invite.outgoing!);
      final matched = await a.receive(answered.outgoing!);
      expect(matched.verificationCode, answered.verificationCode);
      expect(matched.verificationCode!.replaceAll(' ', ''), hasLength(32));
      expect(matched.stage, PairingStage.verify);

      final proofA = await a.approve();
      await expectLater(
        a.receive(proofA.outgoing!),
        throwsA(isA<PairingException>()),
      );
      await expectLater(
        b.receive(proofA.outgoing!),
        throwsA(isA<PairingException>()),
      );
      final proofB = await peer('b').approve();
      await expectLater(
        a.receive(_tamperSignature(proofB.outgoing!)),
        throwsA(isA<PairingException>()),
      );
      expect((await peer('a').load()).stage, PairingStage.awaitingConfirmation);
      expect(
        (await peer('b').receive(proofA.outgoing!)).stage,
        PairingStage.active,
      );
      expect(
        (await peer('a').receive(proofB.outgoing!)).stage,
        PairingStage.active,
      );
      final aStored = jsonDecode(
        (await const FlutterSecureStorage().read(key: 'pairing.a'))!,
      ) as Map;
      final bStored = jsonDecode(
        (await const FlutterSecureStorage().read(key: 'pairing.b'))!,
      ) as Map;
      expect(
        aStored['session']['relationshipKey'],
        bStored['session']['relationshipKey'],
      );
      expect(
        base64Decode(aStored['session']['relationshipKey'] as String),
        hasLength(32),
      );
      expect(aStored['session']['ephemeralSeed'], isNull);
      expect(bStored['session']['ephemeralSeed'], isNull);
      expect((await peer('b').load()).outgoing, proofB.outgoing);
      await expectLater(peer('a').begin(), throwsA(isA<PairingException>()));
      await expectLater(
        peer('b').receive(invite.outgoing!),
        throwsA(isA<PairingException>()),
      );
    },
  );

  test('rejects a modified signature, own invite, wrong session and expired invite', () async {
    var now = DateTime.utc(2026, 12, 10, 12);
    final a = peer('a', clock: () => now);
    final b = peer('b', clock: () => now);
    final c = peer('c', clock: () => now);
    final original = (await a.begin()).outgoing!;
    await expectLater(
      b.receive(_tamperSignature(original)),
      throwsA(isA<PairingException>()),
    );
    await expectLater(a.receive(original), throwsA(isA<PairingException>()));

    final otherInvite = (await c.begin()).outgoing!;
    final otherResponse = (await b.receive(otherInvite)).outgoing!;
    await expectLater(
      a.receive(otherResponse),
      throwsA(isA<PairingException>()),
    );
    expect((await a.load()).outgoing, original);

    now = now.add(const Duration(minutes: 15));
    expect((await a.load()).stage, PairingStage.idle);
    await expectLater(b.receive(original), throwsA(isA<PairingException>()));
    expect((await a.begin()).outgoing, isNot(original));
  });

  test(
    'rejects a correctly signed invitation with a low-order ephemeral key',
    () async {
      final a = peer('a');
      final b = peer('b');
      final invite = PairingPacket.parse((await a.begin()).outgoing!);
      final fields = invite.body.sublist(1)
        ..[5] = base64Encode(List.filled(32, 0));
      final signed = await PairingPacket.sign(
        fields,
        LocalIdentityRepository(storageKey: 'identity.a'),
      );

      await expectLater(
        b.receive(signed.token),
        throwsA(isA<PairingException>()),
      );
      expect((await b.load()).stage, PairingStage.idle);
    },
  );

  test('a second concurrent invite cannot overwrite the first', () async {
    final a = peer('a');
    final first = a.begin();
    await expectLater(a.begin(), throwsA(isA<PairingException>()));
    expect((await a.load()).outgoing, (await first).outgoing);
  });
}

String _tamperSignature(String token) {
  final envelope = jsonDecode(utf8.decode(base64Url.decode(token))) as List;
  final signature = base64Decode(envelope.last as String)..[0] ^= 1;
  envelope[1] = base64Encode(signature);
  return base64Url.encode(utf8.encode(jsonEncode(envelope)));
}
