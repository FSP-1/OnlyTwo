import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onlytwo/core/device/local_photo_picker.dart';
import 'package:onlytwo/features/identity/local_identity_repository.dart';
import 'package:onlytwo/features/journal/couple_journal_screen.dart';
import 'package:onlytwo/main.dart';

final _photo = base64Decode(
  '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRofHh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/2wBDAQkJCQwLDBgNDRgyIRwhMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjL/wAARCAACAAIDASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwD1Siiisz3D/9k=',
);

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  testWidgets('opens the read-only guide from an archived feature', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: CoupleJournalScreen.archived(entries: [])),
    );
    await tester.tap(find.byTooltip('Ayuda'));
    await tester.pumpAndSettle();
    expect(find.text('Ayuda · Diario de pareja'), findsOneWidget);
    expect(
      find.text(
        'Consulta el contenido de esta relación en modo de solo lectura.',
      ),
      findsOneWidget,
    );
  });

  test(
    'preserves the installation and resumes from the saved setup stage',
    () async {
      final repository = LocalIdentityRepository();
      final initial = await repository.loadForStartup();
      expect(initial.setup, ProfileSetup.profile);
      await expectLater(repository.finishTutorial(), throwsStateError);
      await expectLater(
        repository.saveProfile('Ana', birthday: null, photo: null),
        throwsArgumentError,
      );
      await expectLater(
        repository.saveProfile('Ana', birthday: DateTime(3000), photo: null),
        throwsArgumentError,
      );
      await expectLater(
        repository.saveProfile(
          'Ana',
          birthday: DateTime(2000),
          photo: Uint8List(10),
        ),
        throwsArgumentError,
      );
      final tutorial = await repository.saveProfile(
        ' Ana ',
        birthday: DateTime(2000, 3, 5),
        photo: _photo,
      );
      expect(tutorial.setup, ProfileSetup.tutorial);
      final reopened = LocalIdentityRepository();
      final saved = await reopened.loadForStartup();
      expect(saved.installationId, initial.installationId);
      expect(saved.signingPublicKey, initial.signingPublicKey);
      expect(saved.agreementPublicKey, initial.agreementPublicKey);
      expect(saved.birthday, DateTime.utc(2000, 3, 5));
      expect(saved.photo, _photo);
      expect(saved.displayName, 'Ana');
      await reopened.finishTutorial();
      await reopened.saveProfile(
        'Ana M.',
        birthday: DateTime(2001, 3, 5),
        photo: null,
      );
      final edited = await LocalIdentityRepository().loadForStartup();
      expect(edited.setup, ProfileSetup.ready);
      expect(edited.birthday, DateTime.utc(2001, 3, 5));
      expect(edited.photo, isNull);
    },
  );

  test(
    'opens an old identity directly and preserves it when editing',
    () async {
      const key = 'onlytwo.local_identity';
      const storage = FlutterSecureStorage();
      final old = await LocalIdentityRepository().load();
      final data =
          jsonDecode((await storage.read(key: key))!) as Map<String, dynamic>;
      data.remove('setup');
      data['displayName'] = 'Nombre anterior';
      await storage.write(key: key, value: jsonEncode(data));
      final repository = LocalIdentityRepository();
      final profile = await repository.loadForStartup();
      expect(profile.setup, ProfileSetup.ready);
      expect(profile.displayName, 'Nombre anterior');
      expect(profile.birthday, isNull);
      expect(profile.installationId, old.installationId);
      final updated = await repository.saveProfile(
        'Nombre nuevo',
        birthday: null,
        photo: null,
      );
      expect(updated.setup, ProfileSetup.ready);
      expect(updated.signingPublicKey, old.signingPublicKey);
    },
  );

  testWidgets(
    'creates a profile, resumes the tutorial and opens contextual help',
    (tester) async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        LocalPhotoPicker.channel,
        (_) async => _photo,
      );
      addTearDown(
        () =>
            messenger.setMockMethodCallHandler(LocalPhotoPicker.channel, null),
      );

      await tester.pumpWidget(const OnlyTwoApp());
      await tester.pumpAndSettle();
      expect(find.text('Crea tu perfil'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), 'Alex');
      await tester.tap(find.text('Añadir foto'));
      await tester.pumpAndSettle();
      expect(find.text('Cambiar foto'), findsOneWidget);
      await tester.tap(find.text('Elegir fecha de nacimiento'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aceptar'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Continuar'));
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();
      expect(find.text('Cómo vincular los móviles'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(const OnlyTwoApp());
      await tester.pumpAndSettle();
      expect(find.text('Cómo vincular los móviles'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Ir a vincular'), 150);
      await tester.tap(find.text('Ir a vincular'));
      await tester.pumpAndSettle();
      expect(find.text('Vincular dispositivos'), findsOneWidget);
      await tester.tap(find.byTooltip('Ayuda'));
      await tester.pumpAndSettle();
      expect(find.text('Ayuda · Vincular dispositivos'), findsOneWidget);
      expect(find.text('Comparad los códigos'), findsOneWidget);
      await tester.tap(find.text('Ver todas las guías'));
      await tester.pumpAndSettle();
      expect(find.text('Ayuda de OnlyTwo'), findsOneWidget);
      await tester.tap(find.text('Calendario compartido'));
      await tester.pumpAndSettle();
      expect(find.text('Ayuda · Calendario compartido'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(const OnlyTwoApp());
      await tester.pumpAndSettle();
      expect(find.text('Nuestro espacio'), findsOneWidget);
      await tester.tap(find.text('Ajustes'));
      await tester.pumpAndSettle();
      expect(find.text('Cambiar foto'), findsOneWidget);
      final name = find.byType(TextFormField);
      await tester.enterText(name, 'Alex M.');
      await tester.ensureVisible(find.text('Guardar perfil'));
      await tester.tap(find.text('Guardar perfil'));
      await tester.pumpAndSettle();
      expect(find.text('Perfil guardado.'), findsOneWidget);
      final profile = await tester.runAsync(
        () => LocalIdentityRepository().load(),
      );
      expect(profile!.displayName, 'Alex M.');
      expect(profile.photo, _photo);
      expect(profile.birthday, isNotNull);
    },
  );
}
