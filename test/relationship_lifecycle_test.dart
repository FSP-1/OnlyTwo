import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onlytwo/features/identity/local_identity_repository.dart';
import 'package:onlytwo/features/pairing/pairing_repository.dart';
import 'package:onlytwo/features/pairing/pairing_screen.dart';

const _storage = FlutterSecureStorage();
final _rejects = throwsA(isA<PairingException>());

PairingRepository _peer(String name) => PairingRepository(
  identity: LocalIdentityRepository(storageKey: 'identity.$name'),
  storageKey: 'pairing.$name',
);

Future<Map<String, dynamic>> _stored(String name) async =>
    jsonDecode((await _storage.read(key: 'pairing.$name'))!)
        as Map<String, dynamic>;

Future<({String invite, String proofA})> _connect(
  PairingRepository a,
  PairingRepository b,
) async {
  final invite = (await a.begin()).outgoing!;
  final response = (await b.receive(invite)).outgoing!;
  await a.receive(response);
  final proofA = (await a.approve()).outgoing!;
  final proofB = (await b.approve()).outgoing!;
  await a.receive(proofB);
  await b.receive(proofA);
  return (invite: invite, proofA: proofA);
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('unlinks locally, removes the key, rejects replays, and allows a distinct relationship', () async {
    final a = _peer('a');
    final b = _peer('b');
    final original = await _connect(a, b);
    final oldKey = (await _stored('a'))['session']['relationshipKey'] as String;
    final oldState = await a.unlink();
    final archive = oldState.archives.single;

    expect(oldState.stage, PairingStage.idle);
    expect(oldState.outgoing, isNull);
    expect(archive.endedLocally, isTrue);
    expect((await _stored('a'))['session'], isNull);
    expect((await _storage.read(key: 'pairing.a'))!, isNot(contains(oldKey)));
    expect(
      (await _peer('a').load()).archives.single.relationshipId,
      archive.relationshipId,
    );
    expect((await b.load()).stage, PairingStage.active);
    await expectLater(a.receive(original.proofA), _rejects);

    final notice = await _peer('a').revocationNotice(archive.relationshipId);
    final remote = await b.receive(notice);
    expect(remote.stage, PairingStage.idle);
    expect(remote.archives.single.relationshipId, archive.relationshipId);
    expect(remote.archives.single.endedLocally, isFalse);
    expect((await _stored('b'))['session'], isNull);
    await expectLater(b.receive(original.invite), _rejects);
    await expectLater(b.revocationNotice(archive.relationshipId), _rejects);

    final next = await _connect(a, b);
    expect(next.invite, isNot(original.invite));
    final current = await b.load();
    expect(current.stage, PairingStage.active);
    expect(current.archives.single.relationshipId, archive.relationshipId);
    expect((await _stored('a'))['session']['relationshipKey'], isNot(oldKey));
    await expectLater(b.receive(notice), _rejects);
    expect((await b.load()).stage, PairingStage.active);
  });

  test('a tampered notice leaves the waiting peer unchanged, and a valid one closes it', () async {
    final a = _peer('a');
    final b = _peer('b');
    final invite = (await a.begin()).outgoing!;
    await a.receive((await b.receive(invite)).outgoing!);
    await a.approve();
    await a.receive((await b.approve()).outgoing!);
    expect((await b.load()).stage, PairingStage.awaitingConfirmation);

    final archive = (await a.unlink()).archives.single;
    final notice = await a.revocationNotice(archive.relationshipId);
    final altered = jsonDecode(utf8.decode(base64Url.decode(notice))) as List;
    (altered.first as List)[3] = 'wrong recipient';
    final token = base64Url.encode(utf8.encode(jsonEncode(altered)));
    await expectLater(b.receive(token), _rejects);
    final invalidSignature =
        jsonDecode(utf8.decode(base64Url.decode(notice))) as List;
    final signature = base64Decode(invalidSignature.last as String)..[0] ^= 1;
    invalidSignature[1] = base64Encode(signature);
    await expectLater(
      b.receive(base64Url.encode(utf8.encode(jsonEncode(invalidSignature)))),
      _rejects,
    );
    expect((await b.load()).stage, PairingStage.awaitingConfirmation);

    expect((await b.receive(notice)).stage, PairingStage.idle);
    expect((await _stored('b'))['session'], isNull);
  });

  test(
    'can close and archive an active relationship stored by Spec 003',
    () async {
      final a = _peer('a');
      await _connect(a, _peer('b'));
      final legacy = (await _stored('a'))['session'];
      await _storage.write(key: 'pairing.a', value: jsonEncode(legacy));

      expect((await _peer('a').load()).stage, PairingStage.active);
      final result = await _peer('a').unlink();
      expect(result.stage, PairingStage.idle);
      expect(result.archives, hasLength(1));
      expect((await _stored('a'))['version'], 2);
    },
  );

  testWidgets(
    'requires confirmation and copies a notice from archived history',
    (tester) async {
      await tester.runAsync(() => _connect(_peer('a'), _peer('b')));
      final a = _peer('a');

      String? copied;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        const MethodChannel('onlytwo/sensitive_clipboard'),
        (call) async {
          if (call.method == 'copy') {
            copied = call.arguments as String;
          }
          return null;
        },
      );
      addTearDown(
        () => messenger.setMockMethodCallHandler(
          const MethodChannel('onlytwo/sensitive_clipboard'),
          null,
        ),
      );

      await tester.pumpWidget(MaterialApp(home: PairingScreen(repository: a)));
      await tester.pumpAndSettle();
      final unlink = find.widgetWithText(OutlinedButton, 'Desvincular');
      await tester.ensureVisible(unlink);
      await tester.tap(unlink);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(find.text('Instalación vinculada'), findsOneWidget);

      await tester.tap(unlink);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Desvincular'));
      await tester.pumpAndSettle();

      expect(find.text('Crear invitación'), findsOneWidget);
      expect(find.text('Relaciones archivadas'), findsOneWidget);
      final history = find.text('Relaciones archivadas');
      await tester.ensureVisible(history);
      await tester.tap(history);
      await tester.pumpAndSettle();
      final archive = find.text('Desvinculada en este móvil');
      await tester.ensureVisible(archive);
      await tester.tap(archive);
      await tester.pumpAndSettle();
      final notice = find.text('Copiar aviso de desvinculación');
      await tester.ensureVisible(notice);
      await tester.tap(notice);
      await tester.pumpAndSettle();
      expect(copied, isNotNull);
      final remote = await tester.runAsync(() => _peer('b').receive(copied!));
      expect(remote!.stage, PairingStage.idle);
    },
  );
}
