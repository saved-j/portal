import 'package:fl_clash/core/auto_ping_period.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/providers/config.dart';
import 'package:fl_clash/providers/state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riverpod/riverpod.dart';

/// The period a phone lifts on sight is written back in the next microtask, so a restart cannot
/// bring the below-floor number back. That microtask must carry the mode it was built for and the
/// number it read: if the mode switches before it runs, the write would otherwise land in the
/// other mode's slot; if a newer write lands first, the migration must not overwrite it.
void main() {
  ProviderContainer make({required bool mobile, required Mode mode}) {
    final container = ProviderContainer(
      overrides: [autoPingMobileProvider.overrideWithValue(mobile)],
    );
    container
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: mode));
    return container;
  }

  /// The settings are an auto-disposed provider: without a listener the value written by one
  /// `read` is gone by the next, and the test would be reading defaults.
  ProviderContainer live({required bool mobile, required Mode mode}) {
    final container = make(mobile: mobile, mode: mode);
    container.listen(appSettingProvider, (_, _) {});
    return container;
  }

  test(
    'a mode switch before the migration runs does not move the engine number into the child slot',
    () async {
      final container = live(mobile: true, mode: Mode.rule);
      addTearDown(container.dispose);
      container.read(appSettingProvider.notifier).update(
            (s) => s.copyWith(
              portalPingRulesEnabled: true,
              portalPingRulesInterval: 15,
              portalPingXrayEnabled: false,
              portalPingXrayInterval: 90,
            ),
          );
      // Build in the engine's mode: a phone lifts fifteen to the floor, a migration is queued.
      expect(container.read(autoPingProvider).interval, autoPingMobileFloor);
      // Switch to the child's mode before the queued migration runs.
      container
          .read(patchClashConfigProvider.notifier)
          .update((state) => state.copyWith(mode: Mode.global));
      await Future<void>.delayed(Duration.zero);
      // The child's number and switch are untouched.
      expect(container.read(appSettingProvider).portalPingXrayInterval, 90);
      expect(container.read(appSettingProvider).portalPingXrayEnabled, isFalse);
    },
  );

  test(
    'the child number does not follow a switch back into the engine slot',
    () async {
      final container = live(mobile: true, mode: Mode.global);
      addTearDown(container.dispose);
      container.read(appSettingProvider.notifier).update(
            (s) => s.copyWith(
              portalPingXrayEnabled: true,
              portalPingXrayInterval: 15,
              portalPingRulesEnabled: false,
              portalPingRulesInterval: 90,
              portalPingRulesAsInSubscription: true,
            ),
          );
      // Build in the child's mode: a phone lifts fifteen to the floor, a migration is queued.
      expect(container.read(autoPingProvider).interval, autoPingMobileFloor);
      // Switch back to the engine's mode before the queued migration runs.
      container
          .read(patchClashConfigProvider.notifier)
          .update((state) => state.copyWith(mode: Mode.rule));
      await Future<void>.delayed(Duration.zero);
      expect(container.read(appSettingProvider).portalPingRulesInterval, 90);
      expect(container.read(appSettingProvider).portalPingRulesEnabled, isFalse);
      expect(
        container.read(appSettingProvider).portalPingRulesAsInSubscription,
        isTrue,
      );
    },
  );

  test(
    'a switch onto an equal number does not flip the other mode switch',
    () async {
      final container = live(mobile: true, mode: Mode.rule);
      addTearDown(container.dispose);
      container.read(appSettingProvider.notifier).update(
            (s) => s.copyWith(
              portalPingRulesEnabled: true,
              portalPingRulesInterval: 15,
              portalPingXrayEnabled: false,
              portalPingXrayInterval: 60,
            ),
          );
      expect(container.read(autoPingProvider).interval, autoPingMobileFloor);
      container
          .read(patchClashConfigProvider.notifier)
          .update((state) => state.copyWith(mode: Mode.global));
      // Rebuild in the child's mode: sixty is a stop the phone offers, nothing migrates.
      expect(
        container.read(autoPingProvider).interval,
        const Duration(seconds: 60),
      );
      await Future<void>.delayed(Duration.zero);
      // The child's switch is untouched even though its number equals the migrated one.
      expect(container.read(appSettingProvider).portalPingXrayInterval, 60);
      expect(container.read(appSettingProvider).portalPingXrayEnabled, isFalse);
    },
  );

  test('a newer write between the build and the migration wins', () async {
    final container = live(mobile: true, mode: Mode.rule);
    addTearDown(container.dispose);
    container
        .read(appSettingProvider.notifier)
        .update((s) => s.copyWith(portalPingRulesInterval: 15));
    // Build queues a migration from fifteen to the phone's floor.
    expect(container.read(autoPingProvider).interval, autoPingMobileFloor);
    // The owner picks ninety before the migration runs.
    container
        .read(autoPingProvider.notifier)
        .setInterval(const Duration(seconds: 90));
    expect(container.read(appSettingProvider).portalPingRulesInterval, 90);
    await Future<void>.delayed(Duration.zero);
    // The owner's ninety stands; the stale migration does not bring sixty back.
    expect(container.read(appSettingProvider).portalPingRulesInterval, 90);
  });
}
