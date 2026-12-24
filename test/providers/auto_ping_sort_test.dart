import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/views/dashboard/portal_controls.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riverpod/riverpod.dart';

void main() {
  late ProviderContainer container;

  setUp(() {
    container = ProviderContainer(
      overrides: [autoPingMobileProvider.overrideWithValue(true)],
    );
    addTearDown(container.dispose);
    container.listen(appSettingProvider, (_, _) {});
    container
        .read(patchClashConfigProvider.notifier)
        .update((s) => s.copyWith(mode: Mode.global));
    container
        .read(appSettingProvider.notifier)
        .update(
          (s) => s.copyWith(
            portalPingXrayEnabled: false,
            portalPingRulesEnabled: false,
            portalSortXray: PortalSort.alphabet.name,
            portalSortRules: PortalSort.subscription.name,
          ),
        );
  });

  for (final sort in ['', ...PortalSort.values.map((sort) => sort.name)]) {
    test('enabling Xray AUTO replaces "$sort" with persisted ping order', () {
      container
          .read(appSettingProvider.notifier)
          .update((s) => s.copyWith(portalSortXray: sort));
      container.read(autoPingProvider.notifier).setAutoSelectEnabled(true);

      final settings = container.read(appSettingProvider);
      expect(settings.portalPingXrayEnabled, isTrue);
      expect(settings.portalXrayAutoSelectEnabled, isTrue);
      expect(settings.portalSortXray, PortalSort.ping.name);
      expect(settings.portalSortRules, PortalSort.subscription.name);
      expect(container.read(portalSortProvider), PortalSort.ping);
      container.invalidate(portalSortProvider);
      expect(container.read(portalSortProvider), PortalSort.ping);
    });
  }

  test(
    'a manual sort survives period changes and AUTO off until enabled again',
    () {
      final auto = container.read(autoPingProvider.notifier);
      auto.setAutoSelectEnabled(true);
      container.read(portalSortProvider.notifier).cycle();
      expect(container.read(portalSortProvider), PortalSort.alphabet);

      auto.setAutoSelectEnabled(true);
      auto.apply(enabled: true, interval: const Duration(seconds: 90));
      expect(container.read(portalSortProvider), PortalSort.alphabet);
      auto.setAutoSelectEnabled(false);
      expect(container.read(portalSortProvider), PortalSort.alphabet);
      expect(
        container.read(appSettingProvider).portalSortXray,
        PortalSort.alphabet.name,
      );

      auto.setAutoSelectEnabled(true);
      expect(container.read(portalSortProvider), PortalSort.ping);
      expect(
        container.read(appSettingProvider).portalSortRules,
        PortalSort.subscription.name,
      );
    },
  );

  test('enabling network auto-ping preserves both sort choices', () {
    container
        .read(patchClashConfigProvider.notifier)
        .update((s) => s.copyWith(mode: Mode.rule));
    container.read(autoPingProvider.notifier).setEnabled(true);

    final settings = container.read(appSettingProvider);
    expect(settings.portalPingRulesEnabled, isTrue);
    expect(settings.portalPingXrayEnabled, isFalse);
    expect(settings.portalSortRules, PortalSort.subscription.name);
    expect(settings.portalSortXray, PortalSort.alphabet.name);
    expect(container.read(portalSortProvider), PortalSort.subscription);
  });

  test(
    'restoring enabled AUTO and migrating its period preserve the sort',
    () async {
      // Restore persisted settings without another user request to enable AUTO.
      container
          .read(appSettingProvider.notifier)
          .update(
            (s) => s.copyWith(
              portalPingXrayEnabled: true,
              portalPingXrayInterval: 15,
            ),
          );
      expect(container.read(autoPingProvider).enabled, isTrue);
      expect(container.read(autoPingProvider).interval.inSeconds, 30);
      await Future<void>.delayed(Duration.zero);

      expect(container.read(appSettingProvider).portalPingXrayInterval, 30);
      expect(container.read(portalSortProvider), PortalSort.alphabet);
    },
  );

  test('periodic ping stays on while automatic selection is off', () {
    container
        .read(appSettingProvider.notifier)
        .update(
          (s) => s.copyWith(
            portalPingXrayEnabled: true,
            portalXrayAutoSelectEnabled: false,
          ),
        );
    final auto = container.read(autoPingProvider);
    expect(auto.enabled, isTrue);
    expect(container.read(appSettingProvider).portalXrayAutoSelectEnabled, isFalse);
    expect(container.read(portalSortProvider), PortalSort.alphabet);
  });

  test('enabling AUTO preserves periodic ping and selects ping sort', () {
    container.read(autoPingProvider.notifier).setAutoSelectEnabled(true);
    final settings = container.read(appSettingProvider);
    expect(settings.portalPingXrayEnabled, isTrue);
    expect(settings.portalXrayAutoSelectEnabled, isTrue);
    expect(settings.portalSortXray, PortalSort.ping.name);
    container.read(autoPingProvider.notifier).setAutoSelectEnabled(false);
    expect(container.read(appSettingProvider).portalPingXrayEnabled, isTrue);
    expect(container.read(appSettingProvider).portalXrayAutoSelectEnabled, isFalse);
  });

  test('turning off ping disables automatic selection but keeps the sort', () {
    container.read(autoPingProvider.notifier).setAutoSelectEnabled(true);
    container.read(autoPingProvider.notifier).setEnabled(false);
    final settings = container.read(appSettingProvider);
    expect(settings.portalPingXrayEnabled, isFalse);
    expect(settings.portalXrayAutoSelectEnabled, isFalse);
    expect(settings.portalSortXray, PortalSort.ping.name);
  });
}
