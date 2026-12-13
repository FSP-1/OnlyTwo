import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onlytwo/features/home/couple_home_screen.dart';
import 'package:onlytwo/features/identity/local_identity_repository.dart';
import 'package:onlytwo/features/pairing/pairing_repository.dart';
import 'package:onlytwo/main.dart';

import 'private_chat_test.dart' show pair;

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test(
    'summarizes the active relationship and reads links from older versions',
    () async {
      final date = DateTime(2026, 12, 8, 12);
      final a = PairingRepository(
        identity: LocalIdentityRepository(storageKey: 'identity.a'),
        storageKey: 'pairing.a',
        clock: () => date,
      );
      final b = PairingRepository(
        identity: LocalIdentityRepository(storageKey: 'identity.b'),
        storageKey: 'pairing.b',
        clock: () => date,
      );
      expect((await a.loadCoupleSummary()).stage, PairingStage.idle);
      await pair(a, b);
      await a.enqueueChatMessage('Pendiente');
      final summary = await a.loadCoupleSummary();
      expect(summary.stage, PairingStage.active);
      expect(summary.linkedAt, date);
      expect(summary.pendingMessages, 1);

      const storage = FlutterSecureStorage();
      final stored = jsonDecode((await storage.read(key: 'pairing.a'))!) as Map;
      (stored['session'] as Map).remove('linkedAt');
      await storage.write(key: 'pairing.a', value: jsonEncode(stored));
      final legacy = await a.loadCoupleSummary();
      expect(legacy.stage, PairingStage.active);
      expect(legacy.linkedAt, isNull);
      expect(legacy.pendingMessages, 1);
      await a.unlink();
      final archived = await a.loadCoupleSummary();
      expect(archived.stage, PairingStage.idle);
      expect(archived.pendingMessages, 0);
      expect(archived.archivedRelationships, 1);
    },
  );

  testWidgets('starts on Inicio and opens Chat, Nosotros and Ajustes', (
    tester,
  ) async {
    await tester.runAsync(() => LocalIdentityRepository().load());
    await tester.pumpWidget(const OnlyTwoApp());
    await tester.pumpAndSettle();
    expect(find.text('Nuestro espacio'), findsOneWidget);
    expect(find.text('Preparad vuestro espacio'), findsOneWidget);

    await tester.tap(find.text('Vincular dispositivos'));
    await tester.pumpAndSettle();
    expect(find.text('Crear invitación'), findsOneWidget);
    await tester.tap(find.text('Chat'));
    await tester.pumpAndSettle();
    expect(find.text('Chat privado'), findsOneWidget);
    await tester.tap(find.text('Ajustes'));
    await tester.pumpAndSettle();
    expect(find.text('Mi perfil'), findsOneWidget);
    expect(find.text('Identificador de instalación'), findsOneWidget);
    await tester.tap(find.text('Inicio'));
    await tester.pumpAndSettle();
    expect(find.text('Nuestro espacio'), findsOneWidget);
  });

  testWidgets(
    'shows elapsed local days and queued messages on a narrow phone',
    (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final linked = DateTime(2026, 12, 8, 23, 58);
      PairingRepository repository(
        String key,
        LocalIdentityRepository identity,
      ) => PairingRepository(
        identity: identity,
        storageKey: key,
        clock: () => linked,
      );

      final identity = LocalIdentityRepository(storageKey: 'identity.home');
      await tester.runAsync(() async {
        final a = repository('pairing.home', identity);
        final b = repository(
          'pairing.peer',
          LocalIdentityRepository(storageKey: 'identity.peer'),
        );
        await pair(a, b);
        await a.enqueueChatMessage('Contenido privado');
      });

      var chatOpened = false;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('es', 'ES'),
          supportedLocales: const [Locale('es', 'ES')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: CoupleHomeScreen(
            identity: identity,
            repository: repository('pairing.home', identity),
            onChat: () {
              chatOpened = true;
            },
            onCouple: () {},
            clock: () => DateTime(2026, 12, 9, 0, 5),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('1 día de vínculo'), findsOneWidget);
      expect(find.textContaining('8 de diciembre de 2026'), findsOneWidget);
      expect(find.text('1 mensaje pendiente'), findsOneWidget);
      expect(find.text('Contenido privado'), findsNothing);
      await tester.tap(find.text('Chat privado'));
      expect(chatOpened, isTrue);
      expect(tester.takeException(), isNull);
    },
  );
}
