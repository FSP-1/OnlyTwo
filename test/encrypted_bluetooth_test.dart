import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onlytwo/features/bluetooth/bluetooth_screen.dart';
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

  test(
    'Bluetooth has independent authenticated directions and replay state',
    () async {
      final a = peer('a');
      final b = peer('b');
      await pair(a, b);

      final sms = await a.sealSms('Por SMS');
      final incoming = await a.sealBluetooth('Por Bluetooth');
      final reverse = await b.sealBluetooth('Respuesta Bluetooth');
      expect(incoming, startsWith('OT6:'));
      expect(await b.openBluetooth(sms), isNull);
      expect(await b.openBluetooth(sms.replaceFirst('OT5:', 'OT6:')), isNull);
      expect(await b.openSms(incoming), isNull);
      expect(await a.openBluetooth(incoming), isNull);
      expect(await b.openSms(sms), 'Por SMS');
      expect(await b.openBluetooth(incoming), 'Por Bluetooth');
      expect(await a.openBluetooth(reverse), 'Respuesta Bluetooth');
      expect(await peer('b').openBluetooth(incoming), isNull);
    },
  );

  test(
    'enforces the Bluetooth payload limit and rejects an altered tag',
    () async {
      final a = peer('a');
      final b = peer('b');
      await pair(a, b);

      final payload = 'é' * 256;
      final frame = await a.sealBluetooth(payload);
      expect(frame, hasLength(751));
      final bytes = base64Url.decode(base64Url.normalize(frame.substring(4)));
      bytes[bytes.length - 1] ^= 1;
      final altered = 'OT6:${base64Url.encode(bytes).replaceAll('=', '')}';
      expect(await b.openBluetooth(altered), isNull);
      expect(await b.openBluetooth(frame), payload);
      await expectLater(a.sealBluetooth('${payload}a'), throwsException);
    },
  );

  test(
    'clears Bluetooth replay state on unlink and rejects old ciphertext',
    () async {
      final a = peer('a');
      final b = peer('b');
      await expectLater(a.sealBluetooth('Sin vínculo'), throwsException);
      await pair(a, b);
      final old = await a.sealBluetooth('Antes');
      expect(await b.openBluetooth(old), 'Antes');

      final archived = (await a.unlink()).archives.single;
      await b.receive(await a.revocationNotice(archived.relationshipId));
      final stored = jsonDecode(
        (await const FlutterSecureStorage().read(key: 'pairing.b'))!,
      ) as Map;
      expect(stored['bluetooth'], isNull);
      await pair(a, b);
      expect(await b.openBluetooth(old), isNull);
      expect(
        await b.openBluetooth(await a.sealBluetooth('Después')),
        'Después',
      );
    },
  );

  testWidgets(
    'loads bonded devices, sends only ciphertext and closes reception',
    (tester) async {
      await tester.runAsync(() => pair(peer('a'), peer('b')));
      const channel = MethodChannel('onlytwo/bluetooth');
      const address = '01:02:03:04:EE:FF';
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        if (call.method == 'devices') {
          return [
            {'address': address, 'name': 'Otro móvil'},
          ];
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      await tester.pumpWidget(
        MaterialApp(home: BluetoothScreen(repository: peer('a'))),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cargar dispositivos'));
      await tester.pumpAndSettle();
      expect(calls.map((call) => call.method), ['permission', 'devices']);
      await tester.tap(find.text('Activar recepción'));
      await tester.pumpAndSettle();
      expect(find.text('Detener recepción'), findsOneWidget);
      await tester.tap(find.byType(DropdownButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Otro móvil · EE:FF').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Mensaje de ida');
      final send = find.text('Enviar por Bluetooth');
      await tester.ensureVisible(send);
      await tester.tap(send);
      await tester.pumpAndSettle();

      final arguments =
          calls.singleWhere((call) => call.method == 'send').arguments as Map;
      expect(arguments.keys, unorderedEquals(['address', 'frame']));
      expect(arguments['address'], address);
      final frame = arguments['frame'] as String;
      expect(frame, startsWith('OT6:'));
      expect(frame, isNot(contains('Mensaje de ida')));
      final reply = await tester.runAsync(() async {
        final b = peer('b');
        expect(await b.openBluetooth(frame), 'Mensaje de ida');
        return b.sealBluetooth('Vuelta autenticada');
      });
      await messenger.handlePlatformMessage(
        channel.name,
        const StandardMethodCodec().encodeMethodCall(
          MethodCall('received', reply),
        ),
        null,
      );
      await tester.pumpAndSettle();
      expect(find.text('Vuelta autenticada'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      expect(calls.last.method, 'stop');
    },
  );
}
