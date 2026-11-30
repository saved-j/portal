import 'package:fl_clash/core/delay_trail.dart';
import 'package:flutter_test/flutter_test.dart';

/// A row's trail has one order — newest first — and two writers: the app's own test and the
/// engine's URLTEST. The rules that keep those two from turning one measurement into two slots
/// live in plain functions so they can be pinned here instead of remembered.
void main() {
  group('a trail is newest first and keeps three slots', () {
    test('the first number is the only slot', () {
      expect(pushDelayReading(const [], 214), [214]);
    });

    test('a new number moves the older one left', () {
      expect(pushDelayReading(const [214], 198), [198, 214]);
      expect(pushDelayReading(const [198, 214], 180), [180, 198, 214]);
    });

    test('the fourth number drops the oldest, not the newest', () {
      expect(pushDelayReading(const [180, 198, 214], 170), [170, 180, 198]);
    });

    test('a dash is a measurement, but never a fast one', () {
      expect(pushDelayReading(const [214], null), [null, 214]);
      // mihomo's timeout and failure markers are "asked, no answer".
      expect(delayReading(-1), isNull);
      expect(delayReading(-2), isNull);
      expect(delayReading(0), isNull);
      expect(delayReading(214), 214);
    });

    test('a row with no trail has no number of its own', () {
      expect(newestDelay(null), isNull);
      expect(newestDelay(const []), isNull);
      expect(newestDelay(const [214, 198]), 214);
    });

    test('the latest slot ranks the row even when it is a timeout', () {
      // Sorting uses the latest result: a row whose newest measurement timed out is
      // "asked, no answer", never the older fast number it once had. Falling back to
      // 214 here would rank a dead node by a number it has already outgrown.
      expect(newestDelay(const [null, 214]), isNull);
      expect(newestDelay(const [214, null]), 214);
    });
  });

  group('one measurement is one slot, whichever report arrives first', () {
    late DelayEchoes echoes;

    setUp(() => echoes = DelayEchoes());

    test('the app writes first; the core repeats it', () {
      expect(echoes.appWrote('Эстония', 'record-1'), isFalse);
      expect(echoes.coreReported('Эстония', 'record-1'), isTrue);
    });

    test('the core reports first; the app writes the same number', () {
      expect(echoes.coreReported('Эстония', 'record-1'), isFalse);
      expect(echoes.appWrote('Эстония', 'record-1'), isTrue);
    });

    test('a different number is a new measurement in both directions', () {
      expect(echoes.coreReported('Эстония', 'record-1'), isFalse);
      expect(echoes.appWrote('Эстония', 'record-2'), isFalse);
      expect(echoes.coreReported('Эстония', 'record-3'), isFalse);
    });

    test('a timeout matches a timeout', () {
      expect(echoes.appWrote('Эстония', 'timeout-1'), isFalse);
      expect(echoes.coreReported('Эстония', 'timeout-1'), isTrue);
    });

    test('equal readings with different record ids are separate', () {
      expect(echoes.appWrote('node', 'record-1'), isFalse);
      expect(echoes.coreReported('node', 'record-1'), isTrue);
      expect(echoes.coreReported('node', 'record-2'), isFalse);
    });

    test('another profile keeps no memory of these numbers', () {
      expect(echoes.appWrote('Эстония', 'record-1'), isFalse);
      echoes.clear();
      expect(echoes.coreReported('Эстония', 'record-1'), isFalse);
    });
  });
}
