import 'package:fl_clash/core/portal_feed.dart' show FeedStrikes;
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/dashboard/portal_controls.dart';
import 'package:fl_clash/views/proxies/card.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_app.dart';
import '../../helpers/test_profiles.dart';

/// A Selector filter whose only url-test member is [auto] and whose real
/// servers are [Server A, DIRECT]. `now` decides whether it starts on a
/// server or on DIRECT.
Group _group({required String now, String auto = 'Auto 1'}) => Group(
  name: 'Auto',
  type: GroupType.Selector,
  hidden: false,
  now: now,
  all: [
    Proxy(name: auto, type: GroupType.URLTest.value),
    const Proxy(name: 'Server A', type: 'ss'),
    const Proxy(name: 'DIRECT', type: 'Direct'),
  ],
);

/// A tiny harness that exposes the three public actions the micro-patch owns,
/// so each test drives the exact entry point rather than reaching into state.
class _Actions extends ConsumerWidget {
  const _Actions({required this.group, required this.proxyName});

  final Group group;
  final String proxyName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          TextButton(
            onPressed: () =>
                ref.read(portalBypassProvider.notifier).activate(ref, group),
            child: const Text('activate'),
          ),
          TextButton(
            onPressed: () =>
                ref.read(portalBypassProvider.notifier).deactivate(ref, group),
            child: const Text('deactivate'),
          ),
          TextButton(
            onPressed: () => selectGroupProxy(
              ref,
              groupName: group.name,
              groupType: group.type,
              proxyName: proxyName,
            ),
            child: const Text('pick'),
          ),
        ],
      ),
    );
  }
}

Future<ProviderContainer> _pumpActions(
  WidgetTester tester, {
  required Profile profile,
  required List<Group> groups,
  AppSettingProps settings = const AppSettingProps(),
}) async {
  final container = ProviderContainer(
    overrides: [
      profilesProvider.overrideWith(() => TestProfiles([profile])),
      currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
      appSettingProvider.overrideWithBuild((_, _) => settings),
      currentGroupsStateProvider.overrideWithValue(
        GroupsState(value: groups),
      ),
      groupsProvider.overrideWithValue(groups),
    ],
  );
  addTearDown(container.dispose);
  globalState.container = container;
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: TestApp(
        child: _Actions(group: groups.first, proxyName: 'Server A'),
      ),
    ),
  );
  return container;
}

void main() {
  testWidgets('a server picked from the Portals card clears a DIRECT bypass', (
    tester,
  ) async {
    final profile = Profile.normal(url: 'https://example.invalid/direct');
    final group = _group(now: 'Server A');
    final container = await _pumpActions(
      tester,
      profile: profile,
      groups: [group],
    );

    // Hold the tile: the filter goes DIRECT and remembers its server.
    await tester.tap(find.text('deactivate'));
    await tester.pump();
    expect(container.read(portalBypassProvider)['Auto'], 'Server A');
    expect(container.read(currentProfileProvider)?.selectedMap['Auto'], 'DIRECT');

    // Picking a server on the Portals card is the way out of DIRECT: the bypass
    // clears and the route moves back onto a real server, so the power reads green.
    await tester.tap(find.text('pick'));
    await tester.pump();

    expect(container.read(portalBypassProvider).containsKey('Auto'), isFalse);
    expect(container.read(currentProfileProvider)?.selectedMap['Auto'], 'Server A');

    // The pick's debounce is not the point under test; drop it so no timer
    // outlives the widget tree.
    debouncer.cancel((FunctionTag.changeProxy, profile.id, 'Auto'));
  });

  testWidgets('a default-DIRECT tile activates onto its first url-test on the '
      'first tap', (tester) async {
    tester.view.physicalSize = const Size(1200, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final profile = Profile.normal(url: 'https://example.invalid/direct-first');
    final container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(() => TestProfiles([profile])),
        currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
        groupsProvider.overrideWithValue([_group(now: 'DIRECT')]),
        portalAvailabilityProvider.overrideWith(
          (ref) => (
            engine: (
              available: true,
              strikes: const FeedStrikes(),
              reason: '',
            ),
            xray: (
              available: true,
              strikes: const FeedStrikes(),
              reason: '',
            ),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    container
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.rule));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(
          locale: Locale('en'),
          child: Scaffold(body: PortalFilterStrip()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // One tap is enough: the filter starts on DIRECT, has no remembered pick, and
    // must land on its first url-test member — not stay grey or need a second tap.
    await tester.tapAt(tester.getCenter(find.text('Auto')));
    await tester.pump(const Duration(milliseconds: 400));

    expect(container.read(portalBypassProvider).containsKey('Auto'), isFalse);
    expect(container.read(currentProfileProvider)?.selectedMap['Auto'], 'Auto 1');
  });

  testWidgets('a profile switch cannot carry a stale DIRECT bypass across the '
      'same group name', (tester) async {
    final first = Profile.normal(url: 'https://example.invalid/p1');
    final second = Profile.normal(url: 'https://example.invalid/p2');
    final container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(() => TestProfiles([first, second])),
        currentProfileIdProvider.overrideWithBuild((_, _) => first.id),
        currentGroupsStateProvider.overrideWithValue(
          GroupsState(value: [_group(now: 'Server A')]),
        ),
        groupsProvider.overrideWithValue([_group(now: 'Server A')]),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TestApp(
          child: _Actions(group: _group(now: 'Server A'), proxyName: 'Server A'),
        ),
      ),
    );

    await tester.tap(find.text('deactivate'));
    await tester.pump();
    expect(container.read(portalBypassProvider)['Auto'], 'Server A');

    // The next profile names a group 'Auto' too; the previous profile's bypass
    // must not light its tile up grey.
    container.read(currentProfileIdProvider.notifier).value = second.id;
    await tester.pump();

    expect(container.read(portalBypassProvider), isEmpty);
  });
}
