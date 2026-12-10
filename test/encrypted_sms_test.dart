import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onlytwo/features/encrypted_sms/encrypted_sms_screen.dart';
import 'package:onlytwo/features/identity/local_identity_repository.dart';
import 'package:onlytwo/features/pairing/pairing_repository.dart';

PairingRepository peer(String name) => PairingRepository(
  identity: LocalIdentityRepository(storageKey: 'identity.$name'),
  storageKey: 'pairing.$name',
);

Future<void> pair(PairingRepository a, PairingRepository b) async {
  final invite = await a.begin();
  final response = await b.receive(invite.outgoing!);
  await a.receive(response.outgoing!);
  final proofA = await a.approve();
  final proofB = await b.approve();
  await a.receive(proofB.outgoing!);
  await b.receive(proofA.outgoing!);
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('encrypts both directions, rejects a reflection and persists replay protection', () async {
    final a = peer('a');
    final b = peer('b');
    await pair(a, b);

    final first = await a.sealSms('Hola desde A 💛');
    final second = await peer('a').sealSms('Paquete posterior');
    final reply = await b.sealSms('Hola desde B');
    expect(first, startsWith('OT5:'));
    expect(first, isNot(contains('Hola desde A')));
    expect(await a.openSms(first), isNull);
    expect(await a.openSms(reply), 'Hola desde B');

    final bytes = base64Url.decode(base64Url.normalize(first.substring(4)));
    bytes[bytes.length - 1] ^= 1;
    final modified = 'OT5:${base64Url.encode(bytes).replaceAll('=', '')}';
    expect(await b.openSms(modified), isNull);
    expect(await b.openSms(second), 'Paquete posterior');
    expect(await b.openSms(first), 'Hola desde A 💛');
    expect(await peer('b').openSms(first), isNull);
    expect(await peer('b').openSms(second), isNull);
  });

  test(
    'counts UTF-8 bytes and keeps the largest envelope in one SMS',
    () async {
      final a = peer('a');
      final b = peer('b');
      await pair(a, b);

      final payload = '${'é' * 34}a';
      final frame = await a.sealSms(payload);
      expect(frame, hasLength(160));
      expect(frame, matches(r'^OT5:[A-Za-z0-9_-]+$'));
      expect(await b.openSms(frame), payload);
      expect(await b.openSms('$frame='), isNull);
      await expectLater(
        a.sealSms('é' * 35),
        throwsA(isA<SmsTransportException>()),
      );
      await expectLater(a.sealSms(''), throwsA(isA<SmsTransportException>()));
    },
  );

  test('rejects messages older than the receive window and accepts a gap inside it', () async {
    final a = peer('a');
    final b = peer('b');
    await pair(a, b);

    final packets = await Future.wait(
      List.generate(66, (i) => a.sealSms('SMS $i')),
    );
    expect(packets.toSet(), hasLength(66));
    expect(await b.openSms(packets.last), 'SMS 65');
    expect(await b.openSms(packets[2]), 'SMS 2');
    expect(await b.openSms(packets[1]), isNull);
  });

  test('unlink discards transport state and an old envelope cannot cross into a new relationship', () async {
    final a = peer('a');
    final b = peer('b');
    await expectLater(
      a.sealSms('Sin pareja'),
      throwsA(isA<SmsTransportException>()),
    );
    expect(await a.openSms('SMS personal ajeno a OnlyTwo'), isNull);
    await pair(a, b);
    final old = await a.sealSms('Relación anterior');
    expect(await b.openSms(old), 'Relación anterior');
    final archived = (await a.unlink()).archives.single;
    await b.receive(await a.revocationNotice(archived.relationshipId));
    expect(await b.openSms(old), isNull);
    final stored = jsonDecode(
      (await const FlutterSecureStorage().read(key: 'pairing.b'))!,
    ) as Map;
    expect(stored['sms'], isNull);
    await pair(a, b);
    expect(await b.openSms(old), isNull);
    expect(
      await b.openSms(await a.sealSms('Relación nueva')),
      'Relación nueva',
    );
  });

  testWidgets(
    'the Android channel carries ciphertext and only verified text is shown',
    (tester) async {
      await tester.runAsync(() => pair(peer('a'), peer('b')));
      const channel = MethodChannel('onlytwo/encrypted_sms');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      MethodCall? sent;
      messenger.setMockMethodCallHandler(channel, (call) async {
        sent = call;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      await tester.pumpWidget(
        MaterialApp(home: EncryptedSmsScreen(repository: peer('a'))),
      );
      await tester.pumpAndSettle();
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), '+34600123456');
      await tester.enterText(fields.at(1), 'Mensaje de ida');
      final send = find.text('Enviar SMS cifrado');
      await tester.ensureVisible(send);
      await tester.tap(send);
      await tester.pumpAndSettle();

      expect(sent?.method, 'send');
      final data = sent!.arguments as Map;
      expect(data.keys, unorderedEquals(['destination', 'frame']));
      expect(data['destination'], '+34600123456');
      final frame = data['frame'] as String;
      expect(frame, startsWith('OT5:'));
      expect(frame, isNot(contains('Mensaje de ida')));
      final reply = await tester.runAsync(() async {
        final b = peer('b');
        expect(await b.openSms(frame), 'Mensaje de ida');
        return b.sealSms('Respuesta autenticada');
      });

      await messenger.handlePlatformMessage(
        channel.name,
        const StandardMethodCodec().encodeMethodCall(
          MethodCall('received', reply),
        ),
        null,
      );
      await tester.pumpAndSettle();
      expect(find.text('Respuesta autenticada'), findsOneWidget);
      expect(find.textContaining('Android confirmó el envío'), findsOneWidget);
    },
  );
}
