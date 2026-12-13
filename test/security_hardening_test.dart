import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onlytwo/core/communication/encrypted_transport_frame.dart';
import 'package:onlytwo/core/security/sensitive_clipboard.dart';
import 'package:onlytwo/features/pairing/pairing_protocol.dart';

import 'private_chat_test.dart' show peer;

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test(
    'accepts a pasted invitation and rejects excessive surrounding input',
    () async {
      final token = (await peer('local').begin()).outgoing!;
      expect(PairingPacket.parse('  $token\n').token, token);
      expect(
        () => PairingPacket.parse('${' ' * (maxPairingCodeLength * 2)}$token'),
        throwsA(isA<PairingException>()),
      );
    },
  );

  test(
    'accepts the minimum and maximum valid frame for each transport',
    () async {
      for (final transport in EncryptedTransport.values) {
        for (final length in [1, transport.maxPlaintextBytes]) {
          final frame = await EncryptedTransportFrame.seal(
            plaintext: List.filled(length, 65),
            transport: transport,
            relationshipId: '51ac54df-0be2-4397-91fb-fa4c295c81df',
            senderRole: 'inviter',
            relationshipKey: List.filled(32, 1),
            sequence: 1,
          );
          expect(EncryptedTransportFrame.parse(frame, transport)?.sequence, 1);
          if (length == transport.maxPlaintextBytes) {
            expect(
              EncryptedTransportFrame.parse('${frame}AAAA', transport),
              isNull,
            );
          }
          expect(
            EncryptedTransportFrame.parse(frame.substring(0, 68), transport),
            isNull,
          );
        }
      }
    },
  );

  testWidgets('sends a copy through the sensitive Android clipboard channel', (
    tester,
  ) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    MethodCall? copied;
    messenger.setMockMethodCallHandler(SensitiveClipboard.channel, (
      call,
    ) async {
      copied = call;
      return null;
    });
    addTearDown(
      () =>
          messenger.setMockMethodCallHandler(SensitiveClipboard.channel, null),
    );
    await SensitiveClipboard.copy('código de prueba');
    expect(copied?.method, 'copy');
    expect(copied?.arguments, 'código de prueba');
  });
}
