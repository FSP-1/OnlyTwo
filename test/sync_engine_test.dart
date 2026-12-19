import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onlytwo/features/chat/chat_message.dart';
import 'package:onlytwo/features/chat/private_chat_controller.dart';
import 'package:onlytwo/features/chat/sync_checkpoint.dart';
import 'package:onlytwo/features/pairing/pairing_repository.dart';

import 'private_chat_test.dart' show pair, peer;
import 'support/sync_scenario.dart';

const _transport = ChatTransport.wifiDirect;

class _Round {
  _Round(PairingRepository a, PairingRepository b)
    : _a = PrivateChatController(a, _transport),
      _b = PrivateChatController(b, _transport) {
    link = SimulatedNearbyLink(_a, _b);
  }

  final PrivateChatController _a;
  final PrivateChatController _b;
  late final SimulatedNearbyLink link;

  Future<void> start() => _a.synchronizeNearby(link.fromA);

  void close() {
    _a.dispose();
    _b.dispose();
  }
}

Future<int> _complete(PairingRepository a, PairingRepository b) async {
  final round = _Round(a, b);
  try {
    await round.start();
    await round.link.drain(frameLimit: 80);
    return round.link.framesDelivered;
  } finally {
    round.close();
  }
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test(
    'initial load persists a checkpoint and later rounds send only changes',
    () async {
      final a = peer('a');
      final b = peer('b');
      await pair(a, b);
      final messages = syntheticMessages(seed: 42, count: 8, author: 'A');
      for (final text in messages) {
        await a.enqueueChatMessage(text);
      }
      await b.saveGoal('Meta inicial');
      await a.savePrivateJournalEntry('Solo local');
      expect(
        (await a.loadNearbySync())!.checkpoint.mode,
        NearbySyncMode.initial,
      );

      final initialFrames = await _complete(a, b);
      expect(
        (await b.loadChat()).map((message) => message.text),
        unorderedEquals(messages),
      );
      expect((await a.loadGoals()).goals.single.details.title, 'Meta inicial');
      expect((await b.loadJournal()).entries, isEmpty);

      final reopenedA = peer('a');
      final reopenedB = peer('b');
      final initialA = (await reopenedA.loadNearbySync())!.checkpoint;
      final initialB = (await reopenedB.loadNearbySync())!.checkpoint;
      expect(initialA.mode, NearbySyncMode.incremental);
      expect(initialB.lastCompletedRound, initialA.lastCompletedRound);

      final emptyFrames = await _complete(reopenedA, reopenedB);
      await reopenedA.enqueueChatMessage('Solo el cambio');
      final incrementalFrames = await _complete(reopenedA, reopenedB);
      expect(incrementalFrames, emptyFrames + 2);
      expect(initialFrames, greaterThan(incrementalFrames));
      expect(
        (await reopenedB.loadChat()).map((message) => message.text),
        unorderedEquals([...messages, 'Solo el cambio']),
      );
      expect(
        (await reopenedA.loadNearbySync())!.checkpoint.lastCompletedRound,
        isNot(initialA.lastCompletedRound),
      );

      await reopenedA.unlink();
      expect(await reopenedA.loadNearbySync(), isNull);
      await pair(reopenedA, peer('c'));
      expect(
        (await reopenedA.loadNearbySync())!.checkpoint.mode,
        NearbySyncMode.initial,
      );
    },
  );

  test(
    'keeps new chat and shared edits queued while sending an initial turn',
    () async {
      final a = peer('a');
      final b = peer('b');
      await pair(a, b);
      await a.enqueueChatMessage('Primera carga');
      final round = _Round(a, b);
      addTearDown(round.close);
      await round.start();
      await round.link.drain(
        frameLimit: 80,
        onFrame: (_) async {
          if (round.link.framesDelivered != 2) return;
          await a.enqueueChatMessage('Escrito durante la carga');
          await a.saveGoal('Meta durante la carga');
        },
      );
      expect((await b.loadChat()).single.text, 'Primera carga');
      expect((await b.loadGoals()).goals, isEmpty);
      expect((await a.loadGoals()).pending, 1);
      expect(
        (await a.loadChat()).where((message) => message.needsSync).single.text,
        'Escrito durante la carga',
      );

      await _complete(peer('a'), peer('b'));
      expect(
        (await b.loadChat()).map((message) => message.text),
        unorderedEquals(['Primera carga', 'Escrito durante la carga']),
      );
      expect(
        (await b.loadGoals()).goals.single.details.title,
        'Meta durante la carga',
      );
    },
  );

  test('an old completion cannot close a new persisted round', () async {
    final a = peer('a');
    final b = peer('b');
    await pair(a, b);
    final oldRound = _Round(a, b);
    String? delayedDone;
    try {
      await oldRound.start();
      await expectLater(
        oldRound.link.drain(
          frameLimit: 80,
          onFrame: (frame) {
            if (oldRound.link.framesDelivered != 3) return;
            delayedDone = frame;
            throw StateError('Done delayed');
          },
        ),
        throwsStateError,
      );
    } finally {
      oldRound.close();
    }

    final reopenedA = peer('a');
    final reopenedB = peer('b');
    final interrupted = (await reopenedA.loadNearbySync())!.checkpoint;
    final newRound = _Round(reopenedA, reopenedB);
    addTearDown(newRound.close);
    await newRound.start();
    final pending = (await reopenedA.loadNearbySync())!.checkpoint.pendingRound;
    expect(pending, isNot(interrupted.pendingRound));
    await newRound.link.fromB(delayedDone!);
    await newRound.link.drain(
      frameLimit: 80,
      onFrame: (_) async {
        if (newRound.link.framesDelivered != 2) return;
        final during = (await reopenedA.loadNearbySync())!.checkpoint;
        expect(during.pendingRound, pending);
        expect(during.lastCompletedRound, isNull);
      },
    );
    final completed = (await reopenedA.loadNearbySync())!.checkpoint;
    expect(completed.pendingRound, isNull);
    expect(completed.lastCompletedRound, pending);
  });

  for (final previouslyCompleted in [false, true]) {
    test(
      'recovers a lost receipt after reopening, previouslyCompleted=$previouslyCompleted',
      () async {
        final a = peer('a');
        final b = peer('b');
        await pair(a, b);
        if (previouslyCompleted) {
          await a.enqueueChatMessage('Confirmado');
          await _complete(a, b);
        }
        final previous =
            (await a.loadNearbySync())!.checkpoint.lastCompletedRound;
        await a.enqueueChatMessage('Entregado sin acuse');
        final interrupted = _Round(a, b);
        try {
          await interrupted.start();
          await expectLater(
            interrupted.link.drain(
              frameLimit: 80,
              onFrame: (_) {
                if (interrupted.link.framesDelivered == 4) {
                  throw StateError('Conexión interrumpida');
                }
              },
            ),
            throwsStateError,
          );
        } finally {
          interrupted.close();
        }

        final reopenedA = peer('a');
        final reopenedB = peer('b');
        final partial = (await reopenedA.loadNearbySync())!.checkpoint;
        expect(partial.mode, NearbySyncMode.recovery);
        expect(partial.lastCompletedRound, previous);
        final received = (await reopenedB.loadChat()).singleWhere(
          (message) => message.text == 'Entregado sin acuse',
        );
        expect(received.receiptPending, isFalse);
        final pending = (await reopenedA.loadChat()).singleWhere(
          (message) => message.needsSync,
        );
        expect(pending.id, received.id);

        await _complete(reopenedA, reopenedB);
        final after = (await reopenedA.loadNearbySync())!.checkpoint;
        expect(after.mode, NearbySyncMode.incremental);
        expect(after.lastCompletedRound, isNot(partial.pendingRound));
        expect(
          (await reopenedA.loadChat()).every((message) => !message.needsSync),
          isTrue,
        );
        final historyB = await reopenedB.loadChat();
        expect(
          historyB.map((message) => message.text),
          unorderedEquals([
            if (previouslyCompleted) 'Confirmado',
            'Entregado sin acuse',
          ]),
        );
        expect(
          historyB
              .singleWhere((message) => message.id == received.id)
              .localTime,
          received.localTime,
        );
      },
    );
  }
}
