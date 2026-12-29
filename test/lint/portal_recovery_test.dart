import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('dashboard recovery has no destructive authority', () {
    final source = File('lib/views/dashboard/hero.dart').readAsStringSync();
    final block = source.split('void _recoverBrokenProfile()').last.split('void _onHeroScroll').first;
    expect(block, contains('markFailed(profile.id)'));
    expect(block, isNot(contains('deleteProfile(')));
    expect(block, isNot(contains('clearEffect(')));
  });
}
