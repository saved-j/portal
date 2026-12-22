import 'dart:io';

import 'package:fl_clash/core/desktop/measure_process.dart';
import 'package:test/test.dart';

void main() {
  test('a delayed child returns its complete answer', () async {
    final result = await runMeasureProcess('/bin/sh', [
      '-c',
      'sleep 0.1; printf "{\\"rows\\":[]}"',
    ], deadline: const Duration(seconds: 2));
    expect(result.timedOut, isFalse);
    expect(result.exitCode, 0);
    expect(result.stdout, '{"rows":[]}');
  }, skip: Platform.isWindows);

  test('a nonresponsive child is reaped at its deadline', () async {
    final result = await runMeasureProcess('/bin/sh', [
      '-c',
      r'echo $$; exec sleep 10',
    ], deadline: const Duration(milliseconds: 150));
    expect(result.timedOut, isTrue);
    final childPid = int.parse(result.stdout.trim());
    expect(Process.killPid(childPid, ProcessSignal.sigkill), isFalse);
  }, skip: Platform.isWindows);
  test(
    'mode switch kills an in-flight measurement without its deadline',
    () async {
      final watch = Stopwatch()..start();
      final pending = runMeasureProcess('/bin/sh', [
        '-c',
        r'echo $$; exec sleep 10',
      ], deadline: const Duration(seconds: 20));
      await Future<void>.delayed(const Duration(milliseconds: 100));
      cancelMeasureProcesses();
      final result = await pending;
      expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
      expect(result.exitCode, isNot(0));
      expect(
        Process.killPid(int.parse(result.stdout.trim()), ProcessSignal.sigkill),
        isFalse,
      );
    },
    skip: Platform.isWindows,
  );
  test(
    'a cancellation during preparation prevents the old process starting',
    () async {
      final generation = measureProcessGeneration;
      cancelMeasureProcesses();
      final result = await runMeasureProcess(
        '/this/executable/must/not/start',
        [],
        deadline: const Duration(seconds: 1),
        generation: generation,
      );
      expect(result.exitCode, -1);
      expect(result.stdout, isEmpty);
    },
  );
}
