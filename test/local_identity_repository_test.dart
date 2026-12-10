import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onlytwo/features/identity/local_identity_repository.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test(
    'concurrent first loads share one identity and edits survive reopening',
    () async {
      final repository = LocalIdentityRepository();
      final profiles = await Future.wait([
        repository.load(),
        repository.load(),
      ]);
      final first = profiles.first;
      expect(profiles.last.installationId, first.installationId);
      expect(first.displayName, isEmpty);
      expect(first.signingPublicKey, hasLength(44));
      expect(first.agreementPublicKey, hasLength(44));
      expect(first.signingPublicKey, isNot(first.agreementPublicKey));

      await repository.saveDisplayName('  Álex  ');
      final reopened = await LocalIdentityRepository().load();
      expect(reopened.displayName, 'Álex');
      expect(reopened.installationId, first.installationId);
      expect(reopened.signingPublicKey, first.signingPublicKey);
      expect(reopened.agreementPublicKey, first.agreementPublicKey);
    },
  );

  test(
    'a fresh installation generates distinct identifiers and public keys',
    () async {
      final first = await LocalIdentityRepository().load();
      FlutterSecureStorage.setMockInitialValues({});
      final second = await LocalIdentityRepository().load();
      expect(second.installationId, isNot(first.installationId));
      expect(second.signingPublicKey, isNot(first.signingPublicKey));
      expect(second.agreementPublicKey, isNot(first.agreementPublicKey));
    },
  );

  test(
    'an invalid stored identity is reported and never overwritten',
    () async {
      const key = 'onlytwo.local_identity';
      FlutterSecureStorage.setMockInitialValues({key: '{}'});
      final repository = LocalIdentityRepository();
      await expectLater(repository.load(), throwsFormatException);
      await expectLater(
        repository.saveDisplayName('Álex'),
        throwsFormatException,
      );
      expect(await const FlutterSecureStorage().read(key: key), '{}');
    },
  );

  test('rejects invalid names without changing the saved profile', () async {
    final repository = LocalIdentityRepository();
    await repository.load();
    await repository.saveDisplayName('Álex');
    await expectLater(
      repository.saveDisplayName('a' * 41),
      throwsArgumentError,
    );
    await expectLater(repository.saveDisplayName('A\nB'), throwsArgumentError);
    expect((await repository.load()).displayName, 'Álex');
    expect((await repository.saveDisplayName('  ')).displayName, isEmpty);
  });
}
