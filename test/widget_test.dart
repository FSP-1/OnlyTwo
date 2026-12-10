import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onlytwo/features/sms_probe/sms_probe_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('onlytwo/sms_probe');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() {
    messenger.setMockMethodCallHandler(channel, (_) async => null);
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
  });

  testWidgets('validates the destination and displays the Android result', (
    tester,
  ) async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return 'A1B2C3D4';
    });
    await tester.pumpWidget(const MaterialApp(home: SmsProbeScreen()));
    await tester.tap(find.text('Enviar SMS de prueba'));
    await tester.pump();
    expect(calls, isEmpty);
    expect(
      find.text('Introduce un número con prefijo internacional.'),
      findsOneWidget,
    );

    await tester.enterText(find.byType(TextFormField), '+34600123456');
    await tester.tap(find.text('Enviar SMS de prueba'));
    await tester.pumpAndSettle();
    expect(calls.single.method, 'send');
    expect(calls.single.arguments, '+34600123456');
    expect(find.textContaining('A1B2C3D4'), findsOneWidget);
  });

  testWidgets('shows an incoming code and a permission error', (tester) async {
    messenger.setMockMethodCallHandler(channel, (_) async {
      throw PlatformException(
        code: 'permission',
        message: 'Permisos SMS denegados.',
      );
    });
    await tester.pumpWidget(const MaterialApp(home: SmsProbeScreen()));
    await messenger.handlePlatformMessage(
      channel.name,
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('received', '1234ABCD'),
      ),
      null,
    );
    await tester.pump();
    expect(find.textContaining('1234ABCD'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField), '+34600123456');
    await tester.tap(find.text('Enviar SMS de prueba'));
    await tester.pumpAndSettle();
    expect(find.text('Permisos SMS denegados.'), findsOneWidget);
  });
}
