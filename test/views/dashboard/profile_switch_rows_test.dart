import 'package:fl_clash/core/subscription_health.dart';
import 'package:fl_clash/core/xray_subscription.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/dashboard/portal_controls.dart';
import 'package:fl_clash/views/profiles/subscription_lights.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/test_app.dart';
import '../../helpers/test_profiles.dart';

Profile _profile(int id) => Profile(
  id: id,
  type: ProfileType.url,
  url: 'https://example.invalid/subscription/$id',
  label: 'Subscription $id',
  autoUpdateDuration: Duration.zero,
);

void main() {
  testWidgets(
    'a different subscription never inherits the previous engine rows',
    (tester) async {
      final container = ProviderContainer(
        overrides: [
          profilesProvider.overrideWith(
            () => TestProfiles([_profile(1), _profile(2)]),
          ),
          engineFormatStatusProvider.overrideWith((ref) async {
            return ref.watch(currentProfileIdProvider) == 1
                ? (status: EngineFormatStatus.ok, reason: '')
                : (
                    status: EngineFormatStatus.empty,
                    reason: 'no engine document',
                  );
          }),
          xrayServersProvider.overrideWith((ref) async => const []),
          profilePortalRowsProvider.overrideWith((ref) async => const []),
          profilePortalGroupsProvider.overrideWith((ref) async => const []),
          portalNoteIndexProvider.overrideWith(
            (ref) async => const PortalNoteIndex.empty(),
          ),
          viewSizeProvider.overrideWithBuild((_, _) => const Size(450, 900)),
        ],
      );
      addTearDown(container.dispose);
      globalState.container = container;
      container.listen(currentProfileIdProvider, (_, _) {});
      container.read(currentProfileIdProvider.notifier).value = 1;
      container
          .read(patchClashConfigProvider.notifier)
          .update((state) => state.copyWith(mode: Mode.rule));
      container.listen(groupsProvider, (_, _) {});
      container.read(groupsProvider.notifier).value = [
        const Group(
          type: GroupType.Selector,
          name: 'PORTAL',
          all: [Proxy(name: 'Previous engine server', type: 'vless')],
        ),
      ];
      container.read(runTimeProvider.notifier).value = 1;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const TestApp(
            locale: Locale('en'),
            child: Scaffold(body: PortalServerList(showFilterStrip: false)),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Previous engine server'), findsOneWidget);

      container.read(runTimeProvider.notifier).value = null;
      container.read(groupsProvider.notifier).value = const [];
      container.read(currentProfileIdProvider.notifier).value = 2;
      await tester.pump();
      expect(
        find.text('Previous engine server'),
        findsNothing,
        reason:
            'The selected subscription has no Mihomo document or cached rows.',
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 350));
    },
  );

  testWidgets(
    'mode control drops its held group when the subscription changes',
    (tester) async {
      final container = ProviderContainer(
        overrides: [
          profilesProvider.overrideWith(
            () => TestProfiles([_profile(1), _profile(2)]),
          ),
          engineFormatStatusProvider.overrideWith((ref) async {
            return ref.watch(currentProfileIdProvider) == 1
                ? (status: EngineFormatStatus.ok, reason: '')
                : (
                    status: EngineFormatStatus.empty,
                    reason: 'no engine document',
                  );
          }),
          xrayServersProvider.overrideWith((ref) async => const []),
          profilePortalRowsProvider.overrideWith((ref) async => const []),
          profilePortalGroupsProvider.overrideWith((ref) async => const []),
          portalNoteIndexProvider.overrideWith(
            (ref) async => const PortalNoteIndex.empty(),
          ),
          viewSizeProvider.overrideWithBuild((_, _) => const Size(450, 900)),
        ],
      );
      addTearDown(container.dispose);
      globalState.container = container;
      container.listen(currentProfileIdProvider, (_, _) {});
      container.read(currentProfileIdProvider.notifier).value = 1;
      container
          .read(patchClashConfigProvider.notifier)
          .update((state) => state.copyWith(mode: Mode.rule));
      container.listen(groupsProvider, (_, _) {});
      container.read(groupsProvider.notifier).value = [
        const Group(
          type: GroupType.Selector,
          name: 'PORTAL',
          all: [Proxy(name: 'Previous engine server', type: 'vless')],
        ),
      ];
      container.read(runTimeProvider.notifier).value = 1;
      container
          .read(appSettingProvider.notifier)
          .update((state) => state.copyWith(portalPingRulesEnabled: false));
      container.read(delayTestingGroupsProvider.notifier).start('PORTAL');
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const TestApp(
            locale: Locale('en'),
            child: Scaffold(body: PortalModeSwitch()),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      container.read(runTimeProvider.notifier).value = null;
      container.read(groupsProvider.notifier).value = const [];
      container.read(currentProfileIdProvider.notifier).value = 2;
      await tester.pump();
      expect(
        find.byType(CircularProgressIndicator),
        findsNothing,
        reason: 'The old profile group cannot keep the mode control testing.',
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 350));
    },
  );

  testWidgets(
    'selecting X-Ray from another subscription shows only its servers on mode entry',
    (tester) async {
      const chosenServer = XrayServerConfig(
        name: 'Chosen X-Ray server',
        protocol: 'vless',
        address: 'chosen.example.invalid',
        port: 443,
        config: <String, dynamic>{},
      );
      final container = ProviderContainer(
        overrides: [
          profilesProvider.overrideWith(
            () => TestProfiles([_profile(1), _profile(2)]),
          ),
          engineFormatStatusProvider.overrideWith(
            (ref) async => (
              status: ref.watch(currentProfileIdProvider) == 1
                  ? EngineFormatStatus.ok
                  : EngineFormatStatus.empty,
              reason: '',
            ),
          ),
          xrayServersProvider.overrideWith(
            (ref) async => ref.watch(currentProfileIdProvider) == 2
                ? const [chosenServer]
                : const <XrayServerConfig>[],
          ),
          profilePortalRowsProvider.overrideWith((ref) async => const []),
          profilePortalGroupsProvider.overrideWith((ref) async => const []),
          portalNoteIndexProvider.overrideWith(
            (ref) async => const PortalNoteIndex.empty(),
          ),
          viewSizeProvider.overrideWithBuild((_, _) => const Size(450, 900)),
        ],
      );
      addTearDown(container.dispose);
      globalState.container = container;
      container.listen(currentProfileIdProvider, (_, _) {});
      container.listen(groupsProvider, (_, _) {});
      container.read(currentProfileIdProvider.notifier).value = 1;
      container.read(portalProfileSlotsProvider.notifier).restore((
        networkProfileId: 1,
        simpleProfileId: 1,
        simpleProfileFormat: SimplePortalFormat.xray,
        simpleProfileVariantId: null,
      ));
      container
          .read(patchClashConfigProvider.notifier)
          .update((state) => state.copyWith(mode: Mode.rule));
      container.read(groupsProvider.notifier).value = [
        const Group(
          type: GroupType.Selector,
          name: 'PORTAL',
          all: [Proxy(name: 'Previous engine server', type: 'vless')],
        ),
      ];
      container.read(runTimeProvider.notifier).value = 1;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: TestApp(
            locale: const Locale('en'),
            child: Scaffold(
              body: Column(
                children: [
                  SubscriptionFormatsLights(
                    profile: _profile(2),
                    readHealth: (_) async => (
                      mihomo: const FormatHealth(0, FormatProblem.missing),
                      xray: const FormatHealth(1, null),
                      wireguard: const FormatHealth(0, FormatProblem.missing),
                      amnezia: false,
                    ),
                  ),
                  const Expanded(
                    child: PortalServerList(showFilterStrip: false),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Previous engine server'), findsOneWidget);
      await tester.tap(find.byKey(const Key('format-select-xray')));
      await tester.pump();
      expect(container.read(currentProfileIdProvider), 1);
      expect(find.text('Previous engine server'), findsOneWidget);

      container.read(runTimeProvider.notifier).value = null;
      container.read(groupsProvider.notifier).value = const [];
      container.read(setupActionProvider.notifier).changeMode(Mode.global);
      await tester.pump(const Duration(milliseconds: 350));
      expect(container.read(currentProfileIdProvider), 2);
      expect(find.text('Chosen X-Ray server'), findsOneWidget);
      expect(find.text('Previous engine server'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 350));
    },
  );
}
