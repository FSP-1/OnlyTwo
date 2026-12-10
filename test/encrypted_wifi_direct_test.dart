import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onlytwo/features/identity/local_identity_repository.dart';
import 'package:onlytwo/features/pairing/pairing_repository.dart';
import 'package:onlytwo/features/wifi_direct/wifi_direct_screen.dart';

PairingRepository peer(String name) => PairingRepository(
  identity: LocalIdentityRepository(storageKey: 'identity.$name'),
  storageKey: 'pairing.$name',
);

Future<void> pair(PairingRepository a, PairingRepository b) async {
  final invitation = await a.begin();
  final response = await b.receive(invitation.outgoing!);
  await a.receive(response.outgoing!);
  final proofA = await a.approve();
  final proofB = await b.approve();
  await a.receive(proofB.outgoing!);
  await b.receive(proofA.outgoing!);
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test(
    'Wi-Fi Direct separates both directions and the other transports',
    () async {
      final a = peer('a');
      final b = peer('b');
      await pair(a, b);

      final sms = await a.sealSms('SMS');
      final bluetooth = await a.sealBluetooth('Bluetooth');
      final wifi = await a.sealWifiDirect('Solo por Wi-Fi Direct');
      final response = await b.sealWifiDirect('Respuesta');
      expect(wifi, startsWith('OT7:'));
      expect(await b.openWifiDirect(sms.replaceFirst('OT5:', 'OT7:')), isNull);
      expect(
        await b.openWifiDirect(bluetooth.replaceFirst('OT6:', 'OT7:')),
        isNull,
      );
      expect(await b.openSms(wifi), isNull);
      expect(await b.openBluetooth(wifi), isNull);
      expect(await a.openWifiDirect(wifi), isNull);
      expect(await a.openWifiDirect(response), 'Respuesta');
      expect(await b.openWifiDirect(wifi), 'Solo por Wi-Fi Direct');
      expect(await peer('b').openWifiDirect(wifi), isNull);
      expect(await b.openSms(sms), 'SMS');
      expect(await b.openBluetooth(bluetooth), 'Bluetooth');
    },
  );

  test('Wi-Fi Direct enforces frame size and authentication', () async {
    final a = peer('a');
    final b = peer('b');
    await pair(a, b);
    final text = 'é' * 512;
    final wire = await a.sealWifiDirect(text);
    expect(wire, hasLength(1434));
    final bytes = base64Url.decode(base64Url.normalize(wire.substring(4)));
    bytes.last ^= 1;
    final altered = 'OT7:${base64Url.encode(bytes).replaceAll('=', '')}';
    expect(await b.openWifiDirect(altered), isNull);
    expect(await b.openWifiDirect(wire), text);
    await expectLater(
      a.sealWifiDirect('${text}a'),
      throwsA(isA<TransportException>()),
    );
  });

  test(
    'unlink erases Wi-Fi Direct counters and invalidates previous frames',
    () async {
      final a = peer('a');
      final b = peer('b');
      await expectLater(
        a.sealWifiDirect('Sin relación'),
        throwsA(isA<TransportException>()),
      );
      await pair(a, b);
      final old = await a.sealWifiDirect('Antes');
      expect(await b.openWifiDirect(old), 'Antes');

      final archived = (await a.unlink()).archives.single;
      await b.receive(await a.revocationNotice(archived.relationshipId));
      final stored = jsonDecode(
        (await const FlutterSecureStorage().read(key: 'pairing.b'))!,
      ) as Map;
      expect(stored['wifiDirect'], isNull);
      expect(await b.openWifiDirect(old), isNull);
      await pair(a, b);
      expect(await b.openWifiDirect(old), isNull);
      expect(
        await b.openWifiDirect(await a.sealWifiDirect('Después')),
        'Después',
      );
    },
  );

  testWidgets(
    'discovers and joins a peer, sends encrypted frames, and closes the group',
    (tester) async {
      await tester.runAsync(() => pair(peer('a'), peer('b')));
      const channel = MethodChannel('onlytwo/wifi_direct');
      const address = '01:02:03:04:EE:FF';
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      Future<void> event(String method, Object? arguments) async {
        await messenger.handlePlatformMessage(
          channel.name,
          const StandardMethodCodec().encodeMethodCall(
            MethodCall(method, arguments),
          ),
          null,
        );
        await tester.pumpAndSettle();
      }

      await tester.pumpWidget(
        MaterialApp(home: WifiDirectScreen(repository: peer('a'))),
      );
      await tester.pumpAndSettle();
      expect(find.text('Enviar por Wi-Fi Direct'), findsNothing);
      await tester.tap(find.text('Buscar móviles'));
      await tester.pumpAndSettle();
      expect(calls.map((call) => call.method), ['permission', 'discover']);
      await event('state', {'phase': 'discovering', 'status': 'Buscando…'});
      await event('peers', [
        {'address': address, 'name': 'Otro móvil'},
      ]);
      await tester.tap(find.byType(DropdownButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Otro móvil · EE:FF').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Conectar al grupo'));
      await tester.pumpAndSettle();
      expect(calls.last.method, 'connect');
      expect(calls.last.arguments, address);
      await event('state', {'phase': 'connecting', 'status': 'Creando grupo…'});
      expect(find.text('Enviar por Wi-Fi Direct'), findsNothing);
      await event('state', {
        'phase': 'ready',
        'status': 'Conexión Wi-Fi Direct lista.',
      });

      await tester.enterText(find.byType(TextField), 'Mensaje de ida');
      final send = find.text('Enviar por Wi-Fi Direct');
      await tester.ensureVisible(send);
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(calls.last.method, 'send');
      final frame = calls.last.arguments as String;
      expect(frame, startsWith('OT7:'));
      expect(frame, isNot(contains('Mensaje de ida')));
      final reply = await tester.runAsync(() async {
        final b = peer('b');
        expect(await b.openWifiDirect(frame), 'Mensaje de ida');
        return b.sealWifiDirect('Vuelta autenticada');
      });
      await event('received', reply);
      expect(find.text('Vuelta autenticada'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      expect(calls.last.method, 'stop');
    },
  );
}
