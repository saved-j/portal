import 'package:fl_clash/core/auto_ping_period.dart';
import 'package:flutter_test/flutter_test.dart';

/// The stops are a platform's answer, not one list for every screen: a desk can afford a
/// fifteen-second sweep, a phone pays for every stop with its battery, and the number that
/// arrives from the other platform must not slip through. A phone now offers thirty seconds,
/// but picking it is a question the owner has to answer first.
void main() {
  test('the desk offers the short stops, in order', () {
    expect(autoPingStopsFor(mobile: false), const <Duration>[
      Duration(seconds: 15),
      Duration(seconds: 30),
      Duration(seconds: 45),
      Duration(seconds: 60),
      Duration(seconds: 90),
      Duration(minutes: 2),
      Duration(minutes: 3),
      Duration(minutes: 5),
    ]);
  });

  test('the phone offers nothing below thirty seconds', () {
    final stops = autoPingStopsFor(mobile: true);
    expect(stops, const <Duration>[
      Duration(seconds: 30),
      Duration(seconds: 60),
      Duration(seconds: 90),
      Duration(minutes: 2),
      Duration(minutes: 3),
      Duration(minutes: 4),
      Duration(minutes: 5),
    ]);
    for (final stop in stops) {
      expect(
        stop >= autoPingMobileFloor,
        isTrue,
        reason: '$stop is below the floor',
      );
    }
  });

  test('a stop common to both platforms resolves to itself', () {
    for (final mobile in [true, false]) {
      for (final stop in const <Duration>[
        Duration(seconds: 30),
        Duration(seconds: 60),
        Duration(seconds: 90),
        Duration(minutes: 2),
        Duration(minutes: 3),
        Duration(minutes: 5),
      ]) {
        expect(resolveAutoPingPeriod(stop, mobile: mobile), stop);
      }
    }
  });

  test('the desk keeps its short numbers', () {
    expect(
      resolveAutoPingPeriod(const Duration(seconds: 15), mobile: false),
      const Duration(seconds: 15),
    );
    expect(
      resolveAutoPingPeriod(const Duration(seconds: 30), mobile: false),
      const Duration(seconds: 30),
    );
    expect(
      resolveAutoPingPeriod(const Duration(seconds: 45), mobile: false),
      const Duration(seconds: 45),
    );
  });

  test('the phone lifts a number at or below thirty to the floor', () {
    for (final stored in const <Duration>[
      Duration(seconds: 1),
      Duration(seconds: 15),
      Duration(seconds: 20),
      Duration(seconds: 30),
    ]) {
      expect(
        resolveAutoPingPeriod(stored, mobile: true),
        autoPingMobileFloor,
        reason: '$stored reached the phone',
      );
    }
  });

  test('a number between thirty and a minute takes the nearer stop', () {
    expect(
      resolveAutoPingPeriod(const Duration(seconds: 40), mobile: true),
      const Duration(seconds: 30),
    );
    expect(
      resolveAutoPingPeriod(const Duration(seconds: 45), mobile: true),
      const Duration(seconds: 60),
    );
  });

  test('a number between two stops takes the nearer one', () {
    expect(
      resolveAutoPingPeriod(const Duration(seconds: 20), mobile: false),
      const Duration(seconds: 15),
    );
    expect(
      resolveAutoPingPeriod(const Duration(seconds: 70), mobile: false),
      const Duration(seconds: 60),
    );
    expect(
      resolveAutoPingPeriod(const Duration(seconds: 100), mobile: false),
      const Duration(seconds: 90),
    );
  });

  test('a tie takes the longer period, the cheaper one', () {
    // 75 is as far from 60 as from 90; 240 is a stop an older build offered.
    expect(
      resolveAutoPingPeriod(const Duration(seconds: 75), mobile: false),
      const Duration(seconds: 90),
    );
    expect(
      resolveAutoPingPeriod(const Duration(seconds: 240), mobile: false),
      const Duration(minutes: 5),
    );
    expect(
      resolveAutoPingPeriod(const Duration(minutes: 4), mobile: true),
      const Duration(minutes: 4),
    );
  });

  test('nothing goes past the longest stop', () {
    expect(
      resolveAutoPingPeriod(const Duration(hours: 2), mobile: false),
      const Duration(minutes: 5),
    );
    expect(
      resolveAutoPingPeriod(const Duration(hours: 2), mobile: true),
      const Duration(minutes: 5),
    );
  });

  test('thirty seconds asks for the owner on a phone, and only there', () {
    expect(
      autoPingNeedsConfirmation(const Duration(seconds: 30), mobile: true),
      isTrue,
    );
    expect(
      autoPingNeedsConfirmation(const Duration(seconds: 30), mobile: false),
      isFalse,
    );
    expect(
      autoPingNeedsConfirmation(const Duration(seconds: 60), mobile: true),
      isFalse,
    );
    expect(
      autoPingNeedsConfirmation(const Duration(seconds: 15), mobile: true),
      isFalse,
    );
  });
}
