import 'package:fl_clash/core/auto_ping_period.dart';
import 'package:flutter_test/flutter_test.dart';

/// Battery warning guard: an Android phone keeps its short-period warning,
/// Android TV and a stationary desktop have none, and a laptop warns only
/// while it is actually drawing from its battery — at thirty seconds too.
void main() {
  test('Android phone warns even when plugged in', () {
    expect(
      autoPingShowsBatteryWarning(
        mobile: true,
        tv: false,
        hasBattery: false,
        onBattery: false,
      ),
      isTrue,
    );
    expect(
      autoPingShowsBatteryWarning(
        mobile: true,
        tv: false,
        hasBattery: true,
        onBattery: false,
      ),
      isTrue,
    );
  });

  test('Android TV never warns', () {
    for (final onBattery in [true, false]) {
      expect(
        autoPingShowsBatteryWarning(
          mobile: true,
          tv: true,
          hasBattery: true,
          onBattery: onBattery,
        ),
        isFalse,
      );
    }
    expect(
      autoPingShowsBatteryWarning(
        mobile: true,
        tv: true,
        hasBattery: false,
        onBattery: false,
      ),
      isFalse,
    );
  });

  test('stationary desktop has no warning without a battery', () {
    expect(
      autoPingShowsBatteryWarning(
        mobile: false,
        tv: false,
        hasBattery: false,
        onBattery: false,
      ),
      isFalse,
    );
  });

  test('laptop warns on battery only, never on AC', () {
    expect(
      autoPingShowsBatteryWarning(
        mobile: false,
        tv: false,
        hasBattery: true,
        onBattery: true,
      ),
      isTrue,
    );
    expect(
      autoPingShowsBatteryWarning(
        mobile: false,
        tv: false,
        hasBattery: true,
        onBattery: false,
      ),
      isFalse,
    );
  });

  test('thirty seconds asks only where the battery warning applies', () {
    const thirty = Duration(seconds: 30);
    // Phone: asks in both cores.
    for (final simple in [true, false]) {
      expect(
        autoPingNeedsConfirmation(
          thirty,
          mobile: true,
          simple: simple,
          tv: false,
          hasBattery: false,
          onBattery: false,
        ),
        isTrue,
      );
      // TV: never.
      expect(
        autoPingNeedsConfirmation(
          thirty,
          mobile: true,
          simple: simple,
          tv: true,
          hasBattery: true,
          onBattery: true,
        ),
        isFalse,
      );
      // Stationary desktop: never.
      expect(
        autoPingNeedsConfirmation(
          thirty,
          mobile: false,
          simple: simple,
          tv: false,
          hasBattery: false,
          onBattery: false,
        ),
        isFalse,
      );
      // Laptop on battery: asks, including Simple/Xray.
      expect(
        autoPingNeedsConfirmation(
          thirty,
          mobile: false,
          simple: simple,
          tv: false,
          hasBattery: true,
          onBattery: true,
        ),
        isTrue,
      );
      // Laptop plugged in: never.
      expect(
        autoPingNeedsConfirmation(
          thirty,
          mobile: false,
          simple: simple,
          tv: false,
          hasBattery: true,
          onBattery: false,
        ),
        isFalse,
      );
    }
  });

  test('other periods never ask for confirmation', () {
    for (final seconds in [15, 45, 60, 120, 600, 3600]) {
      expect(
        autoPingNeedsConfirmation(
          Duration(seconds: seconds),
          mobile: true,
          simple: true,
          tv: false,
          hasBattery: true,
          onBattery: true,
        ),
        isFalse,
      );
    }
  });
}
