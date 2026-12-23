// Back/route behaviour of the Access (per-app bypass) page when opened from
// Settings, the dashboard entry, and a pushed route.
//
//   flutter test test/views/access_route_test.dart

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/service_probe.dart' show routedOutbound;
import 'package:fl_clash/core/portal_feed.dart' show FeedStrikes;
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/pages/home.dart';
import 'package:fl_clash/providers/ip_quality.dart';
import 'package:fl_clash/providers/outbound_ip.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/providers/routed_probe.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/app_glyphs.dart';
import 'package:fl_clash/ui/icons/glyph.dart';
import 'package:fl_clash/ui/list.dart';
import 'package:fl_clash/views/access.dart';
import 'package:fl_clash/views/dashboard/hero.dart';
import 'package:fl_clash/views/dashboard/portal_controls.dart'
    show portalAvailabilityProvider;
import 'package:fl_clash/views/tools.dart';
import 'package:fl_clash/views/tutorial/portal_tutorial.dart';
import 'package:fl_clash/views/tutorial/tutorial_bus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/app_paths.dart';
import '../helpers/scratch_temp.dart';
import '../helpers/test_app.dart';
import '../helpers/test_profiles.dart';

const _ip = '203.0.113.9';

class _RecordingSetupAction extends SetupAction {
  @override
  Future<bool> setRunning(bool running, {bool initialize = false}) {
    ref.read(runTimeProvider.notifier).value = running ? 1 : null;
    return Future.value(true);
  }
}

class _Ips extends OutboundIpProbe {
  @override
  void refresh(Iterable<String> targets) {}

  @override
  RoutedProbeState<String, IpInfo> build() => const RoutedProbeState({
    routedOutbound: ProbeEntry(
      phase: ProbePhase.fresh,
      value: IpInfo(ip: _ip, countryCode: 'GB'),
    ),
  });
}

class _TestSystemAction extends SystemAction {
  @override
  Future<List<Package>> getPackages() async => ref.read(packagesProvider);

  @override
  Future<bool> isInstalledAppsPermissionGranted() async => true;

  @override
  Future<bool> requestInstalledAppsPermission() async => true;
}

final _packages = [
  const Package(
    packageName: 'com.example.browser',
    label: 'Browser',
    system: false,
    internet: true,
    lastUpdateTime: 0,
  ),
  const Package(
    packageName: 'com.example.chat',
    label: 'Chat',
    system: false,
    internet: true,
    lastUpdateTime: 0,
  ),
];

Profile _profile() => const Profile(
  id: 1,
  type: ProfileType.url,
  url: 'https://sub.example.com/access-route',
  label: 'P1',
  autoUpdateDuration: Duration.zero,
);

NavigationItem _navItem(
  PageLabel label,
  Glyph glyph,
  WidgetBuilder builder,
) => NavigationItem(glyph: glyph, label: label, builder: builder);

/// The window's root route shape: HomeBackScopeContainer around the pages a
/// sidebar destination switches between, with Access keyed like the real one.
class _RealShell extends ConsumerWidget {
  const _RealShell();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = ref.watch(currentPageLabelProvider);
    return HomeBackScopeContainer(
      isTV: false,
      child: Stack(
        children: [
          Offstage(
            offstage: page != PageLabel.dashboard,
            child: const Scaffold(
              body: SafeArea(child: HeroDashboard()),
            ),
          ),
          Offstage(
            offstage: page != PageLabel.tools,
            child: const Scaffold(
              body: SafeArea(
                child: ToolsView(key: GlobalObjectKey(PageLabel.tools)),
              ),
            ),
          ),
          if (page == PageLabel.access)
            const Scaffold(
              body: SafeArea(
                child: AccessView(key: GlobalObjectKey(PageLabel.access)),
              ),
            ),
        ],
      ),
    );
  }
}

ProviderContainer _container({PageLabel page = PageLabel.tools}) {
  final container = ProviderContainer(
    overrides: [
      initProvider.overrideWithBuild((_, _) => true),
      panelLogoPathProvider.overrideWith((_, _) async => null),
      profilesProvider.overrideWith(() => TestProfiles([_profile()])),
      outboundIpProbeProvider.overrideWith(_Ips.new),
      ipQualityProvider.overrideWith(
        (_, ip) async => IpQuality(
          ip: ip,
          source: IpQualitySource.ipInfo,
          type: IpType.residential,
          organization: 'Example',
          asn: 64500,
        ),
      ),
      setupActionProvider.overrideWith(_RecordingSetupAction.new),
      systemActionProvider.overrideWith(_TestSystemAction.new),
      suspendProvider.overrideWithValue(false),
      viewSizeProvider.overrideWithBuild((_, _) => const Size(450, 900)),
      portalAvailabilityProvider.overrideWith(
        (ref) => (
          engine: (available: true, strikes: const FeedStrikes(), reason: ''),
          xray: (available: true, strikes: const FeedStrikes(), reason: ''),
        ),
      ),
      navigationStateProvider.overrideWithValue(
        NavigationState(
          pageLabel: page,
          navigationItems: [
            _navItem(
              PageLabel.dashboard,
              AppGlyphs.dashboard,
              (_) => const HeroDashboard(),
            ),
            _navItem(
              PageLabel.tools,
              AppGlyphs.settings,
              (_) => const ToolsView(),
            ),
            _navItem(
              PageLabel.access,
              AppGlyphs.appsList,
              (_) => const AccessView(),
            ),
          ],
          viewMode: ViewMode.mobile,
          locale: null,
          currentIndex: 0,
        ),
      ),
    ],
  );
  globalState.container = container;
  container.listen(currentProfileIdProvider, (_, _) {});
  container.read(currentProfileIdProvider.notifier).value = 1;
  container.listen(groupsProvider, (_, _) {});
  container.read(groupsProvider.notifier).value = indexGroupMembers([]);
  container.read(packagesProvider.notifier).value = _packages;
  container.read(appSettingProvider.notifier).update(
    (s) => s.copyWith(
      portalPingRulesEnabled: false,
      portalPingXrayEnabled: false,
      tutorialSeen: true,
    ),
  );
  container.read(currentPageLabelProvider.notifier).toPage(page);
  return container;
}

void main() {
  late ProviderContainer container;

  setUpAll(() async {
    final home = scratchTempDir('access-route-test');
    addTearDown(() => trashDir(home));
    await useAppPaths(home);
  });

  setUp(() {
    tourIsShowing = false;
    tourSimulatesSimple.value = false;
    tourScrollLocked.value = false;
    tutorialScreenOpened.value = 0;
    tutorialScreenClosed.value = 0;
    tutorialScreenCloser = null;
    tutorialAccessLessonActive.value = false;
    tourResetTiles.value = 0;
    TutorialBus.last.value = null;
  });

  tearDown(() {
    system.setAndroidForTesting(null);
    tourIsShowing = false;
    tourSimulatesSimple.value = false;
    tourScrollLocked.value = false;
    tutorialScreenOpened.value = 0;
    tutorialScreenClosed.value = 0;
    tutorialScreenCloser = null;
    tutorialAccessLessonActive.value = false;
    tourResetTiles.value = 0;
    TutorialBus.last.value = null;
  });

  Future<void> pumpShell(
    WidgetTester tester,
    ProviderContainer container,
  ) async {
    system.setAndroidForTesting(true);
    tester.view.physicalSize = const Size(450, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final vpnSub = container.listen(vpnSettingProvider, (_, _) {});
    addTearDown(vpnSub.close);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(
          locale: Locale('en'),
          child: _RealShell(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
  }

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pump();
    // Long enough for the route transition (the alert spring is ~404 ms).
    await tester.pump(const Duration(milliseconds: 500));
  }

  void seedSaved(AccessControlProps props) {
    container.read(vpnSettingProvider.notifier).update(
      (state) => state.copyWith(accessControlProps: props),
    );
  }

  testWidgets(
    'Settings Access entry opens the root PageLabel.access destination and Back returns to the dashboard',
    (tester) async {
      container = _container(page: PageLabel.tools);
      addTearDown(container.dispose);
      seedSaved(
        const AccessControlProps(enable: true, rejectList: ['com.example.browser']),
      );
      final l = await AppLocalizations.load(const Locale('en'));
      await pumpShell(tester, container);

      expect(container.read(currentPageLabelProvider), PageLabel.tools);
      expect(find.byType(ToolsView), findsOneWidget);

      await tester.tap(find.text(l.accessControl));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(container.read(currentPageLabelProvider), PageLabel.access,
          reason: 'Settings must use the root/sidebar access destination');
      expect(find.byType(AccessView), findsOneWidget);
      expect(find.text('Browser'), findsOneWidget);
      final accessContext = tester.element(find.byType(AccessView));
      expect(Navigator.of(accessContext).canPop(), isFalse,
          reason: 'Access must not be a pushed route on top of Settings');

      await back(tester);

      expect(container.read(currentPageLabelProvider), PageLabel.dashboard,
          reason: 'Back from root Access returns to the dashboard');
      expect(find.byType(AccessView), findsNothing);
      expect(find.byType(HeroDashboard), findsOneWidget,
          reason: 'the dashboard root must be shown, not a blank root');

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'dashboard Access entry stays on the root destination and Back returns to the dashboard',
    (tester) async {
      container = _container(page: PageLabel.dashboard);
      addTearDown(container.dispose);
      seedSaved(const AccessControlProps(enable: true));
      await pumpShell(tester, container);

      await tester.tap(find.byKey(tutorialKeys[TutorialTarget.accessControl]!));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(container.read(currentPageLabelProvider), PageLabel.access);
      expect(find.byType(AccessView), findsOneWidget);
      final accessContext = tester.element(find.byType(AccessView));
      expect(Navigator.of(accessContext).canPop(), isFalse);

      await back(tester);
      expect(container.read(currentPageLabelProvider), PageLabel.dashboard);
      expect(find.byType(AccessView), findsNothing);
      expect(find.byType(HeroDashboard), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Back with unsaved Access changes keeps Access and its prompt visible until answered',
    (tester) async {
      container = _container(page: PageLabel.access);
      addTearDown(container.dispose);
      seedSaved(
        const AccessControlProps(enable: true, rejectList: ['com.example.browser']),
      );
      final l = await AppLocalizations.load(const Locale('en'));
      await pumpShell(tester, container);

      await tester.tap(find.text('Chat'));
      await tester.pump();
      expect(
        container.read(accessControlStateProvider).rejectList,
        contains('com.example.chat'),
      );

      await back(tester);
      expect(find.text(l.saveChanges), findsOneWidget);
      expect(container.read(currentPageLabelProvider), PageLabel.access,
          reason: 'the prompt must keep Access on screen until answered');
      expect(find.byType(AccessView), findsOneWidget);
      expect(find.byType(HeroDashboard), findsNothing);

      // Dismissing the prompt (system Back on the dialog) leaves the owner on
      // Access with the draft.
      await back(tester);
      expect(find.text(l.saveChanges), findsNothing);
      expect(container.read(currentPageLabelProvider), PageLabel.access);
      expect(find.byType(AccessView), findsOneWidget);
      expect(
        container.read(vpnSettingProvider).accessControlProps.rejectList,
        ['com.example.browser'],
      );

      // Answering Cancel leaves without applying the draft and returns to the
      // dashboard.
      await back(tester);
      expect(find.text(l.saveChanges), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, l.cancel));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(container.read(currentPageLabelProvider), PageLabel.dashboard);
      expect(find.byType(AccessView), findsNothing);
      expect(find.byType(HeroDashboard), findsOneWidget);
      expect(
        container.read(vpnSettingProvider).accessControlProps.rejectList,
        ['com.example.browser'],
      );

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'answering Confirm on the Access prompt saves the draft and then returns to the dashboard',
    (tester) async {
      container = _container(page: PageLabel.access);
      addTearDown(container.dispose);
      seedSaved(
        const AccessControlProps(enable: true, rejectList: ['com.example.browser']),
      );
      final l = await AppLocalizations.load(const Locale('en'));
      await pumpShell(tester, container);

      await tester.tap(find.text('Chat'));
      await tester.pump();
      await back(tester);
      expect(find.text(l.saveChanges), findsOneWidget);
      expect(container.read(currentPageLabelProvider), PageLabel.access);

      await tester.tap(find.widgetWithText(TextButton, l.confirm));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(container.read(currentPageLabelProvider), PageLabel.dashboard);
      expect(find.byType(AccessView), findsNothing);
      expect(
        container.read(vpnSettingProvider).accessControlProps.rejectList,
        containsAll(['com.example.browser', 'com.example.chat']),
      );

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'a pushed Access page closes on Back and leaves its underlying root page alone',
    (tester) async {
      container = _container(page: PageLabel.tools);
      addTearDown(container.dispose);
      // Saved state matches the draft (hasChanges == false) after an earlier Save.
      seedSaved(
        const AccessControlProps(enable: true, rejectList: ['com.example.browser']),
      );
      await AppLocalizations.load(const Locale('en'));
      system.setAndroidForTesting(true);
      tester.view.physicalSize = const Size(450, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final vpnSub = container.listen(vpnSettingProvider, (_, _) {});
      addTearDown(vpnSub.close);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: TestApp(
            locale: const Locale('en'),
            child: Scaffold(
              body: ListView(
                children: [
                  ListItem.open(
                    title: const Text('open-access'),
                    widget: const AccessView(),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.text('open-access'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byType(AccessView), findsOneWidget);
      expect(find.text('Browser'), findsOneWidget);

      await back(tester);

      expect(find.byType(AccessView), findsNothing,
          reason: 'Back must close the pushed Access page');
      expect(container.read(currentPageLabelProvider), PageLabel.tools,
          reason: 'a pushed page must not switch the root destination');

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
