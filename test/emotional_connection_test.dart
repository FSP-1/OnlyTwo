import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onlytwo/features/chat/chat_message.dart';
import 'package:onlytwo/features/couple/couple_activity.dart';
import 'package:onlytwo/features/couple/emotional_connection_sheet.dart';
import 'package:onlytwo/features/pairing/pairing_repository.dart';

import 'private_chat_test.dart' show pair, peer;

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test(
    'syncs the longest mood note and independent gestures with their receipts',
    () async {
      final a = peer('a');
      final b = peer('b');
      await pair(a, b);

      final tooLong = 'é' * 24;
      await expectLater(
        a.setMood(CoupleMood.worried, note: tooLong),
        throwsA(isA<TransportException>()),
      );
      final note = 'é' * 23;
      await a.setMood(CoupleMood.worried, note: note);
      await a.sendGesture(CoupleGesture.hug);
      await a.sendGesture(CoupleGesture.thinking);
      final events = (await a.loadCoupleActivity()).own.values
          .map((entry) => entry.event)
          .toList();
      expect(events, hasLength(3));

      const transport = ChatTransport.sms;
      for (final event in events) {
        final wire = await a.prepareCoupleRetry(
          transport,
          event.id,
          incoming: false,
        );
        expect(wire, isNotNull);
        expect(await b.acceptChatMessage(transport, wire!), isTrue);
        final receipt = await b.prepareCoupleRetry(
          transport,
          event.id,
          incoming: true,
        );
        expect(await a.acceptChatMessage(transport, receipt!), isTrue);
      }
      final received = await peer('b').loadCoupleActivity();
      expect(received.peerMood, CoupleMood.worried);
      expect(received.peerMoodNote, note);
      expect(received.latestPeerGesture, CoupleGesture.thinking);
      expect((await a.loadCoupleActivity()).ownGesturePending, isFalse);

      await a.setMood(CoupleMood.none, note: 'Texto residual');
      final cleared = (await a.loadCoupleActivity()).own['']!.event;
      final wire = await a.prepareCoupleRetry(
        transport,
        cleared.id,
        incoming: false,
      );
      await b.acceptChatMessage(transport, wire!);
      expect((await b.loadCoupleActivity()).peerMoodNote, isEmpty);
    },
  );

  testWidgets('shows an icon for each status and returns the selected note', (
    tester,
  ) async {
    EmotionalChoice? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () async {
                saved = await showModalBottomSheet<EmotionalChoice>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => const EmotionalConnectionSheet(
                    mood: CoupleMood.none,
                    note: '',
                  ),
                );
              },
              child: const Text('Abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    final selected = find.widgetWithText(ChoiceChip, 'Con calma');
    expect(tester.widget<ChoiceChip>(selected).avatar, isA<Icon>());
    await tester.tap(selected);
    await tester.pumpAndSettle();
    final note = find.widgetWithText(
      TextFormField,
      'Nota del estado (opcional)',
    );
    await tester.ensureVisible(note);
    await tester.enterText(note, 'Hoy quiero descansar');
    await tester.pumpAndSettle();
    final save = find.text('Guardar estado');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(saved, (
      mood: CoupleMood.calm,
      note: 'Hoy quiero descansar',
      gesture: null,
    ));
  });
}
