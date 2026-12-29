import 'dart:convert';
import 'dart:io';

import 'package:fl_clash/core/desktop/measure_process.dart';
import 'package:fl_clash/core/desktop/xray_child.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/app_paths.dart';
import '../../helpers/scratch_temp.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory home;
  late File binary;

  Future<String> marker(String name) async {
    final file = File('${home.path}/$name');
    final watch = Stopwatch()..start();
    while (watch.elapsed < const Duration(seconds: 3)) {
      if (await file.exists()) {
        final value = (await file.readAsString()).trim();
        if (value.isNotEmpty) return value;
      }
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    fail('missing worker marker: $name');
  }

  Future<void> install(String body) async {
    await binary.writeAsString('#!/bin/sh\n$body');
    expect((await Process.run('chmod', ['+x', binary.path])).exitCode, 0);
  }

  Future<({bool ok, String message, String rows})> measure({
    Duration deadline = const Duration(seconds: 5),
    bool large = false,
  }) => DesktopXrayChild.measure(
    config: '{\n"private":"${'данные' * (large ? 32768 : 1)}"\n}',
    tags: const ['one'],
    url: 'http://127.0.0.1:1',
    timeoutMs: 456,
    processDeadline: deadline,
  );

  group('desktop measurement worker', () {
    setUp(() async {
      home = scratchTempDir('portal-worker-').absolute;
      await useAppPaths(home);
      binary = File('${home.path}/xray');
    });
    tearDown(() async {
      cancelMeasureProcesses();
      await trashDir(home);
    });

    test(
      'reuses a PID across batches; multiline config is stdin-only',
      () async {
        await install(r'''
[ "$*" = measure-serve ] || exit 2
echo portal-measure-v1
n=0
while IFS= read -r line; do
  case "$line" in
    *'данные'*'"tags":["one"]'*'"url":"http://127.0.0.1:1"'*'"timeoutMs":456'*) ;;
    *) exit 3 ;;
  esac
  n=$((n+1))
  printf '{"id":%s,"result":{"rows":[{"tag":"one","delay":%s}],"pid":%s}}\n' "$n" "$n" "$$"
done
''');
        final first = await measure(large: true);
        expect(first.ok, isTrue, reason: first.message);
        final second = await measure();
        expect(second.ok, isTrue, reason: second.message);
        expect(jsonDecode(first.rows)['pid'], jsonDecode(second.rows)['pid']);
        expect(jsonDecode(second.rows)['rows'].single['delay'], 2);
        expect(home.listSync().map((entry) => entry.path), [binary.path]);
      },
    );

    test(
      'unsupported binary is probed once and falls back via stdin',
      () async {
        await install(r'''
if [ "$1" = measure-serve ]; then
  echo unsupported >> attempts
  exit 2
fi
[ "$*" = 'measure - http://127.0.0.1:1 456 ["one"]' ] || exit 3
case "$(cat)" in
  *'данные'*) echo '{"rows":[{"tag":"one","delay":77}]}' ;;
  *) exit 4 ;;
esac
''');
        for (var i = 0; i < 2; i++) {
          final answer = await measure();
          expect(answer.ok, isTrue, reason: answer.message);
          expect(jsonDecode(answer.rows)['rows'].single['delay'], 77);
        }
        expect(await File('${home.path}/attempts').readAsLines(), [
          'unsupported',
        ]);
      },
    );

    test('wrong request id is never consumed as a measurement', () async {
      await install(r'''
if [ "$1" = measure-serve ]; then
  echo portal-measure-v1
  IFS= read -r line
  echo '{"id":99,"result":{"rows":[{"tag":"one","delay":1}]}}'
  IFS= read -r line
else
  cat >/dev/null
  echo '{"rows":[{"tag":"one","delay":42}]}'
fi
''');
      final answer = await measure();
      expect(answer.ok, isTrue);
      expect(jsonDecode(answer.rows)['rows'].single['delay'], 42);
    });

    for (final cancel in [false, true]) {
      test(
        'a stalled request is reaped without replay (cancel=$cancel)',
        () async {
          await install(r'''
if [ "$1" != measure-serve ]; then
  echo replay > fallback
  exit 2
fi
echo portal-measure-v1
IFS= read -r line
echo $$ > pid
exec sleep 20
''');
          final pending = measure(
            deadline: cancel
                ? const Duration(seconds: 10)
                : const Duration(seconds: 1),
          );
          final pid = int.parse(await marker('pid'));
          if (cancel) cancelMeasureProcesses();
          final result = await pending.timeout(const Duration(seconds: 2));
          expect(result.ok, isFalse);
          expect(
            result.message,
            cancel ? 'cancelled' : 'measure process timed out',
          );
          expect(File('${home.path}/fallback').existsSync(), isFalse);
          await Future<void>.delayed(const Duration(milliseconds: 100));
          expect(Process.killPid(pid, ProcessSignal.sigkill), isFalse);
        },
      );
    }

    test(
      'four simultaneous leases are bounded, then reused and closed by EOF',
      () async {
        await install(r'''
echo portal-measure-v1
n=0
while IFS= read -r line; do
  n=$((n+1))
  printf '{"id":%s,"result":{"rows":[],"pid":%s}}\n' "$n" "$$"
done
echo eof > "closed-$$"
''');
        Future<String?> lease() => tryMeasureWorker(
          binary,
          environment: const {},
          config: '{}',
          tags: const ['one'],
          url: 'http://127.0.0.1:1',
          timeoutMs: 456,
          generation: measureProcessGeneration,
          deadline: const Duration(seconds: 3),
          idleTimeout: const Duration(milliseconds: 300),
        );
        final first = List.generate(4, (_) => lease());
        expect(await lease(), isNull);
        final pids = (await Future.wait(
          first,
        )).map((r) => jsonDecode(r!)['pid']).toSet();
        expect(pids, hasLength(4));
        final again = await Future.wait(List.generate(4, (_) => lease()));
        expect(again.map((r) => jsonDecode(r!)['pid']).toSet(), pids);
        for (final pid in pids) {
          expect(await marker('closed-$pid'), 'eof');
        }
      },
    );

    test('cancel also interrupts a write larger than a blocked pipe', () async {
      await install(r'''
[ "$1" = measure-serve ] || exit 2
echo portal-measure-v1
# Read one byte and leave the large request stuck in the pipe.
dd bs=1 count=1 of=/dev/null 2>/dev/null
echo $$ > pid
exec sleep 20
''');
      final pending = measure(large: true);
      final pid = int.parse(await marker('pid'));
      cancelMeasureProcesses();
      final result = await pending.timeout(const Duration(seconds: 2));
      expect(result.ok, isFalse);
      expect(result.message, 'cancelled');
      expect(Process.killPid(pid, ProcessSignal.sigkill), isFalse);
    });
  }, skip: Platform.isWindows);

  final xray = Platform.environment['PORTAL_XRAY_BIN'];
  test(
    'real worker: repeated requests replace the outbound list',
    () async {
      addTearDown(cancelMeasureProcesses);
      final origin = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => origin.close(force: true));
      origin.listen((request) async {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        request.response.statusCode = HttpStatus.noContent;
        await request.response.close();
      });
      for (final tag in ['a', 'b']) {
        final raw = await tryMeasureWorker(
          File(xray!),
          environment: const {},
          config: '{"outbounds":[{"protocol":"freedom","tag":"$tag"}]}',
          tags: const ['a', 'b'],
          url: 'http://127.0.0.1:${origin.port}/',
          timeoutMs: 2000,
          generation: measureProcessGeneration,
          deadline: const Duration(seconds: 5),
        );
        expect(raw, isNotNull);
        final rows = jsonDecode(raw!)['rows'] as List;
        expect(rows.singleWhere((r) => r['tag'] == tag)['delay'], isPositive);
        expect(
          rows.singleWhere((r) => r['tag'] != tag)['error'],
          'unknown outbound tag',
        );
      }
    },
    skip: xray == null
        ? 'Set PORTAL_XRAY_BIN to a worker-enabled Xray.'
        : false,
  );
}
