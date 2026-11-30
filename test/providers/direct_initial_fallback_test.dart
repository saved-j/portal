import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/controller.dart';
import 'package:fl_clash/core/interface.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/action.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/dashboard/portal_controls.dart';
import 'package:fl_clash/views/proxies/card.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/test_app.dart';
import '../helpers/test_profiles.dart';

class _MockCore extends Mock implements CoreHandlerInterface {}

class _AppliedSetupAction extends SetupAction {
  static var applied = true;
  static var pushCount = 0;

  @override
  Future<bool> inputsApplied() async => applied;

  @override
  int get pushes => pushCount;
}

/// One Selector filter whose url-test members and their order are given.
ProxiesData _data(List<String> autoMembers) => ProxiesData(
  all: const ['Auto'],
  proxies: Map<String, dynamic>.from({
    'Auto': Map<String, dynamic>.from({
      'name': 'Auto',
      'type': 'Selector',
      'now': 'DIRECT',
      'all': [...autoMembers, 'DIRECT'],
    }),
    'Auto 1': Map<String, dynamic>.from({
      'name': 'Auto 1',
      'type': 'URLTest',
      'all': ['Server A'],
    }),
    'Auto 2': Map<String, dynamic>.from({
      'name': 'Auto 2',
      'type': 'URLTest',
      'all': ['Server B'],
    }),
    'Server A': Map<String, dynamic>.from({'name': 'Server A', 'type': 'ss'}),
    'Server B': Map<String, dynamic>.from({'name': 'Server B', 'type': 'ss'}),
    'DIRECT': Map<String, dynamic>.from({'name': 'DIRECT', 'type': 'Direct'}),
  }),
);

/// Two Selector filters, each with its own url-test member.
ProxiesData _twoFilters() => ProxiesData(
  all: const ['Auto', 'Manual'],
  proxies: Map<String, dynamic>.from({
    'Auto': Map<String, dynamic>.from({
      'name': 'Auto',
      'type': 'Selector',
      'now': 'DIRECT',
      'all': ['Auto 1', 'Server A', 'DIRECT'],
    }),
    'Manual': Map<String, dynamic>.from({
      'name': 'Manual',
      'type': 'Selector',
      'now': 'DIRECT',
      'all': ['Auto 2', 'Server B', 'DIRECT'],
    }),
    'Auto 1': Map<String, dynamic>.from({
      'name': 'Auto 1',
      'type': 'URLTest',
      'all': ['Server A'],
    }),
    'Auto 2': Map<String, dynamic>.from({
      'name': 'Auto 2',
      'type': 'URLTest',
      'all': ['Server B'],
    }),
    'Server A': Map<String, dynamic>.from({'name': 'Server A', 'type': 'ss'}),
    'Server B': Map<String, dynamic>.from({'name': 'Server B', 'type': 'ss'}),
    'DIRECT': Map<String, dynamic>.from({'name': 'DIRECT', 'type': 'Direct'}),
  }),
);

/// One filter whose ORIGINAL member order is [Auto Z, Auto A]; a name sort would put
/// [Auto A] first, so this proves the fallback reads the original order, not the UI sort.
ProxiesData _originalOrderData() => ProxiesData(
  all: const ['Auto'],
  proxies: Map<String, dynamic>.from({
    'Auto': Map<String, dynamic>.from({
      'name': 'Auto',
      'type': 'Selector',
      'now': 'DIRECT',
      'all': ['Auto Z', 'Auto A', 'DIRECT'],
    }),
    'Auto Z': Map<String, dynamic>.from({
      'name': 'Auto Z',
      'type': 'URLTest',
      'all': ['Server A'],
    }),
    'Auto A': Map<String, dynamic>.from({
      'name': 'Auto A',
      'type': 'URLTest',
      'all': ['Server B'],
    }),
    'Server A': Map<String, dynamic>.from({'name': 'Server A', 'type': 'ss'}),
    'Server B': Map<String, dynamic>.from({'name': 'Server B', 'type': 'ss'}),
    'DIRECT': Map<String, dynamic>.from({'name': 'DIRECT', 'type': 'Direct'}),
  }),
);

Group _directGroup({required String firstUrlTest}) => Group(
  name: 'Auto',
  type: GroupType.Selector,
  hidden: false,
  now: 'DIRECT',
  all: [
    Proxy(name: firstUrlTest, type: 'URLTest'),
    const Proxy(name: 'Server A', type: 'ss'),
    const Proxy(name: 'DIRECT', type: 'Direct'),
  ],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _MockCore core;

  setUpAll(() {
    registerFallbackValue(
      const ChangeProxyParams(groupName: 'G', proxyName: 'P'),
    );
    registerFallbackValue(Duration.zero);
  });

  setUp(() {
    core = _MockCore();
    _AppliedSetupAction.applied = true;
    _AppliedSetupAction.pushCount = 0;
  });

  ProviderContainer buildContainer({
    Profile? profile,
    List<Profile> others = const [],
    AppSettingProps? settings,
  }) {
    final container = ProviderContainer(
      overrides: [
        coreHandlerProvider.overrideWithValue(CoreController.scoped(core)),
        profilesProvider.overrideWith(() => TestProfiles([?profile, ...others])),
        currentProfileIdProvider.overrideWithBuild((_, _) => profile?.id),
        setupActionProvider.overrideWith(_AppliedSetupAction.new),
        if (settings != null)
          appSettingProvider.overrideWithBuild((_, _) => settings),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  ProxiesAction actionOf(ProviderContainer c) =>
      c.read(proxiesActionProvider.notifier);

  test('fills a distinct fallback for every filter when the config loads', () async {
    when(() => core.getProxies()).thenAnswer((_) async => _twoFilters());
    final profile = Profile.normal(url: 'https://example.invalid/fallback');
    final container = buildContainer(profile: profile);

    await actionOf(container).updateGroups();

    final settings = container.read(appSettingProvider);
    expect(portalRuleFallbackFor(settings, profile.id, 'Auto'), 'Auto 1');
    expect(portalRuleFallbackFor(settings, profile.id, 'Manual'), 'Auto 2');
  });

  test('fills the fallback while the tunnel is not running, without routing or '
      'polluting the last pick', () async {
    when(() => core.getProxies()).thenAnswer((_) async => _twoFilters());
    final profile = Profile.normal(url: 'https://example.invalid/disconnected');
    final container = buildContainer(profile: profile);

    await actionOf(container).updateGroups();

    expect(container.read(runTimeProvider), isNull);
    final settings = container.read(appSettingProvider);
    expect(portalRuleFallbackFor(settings, profile.id, 'Auto'), 'Auto 1');
    // Filling the slot must not route, and must not write the last explicit pick.
    expect(container.read(currentProfileProvider)?.selectedMap, isEmpty);
    expect(portalRulePickFor(settings, profile.id, 'Auto'), '');
  });

  test('the saved fallback survives a restart', () async {
    when(() => core.getProxies()).thenAnswer((_) async => _twoFilters());
    final profile = Profile.normal(url: 'https://example.invalid/persist');
    final first = buildContainer(profile: profile);
    await actionOf(first).updateGroups();
    final persisted = first.read(appSettingProvider);

    final second = buildContainer(profile: profile, settings: persisted);
    expect(
      portalRuleFallbackFor(second.read(appSettingProvider), profile.id, 'Auto'),
      'Auto 1',
    );
  });

  test('a refresh reorder moves the fallback to the new first url-test, the old '
      'one still present', () async {
    when(() => core.getProxies()).thenAnswer(
      (_) async => _data(['Auto 1', 'Auto 2']),
    );
    final profile = Profile.normal(url: 'https://example.invalid/reorder');
    final container = buildContainer(profile: profile);
    await actionOf(container).updateGroups();
    expect(
      portalRuleFallbackFor(container.read(appSettingProvider), profile.id, 'Auto'),
      'Auto 1',
    );

    when(() => core.getProxies()).thenAnswer(
      (_) async => _data(['Auto 2', 'Auto 1']),
    );
    await actionOf(container).updateGroups();

    expect(
      portalRuleFallbackFor(container.read(appSettingProvider), profile.id, 'Auto'),
      'Auto 2',
    );
  });

  test('the fallback reads the ORIGINAL member order, not the UI sort', () async {
    when(() => core.getProxies()).thenAnswer((_) async => _originalOrderData());
    final profile = Profile.normal(url: 'https://example.invalid/sort');
    final container = buildContainer(profile: profile);
    // A name sort would make the visible order [Auto A, Auto Z]; the original order is
    // [Auto Z, Auto A], so the fallback must be Auto Z.
    container.read(proxiesStyleSettingProvider.notifier).update(
      (state) => state.copyWith(sortType: ProxiesSortType.name),
    );
    await actionOf(container).updateGroups();
    expect(
      portalRuleFallbackFor(container.read(appSettingProvider), profile.id, 'Auto'),
      'Auto Z',
    );

    // Switching the sort to delay must not move the saved fallback.
    container.read(proxiesStyleSettingProvider.notifier).update(
      (state) => state.copyWith(sortType: ProxiesSortType.delay),
    );
    await actionOf(container).updateGroups();
    expect(
      portalRuleFallbackFor(container.read(appSettingProvider), profile.id, 'Auto'),
      'Auto Z',
    );
  });

  test('one core fetch yields both sorted groups and the fallback from that '
      'exact snapshot', () async {
    var calls = 0;
    when(() => core.getProxies()).thenAnswer((_) async {
      calls++;
      return _originalOrderData();
    });
    final profile = Profile.normal(url: 'https://example.invalid/one-fetch');
    final container = buildContainer(profile: profile);
    container.read(proxiesStyleSettingProvider.notifier).update(
      (state) => state.copyWith(sortType: ProxiesSortType.name),
    );

    await actionOf(container).updateGroups();

    // A second core fetch (the B-v3 shape) would bump this and risk mixing generations.
    expect(calls, 1);
    expect(
      portalRuleFallbackFor(container.read(appSettingProvider), profile.id, 'Auto'),
      'Auto Z',
    );
  });

  test('a stale snapshot from a previous profile cannot write its fallback', () async {
    final gate = Completer<ProxiesData>();
    when(() => core.getProxies()).thenAnswer((_) => gate.future);
    final profile = Profile.normal(url: 'https://example.invalid/stale');
    final other = Profile.normal(url: 'https://example.invalid/other');
    final container = buildContainer(profile: profile, others: [other]);
    final action = actionOf(container);
    // Keep the auto-dispose provider alive so its value can be switched mid-flight.
    container.listen(currentProfileIdProvider, (_, _) {});

    final pending = action.updateGroups();
    // The profile switches while the fetch is in flight.
    container.read(currentProfileIdProvider.notifier).value = other.id;
    gate.complete(_originalOrderData());
    await pending;

    expect(
      portalRuleFallbackFor(container.read(appSettingProvider), profile.id, 'Auto'),
      '',
    );
  });

  test('a refresh that drops the saved member recomputes it', () async {
    when(() => core.getProxies()).thenAnswer(
      (_) async => _data(['Auto 1', 'Auto 2']),
    );
    final profile = Profile.normal(url: 'https://example.invalid/refresh');
    final container = buildContainer(profile: profile);
    await actionOf(container).updateGroups();
    expect(
      portalRuleFallbackFor(container.read(appSettingProvider), profile.id, 'Auto'),
      'Auto 1',
    );

    when(() => core.getProxies()).thenAnswer((_) async => _data(['Auto 2']));
    await actionOf(container).updateGroups();

    expect(
      portalRuleFallbackFor(container.read(appSettingProvider), profile.id, 'Auto'),
      'Auto 2',
    );
  });

  test('fallbacks are keyed per profile, not shared across them', () async {
    when(() => core.getProxies()).thenAnswer((_) async => _twoFilters());
    final profile = Profile.normal(url: 'https://example.invalid/p1');
    final other = Profile.normal(url: 'https://example.invalid/p2');
    final container = buildContainer(profile: profile, others: [other]);

    await actionOf(container).updateGroups();

    final settings = container.read(appSettingProvider);
    expect(portalRuleFallbackFor(settings, profile.id, 'Auto'), 'Auto 1');
    expect(portalRuleFallbackFor(settings, other.id, 'Auto'), '');
  });

  group('portalFallbackFor', () {
    test('picks the first url-test member whatever the engine spells', () {
      Group groupWith(String type) => Group(
        name: 'Auto',
        type: GroupType.Selector,
        hidden: false,
        all: [Proxy(name: 'A', type: type), const Proxy(name: 'B', type: 'ss')],
      );
      expect(portalFallbackFor(groupWith('URLTest')), 'A');
      expect(portalFallbackFor(groupWith('url-test')), 'A');
      expect(portalFallbackFor(groupWith('urltest')), 'A');
    });

    test('falls back to the first real member without a url-test', () {
      expect(
        portalFallbackFor(
          Group(
            name: 'Auto',
            type: GroupType.Selector,
            hidden: false,
            all: const [
              Proxy(name: 'DIRECT', type: 'Direct'),
              Proxy(name: 'Server A', type: 'ss'),
            ],
          ),
        ),
        'Server A',
      );
    });

    test('returns null for an all-builtin or empty member list', () {
      expect(
        portalFallbackFor(
          Group(
            name: 'Auto',
            type: GroupType.Selector,
            hidden: false,
            all: const [Proxy(name: 'DIRECT', type: 'Direct')],
          ),
        ),
        isNull,
      );
      expect(
        portalFallbackFor(
          const Group(name: 'Auto', type: GroupType.Selector, hidden: false),
        ),
        isNull,
      );
    });

    test('portalFallbackForRaw skips a missing member and takes the next available '
        'server', () {
      final data = ProxiesData(
        all: const ['Auto'],
        proxies: Map<String, dynamic>.from({
          'Auto': Map<String, dynamic>.from({
            'name': 'Auto',
            'type': 'Selector',
            'now': 'DIRECT',
            'all': ['Gone', 'Server A', 'DIRECT'],
          }),
          'Server A': Map<String, dynamic>.from({'name': 'Server A', 'type': 'ss'}),
          'DIRECT': Map<String, dynamic>.from({'name': 'DIRECT', 'type': 'Direct'}),
        }),
      );
      // 'Gone' is not in `proxies`: it must be skipped, and 'Server A' wins.
      expect(portalFallbackForRaw(data, 'Auto'), 'Server A');
    });
  });

  test('portalRuleFallbacks serializes and deserializes through JSON', () {
    final settings = AppSettingProps(
      portalRuleFallbacks: {
        '7': {'Auto': 'Auto 1', 'Manual': 'Auto 2'},
      },
    );
    // Serialization writes the nested string map as the persisted shape.
    final json = settings.toJson();
    expect(json['portalRuleFallbacks'], {
      '7': {'Auto': 'Auto 1', 'Manual': 'Auto 2'},
    });
    // The same shape the fromJson path reads, parsed back to the nested map.
    final fallbacks = (json['portalRuleFallbacks'] as Map<String, dynamic>).map(
      (k, e) => MapEntry(k, Map<String, String>.from(e as Map)),
    );
    expect(fallbacks, settings.portalRuleFallbacks);
  });

  enableRuleTests();
}

/// A tiny harness exposing the tile's activate action, for the enable-time rule.
class _Activate extends ConsumerWidget {
  const _Activate({required this.group});

  final Group group;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: TextButton(
        onPressed: () =>
            ref.read(portalBypassProvider.notifier).activate(ref, group),
        child: const Text('activate'),
      ),
    );
  }
}

/// A tiny harness exposing the Portals card pick, for the explicit-pick rule.
class _Pick extends ConsumerWidget {
  const _Pick({required this.group});

  final Group group;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: TextButton(
        onPressed: () => selectGroupProxy(
          ref,
          groupName: group.name,
          groupType: group.type,
          proxyName: 'Server A',
        ),
        child: const Text('pick'),
      ),
    );
  }
}

/// A tiny harness exposing both tile actions, to seed and exercise the in-memory bypass.
class _Toggle extends ConsumerWidget {
  const _Toggle({required this.group});

  final Group group;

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
        ],
      ),
    );
  }
}

void enableRuleTests() {
  Future<ProviderContainer> pump(
    WidgetTester tester, {
    required Profile profile,
    required AppSettingProps settings,
    required Group group,
  }) async {
    final container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(() => TestProfiles([profile])),
        currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
        appSettingProvider.overrideWithBuild((_, _) => settings),
        currentGroupsStateProvider.overrideWithValue(
          GroupsState(value: [group]),
        ),
        groupsProvider.overrideWithValue([group]),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TestApp(child: _Activate(group: group)),
      ),
    );
    return container;
  }

  testWidgets('a default-DIRECT activation routes onto its fallback and keeps '
      'the last explicit pick empty', (tester) async {
    final profile = Profile.normal(url: 'https://example.invalid/activate');
    final settings = AppSettingProps(
      portalRuleFallbacks: {
        '${profile.id}': {'Auto': 'Auto 1'},
      },
    );
    final container = await pump(
      tester,
      profile: profile,
      settings: settings,
      group: _directGroup(firstUrlTest: 'Auto 1'),
    );

    await tester.tap(find.text('activate'));
    await tester.pump();

    // The route moves, but the fallback must not masquerade as an explicit pick.
    expect(container.read(currentProfileProvider)?.selectedMap['Auto'], 'Auto 1');
    expect(
      portalRulePickFor(container.read(appSettingProvider), profile.id, 'Auto'),
      '',
    );
  });

  testWidgets('a valid prior explicit pick wins over the saved fallback', (
    tester,
  ) async {
    final profile = Profile.normal(url: 'https://example.invalid/explicit');
    final settings = AppSettingProps(
      portalRulesPicks: {
        '${profile.id}': {'Auto': 'Server A'},
      },
      portalRuleFallbacks: {
        '${profile.id}': {'Auto': 'Auto 1'},
      },
    );
    final container = await pump(
      tester,
      profile: profile,
      settings: settings,
      group: _directGroup(firstUrlTest: 'Auto 1'),
    );

    await tester.tap(find.text('activate'));
    await tester.pump();

    expect(container.read(currentProfileProvider)?.selectedMap['Auto'], 'Server A');
    expect(
      portalRulePickFor(container.read(appSettingProvider), profile.id, 'Auto'),
      'Server A',
    );
  });

  testWidgets('a filter with neither pick nor fallback recomputes from its members', (
    tester,
  ) async {
    final profile = Profile.normal(url: 'https://example.invalid/recompute');
    final container = await pump(
      tester,
      profile: profile,
      settings: const AppSettingProps(),
      group: _directGroup(firstUrlTest: 'Auto 1'),
    );

    await tester.tap(find.text('activate'));
    await tester.pump();

    expect(container.read(currentProfileProvider)?.selectedMap['Auto'], 'Auto 1');
    expect(
      portalRulePickFor(container.read(appSettingProvider), profile.id, 'Auto'),
      '',
    );
  });

  testWidgets('a card pick records the last explicit pick', (tester) async {
    final profile = Profile.normal(url: 'https://example.invalid/card-pick');
    final group = _directGroup(firstUrlTest: 'Auto 1');
    final settings = AppSettingProps(
      portalRuleFallbacks: {
        '${profile.id}': {'Auto': 'Auto 1'},
      },
    );
    final container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(() => TestProfiles([profile])),
        currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
        appSettingProvider.overrideWithBuild((_, _) => settings),
        currentGroupsStateProvider.overrideWithValue(
          GroupsState(value: [group]),
        ),
        groupsProvider.overrideWithValue([group]),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TestApp(child: _Pick(group: group)),
      ),
    );

    await tester.tap(find.text('pick'));
    await tester.pump();

    expect(container.read(currentProfileProvider)?.selectedMap['Auto'], 'Server A');
    expect(
      portalRulePickFor(container.read(appSettingProvider), profile.id, 'Auto'),
      'Server A',
    );
    // The pick's debounce is not the point under test.
    debouncer.cancel((FunctionTag.changeProxy, profile.id, 'Auto'));
  });

  Future<ProviderContainer> pumpToggle(
    WidgetTester tester, {
    required Profile profile,
    required AppSettingProps settings,
    required Group group,
  }) async {
    final container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(() => TestProfiles([profile])),
        currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
        appSettingProvider.overrideWithBuild((_, _) => settings),
        currentGroupsStateProvider.overrideWithValue(
          GroupsState(value: [group]),
        ),
        groupsProvider.overrideWithValue([group]),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TestApp(child: _Toggle(group: group)),
      ),
    );
    return container;
  }

  testWidgets('a null remembered server falls back instead of dead-tapping', (
    tester,
  ) async {
    final profile = Profile.normal(url: 'https://example.invalid/null-restore');
    final group = Group(
      name: 'Auto',
      type: GroupType.Selector,
      hidden: false,
      now: null,
      all: const [
        Proxy(name: 'Auto 1', type: 'URLTest'),
        Proxy(name: 'Server A', type: 'ss'),
        Proxy(name: 'DIRECT', type: 'Direct'),
      ],
    );
    final settings = AppSettingProps(
      portalRuleFallbacks: {
        '${profile.id}': {'Auto': 'Auto 1'},
      },
    );
    final container = await pumpToggle(
      tester,
      profile: profile,
      settings: settings,
      group: group,
    );

    await tester.tap(find.text('deactivate'));
    await tester.pump();
    await tester.tap(find.text('activate'));
    await tester.pump();

    expect(container.read(currentProfileProvider)?.selectedMap['Auto'], 'Auto 1');
  });

  testWidgets('a stale remembered server falls back instead of routing to a '
      'non-member', (tester) async {
    final profile = Profile.normal(url: 'https://example.invalid/stale-restore');
    // 'Gone' is the remembered server but is no longer a member of the filter.
    final group = Group(
      name: 'Auto',
      type: GroupType.Selector,
      hidden: false,
      now: 'Gone',
      all: const [
        Proxy(name: 'Auto 1', type: 'URLTest'),
        Proxy(name: 'Server A', type: 'ss'),
        Proxy(name: 'DIRECT', type: 'Direct'),
      ],
    );
    final settings = AppSettingProps(
      portalRuleFallbacks: {
        '${profile.id}': {'Auto': 'Auto 1'},
      },
    );
    final container = await pumpToggle(
      tester,
      profile: profile,
      settings: settings,
      group: group,
    );

    await tester.tap(find.text('deactivate'));
    await tester.pump();
    await tester.tap(find.text('activate'));
    await tester.pump();

    expect(container.read(currentProfileProvider)?.selectedMap['Auto'], 'Auto 1');
  });

  testWidgets('a valid remembered server restores unchanged', (tester) async {
    final profile = Profile.normal(url: 'https://example.invalid/valid-restore');
    final group = Group(
      name: 'Auto',
      type: GroupType.Selector,
      hidden: false,
      now: 'Server A',
      all: const [
        Proxy(name: 'Auto 1', type: 'URLTest'),
        Proxy(name: 'Server A', type: 'ss'),
        Proxy(name: 'DIRECT', type: 'Direct'),
      ],
    );
    final settings = AppSettingProps(
      portalRuleFallbacks: {
        '${profile.id}': {'Auto': 'Auto 1'},
      },
    );
    final container = await pumpToggle(
      tester,
      profile: profile,
      settings: settings,
      group: group,
    );

    await tester.tap(find.text('deactivate'));
    await tester.pump();
    await tester.tap(find.text('activate'));
    await tester.pump();

    expect(container.read(currentProfileProvider)?.selectedMap['Auto'], 'Server A');
  });
}
