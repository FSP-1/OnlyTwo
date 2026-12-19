import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onlytwo/features/chat/chat_message.dart';
import 'package:onlytwo/features/chat/private_chat_controller.dart';

import 'private_chat_test.dart' show pair, peer;
import 'support/sync_scenario.dart';

const _warmups = 2;
const _repetitions = 20;
const _seedA = 39;
const _seedB = 40;

Future<({int elapsedUs, int frames, int bytes, int rssBytes})> _round(
  int total,
) async {
  FlutterSecureStorage.setMockInitialValues({});
  final a = peer('a');
  final b = peer('b');
  await pair(a, b);

  final messagesA = syntheticMessages(
    seed: _seedA,
    count: (total + 1) ~/ 2,
    author: 'A',
  );
  final messagesB = syntheticMessages(
    seed: _seedB,
    count: total ~/ 2,
    author: 'B',
  );
  for (final message in messagesA) {
    await a.enqueueChatMessage(message);
  }
  for (final message in messagesB) {
    await b.enqueueChatMessage(message);
  }

  const transport = ChatTransport.wifiDirect;
  final chatA = PrivateChatController(a, transport);
  final chatB = PrivateChatController(b, transport);
  try {
    final link = SimulatedNearbyLink(chatA, chatB);
    var bytes = 0;
    final timer = Stopwatch()..start();
    await Future.wait([
      chatA.synchronizeNearby(link.fromA),
      chatB.synchronizeNearby(link.fromB),
    ]);
    await link.drain(
      frameLimit: total * 3 + 20,
      onFrame: (frame) => bytes += utf8.encode(frame).length,
    );
    timer.stop();
    final rss = ProcessInfo.currentRss;

    final historyA = await peer('a').loadChat();
    final historyB = await peer('b').loadChat();
    expect(
      historyA.map((message) => message.id),
      unorderedEquals(historyB.map((message) => message.id)),
    );
    for (final history in [historyA, historyB]) {
      expect(
        history.map((message) => message.text),
        unorderedEquals([...messagesA, ...messagesB]),
      );
      for (final message in history) {
        expect(
          message.state,
          message.incoming
              ? ChatMessageState.received
              : ChatMessageState.delivered,
        );
        expect(message.receiptPending, isFalse);
      }
    }

    return (
      elapsedUs: timer.elapsedMicroseconds,
      frames: link.framesDelivered,
      bytes: bytes,
      rssBytes: rss,
    );
  } finally {
    chatA.dispose();
    chatB.dispose();
  }
}

int _percentile(List<int> sorted, int percentile) =>
    sorted[(sorted.length * percentile / 100).ceil() - 1];

void main() {
  test(
    'measures confirmed bidirectional rounds on the simulated link',
    () async {
      const output = String.fromEnvironment('ONLYTWO_BENCH_OUTPUT');
      final environment = <String, Object>{
        'os': Platform.operatingSystem,
        'os_version': Platform.operatingSystemVersion,
        'logical_cpus': Platform.numberOfProcessors,
        'cpu': const String.fromEnvironment('ONLYTWO_BENCH_CPU'),
        'dart': Platform.version,
        'flutter': const String.fromEnvironment('ONLYTWO_BENCH_FLUTTER'),
        'revision': const String.fromEnvironment('ONLYTWO_BENCH_REVISION'),
        'environment': 'flutter test / simulated Wi-Fi Direct / mock storage',
      };
      final summaries = <Map<String, Object>>[];
      final samples = <Map<String, Object>>[];
      for (final size in [13, 100]) {
        for (var index = 0; index < _warmups; index++) {
          await _round(size);
        }
        final rounds = [
          for (var index = 0; index < _repetitions; index++) await _round(size),
        ];
        final times = rounds.map((round) => round.elapsedUs).toList()..sort();
        final totalUs = times.reduce((a, b) => a + b);
        final totalBytes = rounds.fold(0, (sum, round) => sum + round.bytes);
        for (final (index, round) in rounds.indexed) {
          samples.add({
            'messages': size,
            'sample': index + 1,
            'elapsed_us': round.elapsedUs,
            'frames': round.frames,
            'frame_bytes': round.bytes,
            'process_rss_bytes': round.rssBytes,
          });
        }
        final summary = {
          'messages': size,
          'p50_us': _percentile(times, 50),
          'p95_us': _percentile(times, 95),
          'p99_us': _percentile(times, 99),
          'messages_per_second': (size * _repetitions * 1e6 / totalUs).round(),
          'frame_bytes_per_second': (totalBytes * 1e6 / totalUs).round(),
        };
        summaries.add(summary);
      }

      expect(samples, hasLength(_repetitions * 2));
      expect(
        samples.every((sample) => (sample['elapsed_us'] as int) > 0),
        isTrue,
      );
      if (output.isNotEmpty) {
        final directory = Directory(output)..createSync(recursive: true);
        final json = const JsonEncoder.withIndent('  ').convert({
          'environment': environment,
          'seed_a': _seedA,
          'seed_b': _seedB,
          'warmups_per_scenario': _warmups,
          'samples_per_scenario': _repetitions,
          'summaries': summaries,
          'samples': samples,
        });
        final fields = summaries.first.keys;
        final csv = [
          fields.join(','),
          for (final summary in summaries)
            fields.map((field) => summary[field]).join(','),
        ].join('\n');
        File('${directory.path}/baseline.json').writeAsStringSync('$json\n');
        File('${directory.path}/baseline.csv').writeAsStringSync('$csv\n');
      }
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );
}
