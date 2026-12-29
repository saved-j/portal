import 'dart:ui' show Locale;

import 'package:fl_clash/common/system.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/views/dashboard/portal_controls.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riverpod/riverpod.dart';

import '../../helpers/test_profiles.dart';

/// The shade's latency line is the owner's one truth for a measured row: it must read the
/// same newest-first trail the working dashboard and the proxy cards read, never the
/// value-deduped scalar delay map. The scalar can hold a stale number (467) while the trail
/// has already moved on (828), or fold two equal-but-distinct records into one — so the two
/// surfaces would show different numbers for the same physical row.
void main() {
  const testUrl = 'https://www.gstatic.com/generate_204';

  late ProviderContainer container;

  setUp(() async {
    await AppLocalizations.load(const Locale('en'));
    container = ProviderContainer(
      overrides: [profilesProvider.overrideWith(TestProfiles.new)],
    );
    addTearDown(container.dispose);

    final profile = Profile.normal().copyWith(
      selectedMap: const {'Filter': 'Leaf'},
    );
    (container.read(profilesProvider.notifier) as TestProfiles).replace([
      profile,
    ]);
    container.read(currentProfileIdProvider.notifier).update((_) => profile.id);
    container
        .read(groupsProvider.notifier)
        .update(
          (_) => const [
            Group(
              name: 'Filter',
              type: GroupType.Selector,
              hidden: false,
              now: 'Leaf',
              all: [Proxy(name: 'Leaf', type: 'ss')],
            ),
          ],
        );
    container
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.rule));
    container
        .read(appSettingProvider.notifier)
        .update((state) => state.copyWith(testUrl: testUrl));
    container.listen(sharedStateProvider, (_, _) {});
  });

  String latency() => container.read(sharedStateProvider).latency;

  test('Android Xray traffic ticks do not resync the whole shade state', () {
    system.setAndroidForTesting(true);
    addTearDown(() => system.setAndroidForTesting(null));
    final mode = container.read(patchClashConfigProvider.notifier);
    mode.update((state) => state.copyWith(mode: Mode.global));
    final initial = container.read(sharedStateProvider);
    final traffic = container.read(totalTrafficProvider.notifier);
    for (var i = 1; i <= 6; i++) {
      traffic.value = Traffic(down: 1024 * i, up: 0);
      expect(container.read(sharedStateProvider), same(initial));
    }
    container
        .read(appSettingProvider.notifier)
        .update((state) => state.copyWith(showNotificationStopAction: false));
    expect(container.read(sharedStateProvider).showStopAction, isFalse);
    mode.update((state) => state.copyWith(mode: Mode.rule));
    final network = container.read(sharedStateProvider);
    traffic.value = const Traffic(down: 8192, up: 0);
    expect(container.read(sharedStateProvider).stats, isNot(network.stats));
  });

  test('Xray shows the lightning and Mihomo keeps its test label', () {
    final network = container.read(sharedStateProvider);
    expect(network.pingText, AppLocalizations.current.testShort);
    container
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.global));
    final simple = container.read(sharedStateProvider);
    expect(simple.pingText, '⚡');
    expect(simple.showPing, isTrue);
    expect(
      simple.nextAction,
      isTrue,
      reason: 'legacy wire bit still identifies Xray',
    );
  });

  test('the shade reads the newest trail record, not a stale scalar', () {
    // A stale scalar value the value-deduped map still holds...
    container
        .read(delayDataSourceProvider.notifier)
        .setDelay(const Delay(name: 'Leaf', url: testUrl, value: 467));
    // ...and a fresh native record the trail has already adopted.
    container.read(engineDelayProvider.notifier).record('Leaf', 828);

    expect(latency(), '⚡ 828 ms');
  });

  test('a fresh timeout in the trail never falls back to a stale scalar', () {
    container
        .read(delayDataSourceProvider.notifier)
        .setDelay(const Delay(name: 'Leaf', url: testUrl, value: 467));
    // The row timed out on its newest measurement; the older fast number must not rank it.
    container.read(engineDelayProvider.notifier).record('Leaf', null);

    expect(latency(), isEmpty);
  });

  test('with no measurement anywhere the shade shows no latency', () {
    expect(latency(), isEmpty);
  });

  test('two equal-but-distinct trail records still read the newest value', () {
    // Same numeric value, two physical records: the trail keeps both, newest first.
    container.read(engineDelayProvider.notifier).record('Leaf', 828);
    container.read(engineDelayProvider.notifier).record('Leaf', 828);

    expect(container.read(engineDelayProvider)['Leaf'], [828, 828]);
    expect(latency(), '⚡ 828 ms');
  });
}
