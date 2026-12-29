import 'dart:io';
import 'package:fl_clash/core/desktop/measure_process.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('private payload streams beyond pipe capacity and ends with EOF', () async {
    final payload = 'test-данные' * 32768;
    final result = await runMeasureProcess('/bin/cat', [],
      deadline: const Duration(seconds: 10), input: payload);
    expect(result.exitCode, 0);
    expect(result.stdout, payload);
  }, skip: Platform.isWindows);

  test('desktop measurement never stages or trashes credentials', () {
    final source = File('lib/core/desktop/xray_child.dart').readAsStringSync();
    expect(source, contains("['measure', '-', url"));
    expect(source, contains('input: config'));
    expect(source, isNot(contains('withTemporaryMeasureConfig')));
  });
}
