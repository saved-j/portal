import 'package:fl_clash/core/auto_ping_period.dart';
import 'package:flutter_test/flutter_test.dart';

/// Mihomo keeps its platform-specific stops; Xray gets a wider range and always confirms 30s.
void main() {
  test('the desk offers the short stops through an hour, in order', () {
    expect(autoPingStopsFor(mobile: false), const <Duration>[
      Duration(seconds: 15),
      Duration(seconds: 30),
      Duration(seconds: 45),
      Duration(seconds: 60),
      Duration(seconds: 90),
      Duration(minutes: 2),
      Duration(minutes: 3),
      Duration(minutes: 5),
      Duration(minutes: 10),
      Duration(minutes: 15),
      Duration(minutes: 30),
      Duration(minutes: 60),
    ]);
  });

  test('the phone offers nothing below thirty seconds and reaches an hour', () {
    final stops = autoPingStopsFor(mobile: true);
    expect(stops, const <Duration>[
      Duration(seconds: 30),
      Duration(seconds: 60),
      Duration(seconds: 90),
      Duration(minutes: 2),
      Duration(minutes: 3),
      Duration(minutes: 4),
      Duration(minutes: 5),
      Duration(minutes: 10),
      Duration(minutes: 15),
      Duration(minutes: 30),
      Duration(minutes: 60),
    ]);
    for (final stop in stops) {
      expect(
        stop >= autoPingMobileFloor,
        isTrue,
        reason: '$stop is below the floor',
      );
    }
  });

  for (final mobile in [true, false]) {
    test('Xray offers 30s through 60m with mobile=$mobile', () {
      final stops = autoPingStopsFor(mobile: mobile, simple: true);
      expect(stops, const <Duration>[
        Duration(seconds: 30),
        Duration(minutes: 1),
        Duration(minutes: 2),
        Duration(minutes: 3),
        Duration(minutes: 5),
        Duration(minutes: 10),
        Duration(minutes: 15),
        Duration(minutes: 30),
        Duration(minutes: 60),
      ]);
      for (final stop in stops) {
        expect(resolveAutoPingPeriod(stop, mobile: mobile, simple: true), stop);
        // Where the battery warning applies (a phone or a laptop on battery),
        // Simple/Xray asks at thirty seconds and only at thirty seconds.
        expect(
          autoPingNeedsConfirmation(
            stop,
            mobile: mobile,
            simple: true,
            tv: false,
            hasBattery: true,
            onBattery: true,
          ),
          stop == const Duration(seconds: 30),
        );
      }
    });

    test('Xray resolves old and out-of-range periods with mobile=$mobile', () {
      for (final (seconds, expected) in [
        (0, 30),
        (15, 30),
        (40, 30),
        (45, 60),
        (90, 120),
        (240, 300),
        (450, 600),
        (7200, 3600),
      ]) {
        expect(
          resolveAutoPingPeriod(
            Duration(seconds: seconds),
            mobile: mobile,
            simple: true,
          ),
          Duration(seconds: expected),
          reason: 'stored $seconds seconds',
        );
      }
    });
  }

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
      const Duration(minutes: 60),
    );
    expect(
      resolveAutoPingPeriod(const Duration(hours: 2), mobile: true),
      const Duration(minutes: 60),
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
