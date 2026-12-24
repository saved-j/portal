import '../helpers/scratch_temp.dart';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/service_probe.dart' show routedOutbound;
import 'package:fl_clash/core/portal_feed.dart' show FeedStrikes;
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/ip_quality.dart';
import 'package:fl_clash/providers/outbound_ip.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/providers/routed_probe.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/dashboard/hero.dart';
import 'package:fl_clash/views/dashboard/portal_controls.dart'
    show portalAvailabilityProvider;
import 'package:fl_clash/views/dashboard/widgets/simple_mode_intro.dart'
    show simpleModeIntroKey;
import 'package:fl_clash/views/tutorial/portal_tutorial.dart';
import 'package:fl_clash/views/tutorial/tutorial_bus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/app_paths.dart';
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

Profile _profile() => const Profile(
  id: 1,
  type: ProfileType.url,
  url: 'https://sub.example.com/abc',
  label: 'P1',
  autoUpdateDuration: Duration.zero,
);

bool? _tutorialSeen;
int _tutorialVersion = 1;
int _tutorialStep = 0;

void main() {
  late ProviderContainer container;

  setUpAll(() async {
    final home = scratchTempDir('tutorial-entry');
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
    tourResetTiles.value = 0;
    TutorialBus.last.value = null;
  });

  void setUpEnv({
    required bool tutorialSeen,
    int? tutorialVersion,
    int tutorialStep = 0,
    Mode mode = Mode.global,
    bool portalSimpleIntroSeen = false,
  }) {
    _tutorialSeen = tutorialSeen;
    _tutorialVersion = tutorialVersion ?? 1;
    _tutorialStep = tutorialStep;
    container = ProviderContainer(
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
        suspendProvider.overrideWithValue(false),
        viewSizeProvider.overrideWithBuild((_, _) => const Size(450, 900)),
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
    globalState.container = container;
    addTearDown(container.dispose);
    container.listen(currentProfileIdProvider, (_, _) {});
    container.read(currentProfileIdProvider.notifier).value = 1;
    container.listen(groupsProvider, (_, _) {});
    container.read(groupsProvider.notifier).value = indexGroupMembers([]);
    container
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: mode));
    container.read(portalProfileSlotsProvider.notifier).restore((
      networkProfileId: 1,
      simpleProfileId: 1,
      simpleProfileFormat: SimplePortalFormat.xray,
      simpleProfileVariantId: null,
    ));
    container.read(appSettingProvider.notifier).update(
      (s) => s.copyWith(
        portalPingRulesEnabled: false,
        portalPingXrayEnabled: false,
        tutorialSeen: _tutorialSeen!,
        tutorialVersion: _tutorialVersion,
        tutorialStep: _tutorialStep,
        portalSimpleIntroSeen: portalSimpleIntroSeen,
      ),
    );
  }

  Future<void> pumpHero(WidgetTester tester, {bool lockScroll = true}) async {
    tester.view.physicalSize = const Size(450, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    // The tour locks scrolling in initState; starting locked avoids a debug-only
    // setState-during-build assertion on the dashboard's lock listener. The simple
    // intro never touches the lock, so its first-launch tests leave it alone.
    tourScrollLocked.value = lockScroll;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(
          locale: Locale('en'),
          child: Scaffold(body: HeroDashboard()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
    container.dispose();
    tourIsShowing = false;
    tourSimulatesSimple.value = false;
    tourScrollLocked.value = false;
    tutorialScreenOpened.value = 0;
    tutorialScreenClosed.value = 0;
    tutorialScreenCloser = null;
    TutorialBus.last.value = null;
  }

  testWidgets('completed tutorial is never auto-started on startup or after an upgrade', (
    tester,
  ) async {
    system.setAndroidForTesting(true);
    for (final version in [tutorialVersion, tutorialVersion - 1]) {
      setUpEnv(
        tutorialSeen: true,
        tutorialVersion: version,
        tutorialStep: 3,
      );
      await pumpHero(tester);

      expect(tourIsShowing, isFalse);
      expect(find.byType(PortalTutorial), findsNothing);

      await unmount(tester);
    }
  });

  testWidgets('first launch in the simple mode shows only the simple intro', (
    tester,
  ) async {
    system.setAndroidForTesting(true);
    setUpEnv(tutorialSeen: false, tutorialVersion: 1, tutorialStep: 0);
    await pumpHero(tester, lockScroll: false);

    expect(tourIsShowing, isFalse);
    expect(find.byType(PortalTutorial), findsNothing);
    expect(find.byKey(simpleModeIntroKey), findsOneWidget);
    // The simple portal's first run belongs to its own intro: the walk is neither
    // opened over it nor given a mode to force.
    expect(container.read(patchClashConfigProvider).mode, Mode.global);
    expect(tourSimulatesSimple.value, isFalse);
    expect(container.read(appSettingProvider).portalSimpleIntroSeen, isFalse);

    await unmount(tester);
  });

  testWidgets(
    'first launch in the network mode starts the walk on the first network lesson',
    (tester) async {
      system.setAndroidForTesting(true);
      setUpEnv(
        tutorialSeen: false,
        tutorialVersion: 1,
        tutorialStep: 0,
        mode: Mode.rule,
      );
      await pumpHero(tester);

      expect(tourIsShowing, isTrue);
      expect(find.byType(PortalTutorial), findsOneWidget);
      // The switch lesson is done by fact: the walk opens on the tile lesson and
      // never forces the simple portal back just to teach the switch.
      expect(find.text('Tap to enable a filter'), findsOneWidget);
      expect(find.text('2 of 9'), findsOneWidget);
      expect(find.text('Portal network'), findsNothing);
      expect(find.byKey(simpleModeIntroKey), findsNothing);
      expect(container.read(patchClashConfigProvider).mode, Mode.rule);
      expect(tourSimulatesSimple.value, isFalse);

      await unmount(tester);
    },
  );

  testWidgets(
    'a seen simple intro does not suppress the walk when the network becomes active',
    (tester) async {
      system.setAndroidForTesting(true);
      setUpEnv(
        tutorialSeen: false,
        tutorialVersion: 1,
        tutorialStep: 0,
        mode: Mode.global,
        portalSimpleIntroSeen: true,
      );
      await pumpHero(tester);

      expect(tourIsShowing, isFalse);
      expect(find.byType(PortalTutorial), findsNothing);
      expect(find.byKey(simpleModeIntroKey), findsNothing);

      container
          .read(patchClashConfigProvider.notifier)
          .update((state) => state.copyWith(mode: Mode.rule));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(tourIsShowing, isTrue);
      expect(find.byType(PortalTutorial), findsOneWidget);
      expect(find.text('Tap to enable a filter'), findsOneWidget);
      expect(container.read(patchClashConfigProvider).mode, Mode.rule);
      expect(tourSimulatesSimple.value, isFalse);

      await unmount(tester);
    },
  );

  testWidgets('unfinished first-run tutorial resumes at its saved step', (
    tester,
  ) async {
    system.setAndroidForTesting(true);
    setUpEnv(
      tutorialSeen: false,
      tutorialVersion: tutorialVersion,
      tutorialStep: 2,
      mode: Mode.rule,
    );
    await pumpHero(tester);

    expect(tourIsShowing, isTrue);
    expect(find.byType(PortalTutorial), findsOneWidget);
    expect(find.text('Tile view'), findsOneWidget);
    expect(find.text('3 of 9'), findsOneWidget);

    await unmount(tester);
  });
}
