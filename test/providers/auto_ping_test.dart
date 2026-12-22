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
  ProviderContainer make({required bool mobile}) {
    final container = ProviderContainer(
      overrides: [autoPingMobileProvider.overrideWithValue(mobile)],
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
  ProviderContainer live({required bool mobile}) {
    final container = make(mobile: mobile);
    container.listen(appSettingProvider, (_, _) {});
    return container;
  }

  void seed(ProviderContainer container, Duration interval) => container
      .read(appSettingProvider.notifier)
      .update((s) => s.copyWith(portalPingRulesInterval: interval.inSeconds));

  test(
    'Mihomo defaults to subscription timing with a 120s override stored',
    () {
      for (final mobile in [true, false]) {
        final container = live(mobile: mobile);
        addTearDown(container.dispose);
        expect(container.read(autoPingProvider).enabled, isTrue);
        expect(container.read(autoPingProvider).asInSubscription, isTrue);
        expect(
          container.read(autoPingProvider).interval,
          const Duration(seconds: 120),
        );
        expect(container.read(appSettingProvider).portalPingRulesInterval, 120);
      }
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
        .setInterval(const Duration(seconds: 45));
    expect(container.read(appSettingProvider).portalPingXrayInterval, 45);
    expect(container.read(appSettingProvider).portalPingRulesInterval, 15);
  });

  test('"as in the subscription" leaves the number alone', () {
    final container = live(mobile: true);
    addTearDown(container.dispose);
    container.read(autoPingProvider.notifier).setAsInSubscription();
    final state = container.read(autoPingProvider);
    expect(state.asInSubscription, isTrue);
    expect(state.enabled, isTrue);
    // The provider's own interval is not ours to round: nothing is stored for it here, so the
    // default two minutes stands.
    expect(state.interval, const Duration(seconds: 120));
    expect(
      container.read(appSettingProvider).portalPingRulesAsInSubscription,
      isTrue,
    );
  });
}
