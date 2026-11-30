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
}
