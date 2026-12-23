import 'package:fl_clash/common/system.dart' show system;
import 'package:fl_clash/core/auto_ping_period.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/providers/config.dart';
import 'package:fl_clash/providers/state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riverpod/riverpod.dart';

/// The period is the owner's, but the platform bounds it: what a phone reads back, what it
/// runs, and what it writes must never be a desk's fifteen seconds — and the two modes keep
/// their own numbers while that happens.
void main() {
  ProviderContainer make({required bool mobile, bool tv = false}) {
    system.setAndroidForTesting(mobile);
    system.setTVForTesting(tv);
    addTearDown(() {
      system.setAndroidForTesting(null);
      system.setTVForTesting(false);
    });
    final container = ProviderContainer(
      overrides: [
        autoPingMobileProvider.overrideWithValue(mobile),
        autoPingTvProvider.overrideWithValue(tv),
      ],
    );
    // A fresh container is in the simple portal; these tests are about the network mode's
    // switch unless they say otherwise.
    container
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.rule));
    return container;
  }

  /// The settings are an auto-disposed provider: without a listener the value written by one
  /// `read` is gone by the next, and the test would be reading defaults.
  ProviderContainer live({required bool mobile, bool tv = false}) {
    final container = make(mobile: mobile, tv: tv);
    container.listen(appSettingProvider, (_, _) {});
    return container;
  }

  void seed(ProviderContainer container, Duration interval) => container
      .read(appSettingProvider.notifier)
      .update((s) => s.copyWith(portalPingRulesInterval: interval.inSeconds));

  test(
    'a fresh engine period follows the platform: phone 600 s, TV/desktop 120 s',
    () {
      for (final (android, tv, seconds) in [
        (true, false, 600),
        (true, true, 120),
        (false, false, 120),
      ]) {
        final container = live(mobile: android, tv: tv);
        addTearDown(container.dispose);
        expect(container.read(autoPingProvider).enabled, isTrue);
        expect(container.read(autoPingProvider).asInSubscription, isFalse);
        expect(container.read(autoPingProvider).interval.inSeconds, seconds);
      }
    },
  );

  test(
    'Mihomo defaults to an explicit platform period, not subscription timing',
    () {
      for (final mobile in [true, false]) {
        final container = live(mobile: mobile);
        addTearDown(container.dispose);
        final expected = mobile ? 600 : 120;
        expect(container.read(autoPingProvider).enabled, isTrue);
        expect(container.read(autoPingProvider).asInSubscription, isFalse);
        expect(
          container.read(autoPingProvider).interval,
          Duration(seconds: expected),
        );
        expect(
          container.read(appSettingProvider).portalPingRulesInterval,
          expected,
        );
      }
    },
  );

  test(
    'explicit intervals the owner stored survive the platform default',
    () async {
      final container = live(mobile: true);
      addTearDown(container.dispose);
      seed(container, const Duration(seconds: 120));
      expect(
        container.read(autoPingProvider).interval,
        const Duration(seconds: 120),
      );
      await Future<void>.delayed(Duration.zero);
      expect(container.read(appSettingProvider).portalPingRulesInterval, 120);
    },
  );

  test(
    'a phone does not read back a fifteen-second period chosen on a desk',
    () async {
      final container = live(mobile: true);
      addTearDown(container.dispose);
      seed(container, const Duration(seconds: 15));
      expect(container.read(autoPingProvider).interval, autoPingMobileFloor);
      // The stored number follows the one in force, so a restart cannot bring fifteen back.
      await Future<void>.delayed(Duration.zero);
      expect(container.read(appSettingProvider).portalPingRulesInterval, 30);
    },
  );

  test('a desk keeps its fifteen-second period', () async {
    final container = live(mobile: false);
    addTearDown(container.dispose);
    seed(container, const Duration(seconds: 15));
    expect(
      container.read(autoPingProvider).interval,
      const Duration(seconds: 15),
    );
    await Future<void>.delayed(Duration.zero);
    expect(container.read(appSettingProvider).portalPingRulesInterval, 15);
  });

  test(
    'a stored stop this build no longer offers is moved onto one it does',
    () async {
      final container = live(mobile: false);
      addTearDown(container.dispose);
      seed(container, const Duration(minutes: 4));
      expect(
        container.read(autoPingProvider).interval,
        const Duration(minutes: 5),
      );
      await Future<void>.delayed(Duration.zero);
      expect(container.read(appSettingProvider).portalPingRulesInterval, 300);
    },
  );

  test('the floor applies to every write the switch makes on a phone', () {
    final container = live(mobile: true);
    addTearDown(container.dispose);
    final auto = container.read(autoPingProvider.notifier);
    auto.setInterval(const Duration(seconds: 15));
    expect(container.read(appSettingProvider).portalPingRulesInterval, 30);
    expect(container.read(autoPingProvider).interval, autoPingMobileFloor);
    auto.setEnabled(false);
    expect(container.read(appSettingProvider).portalPingRulesInterval, 30);
    expect(container.read(appSettingProvider).portalPingRulesEnabled, isFalse);
  });

  test('a phone accepts thirty seconds as a period of its own', () {
    final container = live(mobile: true);
    addTearDown(container.dispose);
    container
        .read(autoPingProvider.notifier)
        .setInterval(const Duration(seconds: 30));
    expect(
      container.read(autoPingProvider).interval,
      const Duration(seconds: 30),
    );
    expect(container.read(appSettingProvider).portalPingRulesInterval, 30);
  });

  test('the two modes keep their own numbers across the change', () {
    final container = live(mobile: false);
    addTearDown(container.dispose);
    container
        .read(autoPingProvider.notifier)
        .setInterval(const Duration(seconds: 15));
    expect(container.read(appSettingProvider).portalPingRulesInterval, 15);
    expect(container.read(appSettingProvider).portalPingXrayInterval, 120);

    container
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.global));
    expect(
      container.read(autoPingProvider).interval,
      const Duration(seconds: 120),
    );

    container
        .read(autoPingProvider.notifier)
        .setInterval(const Duration(minutes: 60));
    expect(container.read(appSettingProvider).portalPingXrayInterval, 3600);
    expect(container.read(appSettingProvider).portalPingRulesInterval, 15);

    container
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.rule));
    expect(container.read(autoPingProvider).interval.inSeconds, 15);
    container
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.global));
    expect(container.read(autoPingProvider).interval.inSeconds, 3600);
  });

  for (final mobile in [true, false]) {
    test(
      'Xray preserves its default and every stop with mobile=$mobile',
      () async {
        final container = live(mobile: mobile);
        addTearDown(container.dispose);
        container
            .read(patchClashConfigProvider.notifier)
            .update((state) => state.copyWith(mode: Mode.global));
        final defaultSeconds = mobile ? 600 : 120;
        expect(
          container.read(autoPingProvider).interval.inSeconds,
          defaultSeconds,
        );
        expect(container.read(autoPingProvider).enabled, isTrue);
        expect(container.read(autoPingProvider).asInSubscription, isFalse);

        for (final seconds in [30, 60, 120, 180, 300, 600, 900, 1800, 3600]) {
          container
              .read(autoPingProvider.notifier)
              .setInterval(Duration(seconds: seconds));
          expect(
            container.read(appSettingProvider).portalPingXrayInterval,
            seconds,
          );
          container.invalidate(autoPingProvider);
          expect(container.read(autoPingProvider).interval.inSeconds, seconds);
          await Future<void>.delayed(Duration.zero);
          expect(
            container.read(appSettingProvider).portalPingXrayInterval,
            seconds,
          );
          expect(
            container.read(appSettingProvider).portalPingRulesInterval,
            defaultSeconds,
          );
        }
      },
    );

    test('Xray migrates old stops with mobile=$mobile', () async {
      final container = live(mobile: mobile);
      addTearDown(container.dispose);
      final defaultSeconds = mobile ? 600 : 120;
      container
          .read(patchClashConfigProvider.notifier)
          .update((state) => state.copyWith(mode: Mode.global));
      for (final (stored, expected) in [
        (15, 30),
        (45, 60),
        (90, 120),
        (240, 300),
      ]) {
        container
            .read(appSettingProvider.notifier)
            .update((s) => s.copyWith(portalPingXrayInterval: stored));
        expect(container.read(autoPingProvider).interval.inSeconds, expected);
        await Future<void>.delayed(Duration.zero);
        expect(
          container.read(appSettingProvider).portalPingXrayInterval,
          expected,
        );
        expect(
          container.read(appSettingProvider).portalPingRulesInterval,
          defaultSeconds,
        );
      }
    });
  }

  test('"as in the subscription" leaves the number alone', () {
    final container = live(mobile: true);
    addTearDown(container.dispose);
    container.read(autoPingProvider.notifier).setAsInSubscription();
    final state = container.read(autoPingProvider);
    expect(state.asInSubscription, isTrue);
    expect(state.enabled, isTrue);
    // The provider's own interval is not ours to round: nothing is stored for it here, so the
    // default ten minutes stands.
    expect(state.interval, const Duration(seconds: 600));
    expect(
      container.read(appSettingProvider).portalPingRulesAsInSubscription,
      isTrue,
    );
  });
}
