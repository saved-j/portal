import 'package:fl_clash/ui/segmented_control.dart';
import 'package:fl_clash/common/system.dart' show system;
import 'package:fl_clash/core/portal_feed.dart' show FeedStrikes;
import 'package:fl_clash/core/power_status.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/dashboard/portal_controls.dart';
import 'package:fl_clash/views/tutorial/tutorial_bus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/test_app.dart';
import '../../helpers/test_profiles.dart';

class _RecordingPeriodSetup extends SetupAction {
  int applies = 0;

  @override
  Future<bool> applyProfile({
    bool silence = false,
    bool force = false,
    Future<void> Function()? preloadInvoke,
  }) async {
    applies++;
    return true;
  }
}

/// Each mode draws its own stops and confirms thirty seconds before saving when required.
void main() {
  Group group(String name) => Group(
    type: GroupType.Selector,
    name: name,
    hidden: false,
    now: 'Server $name',
    all: [Proxy(name: 'Server $name', type: 'ss')],
  );

  Future<({ProviderContainer container, AppLocalizations l10n})> openDialog(
    WidgetTester tester, {
    required bool mobile,
    bool readyCore = false,
    bool simple = false,
    bool tv = false,
    int? storedInterval,
    Locale locale = const Locale('en'),
    PowerStatus power = const PowerStatus(
      hasBattery: false,
      source: PowerSource.ac,
    ),
  }) async {
    // tv=true is Android TV (120 s default, no battery warning, its own button);
    // tv=false is an Android phone when mobile is true and a desktop otherwise.
    system.setAndroidForTesting(mobile);
    system.setTVForTesting(tv);
    addTearDown(() {
      system.setAndroidForTesting(null);
      system.setTVForTesting(false);
    });
    tester.view.physicalSize = const Size(600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final profile = Profile.normal(url: 'https://example.invalid/period');
    final container = ProviderContainer(
      overrides: [
        if (readyCore) initProvider.overrideWithBuild((_, _) => true),
        if (readyCore)
          setupActionProvider.overrideWith(_RecordingPeriodSetup.new),
        autoPingMobileProvider.overrideWithValue(mobile),
        autoPingTvProvider.overrideWithValue(tv),
        autoPingPowerStatusProvider.overrideWithValue(() async => power),
        profilesProvider.overrideWith(() => TestProfiles([profile])),
        currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
        groupsProvider.overrideWithValue([group('Alpha')]),
        portalAvailabilityProvider.overrideWith(
          (ref) => (
            engine: (available: true, strikes: const FeedStrikes(), reason: ''),
            xray: (available: true, strikes: const FeedStrikes(), reason: ''),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    // A write before the tree is up has no listener holding the settings alive.
    container.listen(appSettingProvider, (_, _) {});
    if (storedInterval != null) {
      container
          .read(appSettingProvider.notifier)
          .update(
            (s) => simple
                ? s.copyWith(portalPingXrayInterval: storedInterval)
                : s.copyWith(
                    portalPingRulesInterval: storedInterval,
                    portalPingRulesAsInSubscription: false,
                  ),
          );
    }
    container
        .read(patchClashConfigProvider.notifier)
        .update(
          (state) => state.copyWith(mode: simple ? Mode.global : Mode.rule),
        );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TestApp(
          locale: locale,
          child: const Scaffold(body: PortalModeSwitch()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    if (tv) {
      await tester.tap(find.byKey(const ValueKey('tv-auto-ping-period')));
    } else {
      await tester.longPress(find.byKey(const ValueKey('portal-test-all')));
    }
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    return (container: container, l10n: await AppLocalizations.load(locale));
  }

  Future<List<int>> storedStops(
    WidgetTester tester,
    ProviderContainer container,
    AppLocalizations l10n, {
    bool simple = false,
  }) async {
    final stops = <int>[];
    for (var stop = 1; stop <= 12; stop++) {
      final slider = find.byType(Slider);
      if (slider.evaluate().isEmpty) break;
      final widget = tester.widget<Slider>(slider);
      if (stop > widget.divisions!) break;
      widget.onChanged!(stop.toDouble());
      await tester.pumpAndSettle();
      // The thirty-second stop asks before it is written; accepting it is what this helper
      // does when it walks the whole scale.
      final accept = find.text(l10n.autoPingThirtyAccept);
      if (accept.evaluate().isNotEmpty) {
        await tester.tap(accept);
        await tester.pumpAndSettle();
      }
      final settings = container.read(appSettingProvider);
      final seconds = simple
          ? settings.portalPingXrayInterval
          : settings.portalPingRulesInterval;
      expect(container.read(autoPingProvider).interval.inSeconds, seconds);
      stops.add(seconds);
    }
    return stops;
  }

  /// A period is a real timer; the tree goes and the container goes with it, or the binding
  /// reports a timer still pending after the test.
  Future<void> close(WidgetTester tester, ProviderContainer container) async {
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  }

  testWidgets(
    'holding the real bolt reports opening and closing its options to the tour',
    (tester) async {
      TutorialBus.last.value = null;
      addTearDown(() => TutorialBus.last.value = null);
      final opened = await openDialog(tester, mobile: true, tv: false);
      expect(TutorialBus.last.value, TutorialEvent.pingPeriodOpened);
      await tester.tap(find.text(opened.l10n.confirm));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(TutorialBus.last.value, TutorialEvent.pingPeriodClosed);
      await close(tester, opened.container);
    },
  );

  testWidgets('holding AUTO opens the independent per-server editor', (
    tester,
  ) async {
    final opened = await openDialog(tester, mobile: true, simple: true);
    await tester.tap(find.text(opened.l10n.confirm));
    await tester.pumpAndSettle();
    final before = opened.container.read(autoPingProvider).enabled;
    await tester.longPress(
      find.byKey(const ValueKey('portal-auto-exclusions-hold')),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('auto-exclusion-tutorial-ok')), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    expect(opened.container.read(autoPingProvider).enabled, before);
    await tester.tap(find.byKey(const Key('auto-exclusion-tutorial-ok')));
    await tester.pumpAndSettle();
    expect(
      opened.container.read(appSettingProvider).portalAutoExcludedCountries,
      containsAll(['RU', 'CN']),
    );
    expect(
      opened.container
          .read(appSettingProvider)
          .portalAutoExcludedNodes
          .values
          .single,
      isEmpty,
    );
    await close(tester, opened.container);
  });

  testWidgets('Mihomo shows exactly three disabled methods fixed at True', (
    tester,
  ) async {
    final opened = await openDialog(
      tester,
      mobile: true,
      tv: false,
      locale: const Locale('ru'),
    );
    final selector = tester.widget<SegmentedControl<PingAlgorithm>>(
      find.byKey(const ValueKey('ping-algorithm')),
    );
    expect(selector.segments.map((s) => s.$2), [
      'Красивый',
      'Обычный',
      'Истинный',
    ]);
    expect(selector.value, PingAlgorithm.native);
    expect(selector.onChanged, isNull);
    await tester.tap(find.text('Красивый'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<SegmentedControl<PingAlgorithm>>(
            find.byKey(const ValueKey('ping-algorithm')),
          )
          .value,
      PingAlgorithm.native,
    );
    expect(find.text(opened.l10n.pingTrueDescription), findsOneWidget);
    expect(find.text(opened.l10n.pingAlternativeWarning), findsNothing);
    expect(find.byType(Switch), findsNothing);
    await close(tester, opened.container);
  });

  testWidgets(
    'Xray long press selects alternatives with warning and defaults to native at 600s',
    (tester) async {
      final opened = await openDialog(
        tester,
        mobile: true,
        simple: true,
        tv: false,
      );
      final selector = find.byKey(const ValueKey('ping-algorithm'));
      expect(
        tester.widget<SegmentedControl<PingAlgorithm>>(selector).value,
        PingAlgorithm.native,
      );
      expect(opened.container.read(autoPingProvider).enabled, isTrue);
      expect(opened.container.read(autoPingProvider).interval.inSeconds, 600);
      for (final algorithm in [PingAlgorithm.beautiful, PingAlgorithm.normal]) {
        tester.widget<SegmentedControl<PingAlgorithm>>(selector).onChanged!(
          algorithm,
        );
        await tester.pumpAndSettle();
        expect(
          opened.container.read(appSettingProvider).portalPingXrayAlgorithm,
          algorithm,
        );
        expect(find.text(opened.l10n.pingAlternativeWarning), findsOneWidget);
        expect(find.text(opened.l10n.pingTrueDescription), findsNothing);
      }
      tester.widget<SegmentedControl<PingAlgorithm>>(selector).onChanged!(
        PingAlgorithm.native,
      );
      await tester.pumpAndSettle();
      expect(find.text(opened.l10n.pingAlternativeWarning), findsNothing);
      tester.widget<Slider>(find.byType(Slider)).onChanged!(0);
      await tester.pumpAndSettle();
      expect(opened.container.read(autoPingProvider).enabled, isFalse);
      expect(find.text(opened.l10n.autoPingOff), findsOneWidget);
      await tester.ensureVisible(find.text(opened.l10n.autoPingDefault));
      await tester.tap(find.text(opened.l10n.autoPingDefault));
      await tester.pumpAndSettle();
      expect(opened.container.read(autoPingProvider).enabled, isTrue);
      expect(opened.container.read(autoPingProvider).interval.inSeconds, 600);
      expect(find.byType(Switch), findsNothing);
      await close(tester, opened.container);
    },
  );

  for (final mobile in [true, false]) {
    testWidgets('Xray offers all nine stops with mobile=$mobile', (
      tester,
    ) async {
      final opened = await openDialog(
        tester,
        mobile: mobile,
        simple: true,
        locale: const Locale('ru'),
      );
      final slider = tester.widget<Slider>(find.byType(Slider));
      expect(slider.min, 0);
      expect(slider.divisions, 9);
      // Phone default 600 s is the sixth stop above Off; desktop default 120 s
      // is the second (30, 60, 120).
      expect(slider.value, mobile ? 6 : 3);
      expect(
        find.text(opened.l10n.profileMinutesFigure(mobile ? 10 : 2)),
        findsOneWidget,
      );
      final selector = find.byKey(const ValueKey('ping-algorithm'));
      expect(
        tester
            .widget<SegmentedControl<PingAlgorithm>>(selector)
            .segments
            .map((s) => s.$2),
        ['Красивый', 'Обычный', 'Истинный'],
      );
      expect(
        tester.getTopLeft(selector).dy,
        greaterThan(
          tester.getBottomLeft(find.text(opened.l10n.autoPingHoldHint)).dy,
        ),
      );
      expect(
        await storedStops(tester, opened.container, opened.l10n, simple: true),
        [30, 60, 120, 180, 300, 600, 900, 1800, 3600],
      );
      expect(find.text(opened.l10n.profileMinutesFigure(60)), findsOneWidget);
      expect(
        opened.container.read(appSettingProvider).portalPingRulesInterval,
        mobile ? 600 : 120,
      );

      await tester.tap(find.text(opened.l10n.confirm));
      await tester.pumpAndSettle();
      await tester.longPress(find.byKey(const ValueKey('portal-test-all')));
      await tester.pumpAndSettle();
      expect(tester.widget<Slider>(find.byType(Slider)).value, 9);
      expect(opened.container.read(autoPingProvider).interval.inSeconds, 3600);
      tester.widget<Slider>(find.byType(Slider)).onChanged!(0);
      await tester.pumpAndSettle();
      expect(tester.widget<Slider>(find.byType(Slider)).value, 0);
      expect(find.text(opened.l10n.autoPingOff), findsOneWidget);
      expect(
        opened.container.read(appSettingProvider).portalPingXrayEnabled,
        isFalse,
      );
      expect(
        opened.container.read(appSettingProvider).portalPingXrayInterval,
        3600,
      );

      await tester.ensureVisible(find.text(opened.l10n.autoPingDefault));
      await tester.tap(find.text(opened.l10n.autoPingDefault));
      await tester.pumpAndSettle();
      expect(tester.widget<Slider>(find.byType(Slider)).value, mobile ? 6 : 3);
      expect(
        opened.container.read(appSettingProvider).portalPingXrayEnabled,
        isTrue,
      );
      expect(
        opened.container.read(appSettingProvider).portalPingXrayInterval,
        mobile ? 600 : 120,
      );
      expect(
        find.text(opened.l10n.profileMinutesFigure(mobile ? 10 : 2)),
        findsOneWidget,
      );
      await close(tester, opened.container);
    });

    testWidgets('Xray confirms 30s before saving with mobile=$mobile', (
      tester,
    ) async {
      final opened = await openDialog(tester, mobile: mobile, simple: true);
      tester.widget<Slider>(find.byType(Slider)).onChanged!(1);
      await tester.pumpAndSettle();
      if (!mobile) {
        // Stationary desktop: no battery warning, so thirty seconds needs no question.
        expect(find.text(opened.l10n.autoPingThirtyConfirm), findsNothing);
        expect(
          opened.container.read(appSettingProvider).portalPingXrayInterval,
          30,
        );
        expect(
          opened.container.read(appSettingProvider).portalPingRulesInterval,
          120,
        );
        await close(tester, opened.container);
        return;
      }
      expect(find.text(opened.l10n.autoPingThirtyConfirm), findsOneWidget);
      expect(
        opened.container.read(appSettingProvider).portalPingXrayInterval,
        600,
      );
      expect(opened.container.read(autoPingProvider).interval.inSeconds, 600);

      await tester.tap(find.text(opened.l10n.autoPingThirtyCancel));
      await tester.pumpAndSettle();
      expect(find.text(opened.l10n.autoPingThirtyConfirm), findsNothing);
      expect(tester.widget<Slider>(find.byType(Slider)).value, mobile ? 6 : 3);
      expect(
        opened.container.read(appSettingProvider).portalPingXrayInterval,
        600,
      );
      expect(opened.container.read(autoPingProvider).interval.inSeconds, 600);

      tester.widget<Slider>(find.byType(Slider)).onChanged!(1);
      await tester.pumpAndSettle();
      await tester.tap(find.text(opened.l10n.autoPingThirtyAccept));
      await tester.pumpAndSettle();
      expect(find.text(opened.l10n.autoPingThirtyConfirm), findsNothing);
      expect(tester.widget<Slider>(find.byType(Slider)).value, 1);
      expect(
        opened.container.read(appSettingProvider).portalPingXrayInterval,
        30,
      );
      expect(opened.container.read(autoPingProvider).interval.inSeconds, 30);
      expect(
        opened.container.read(appSettingProvider).portalPingRulesInterval,
        mobile ? 600 : 120,
      );
      await close(tester, opened.container);
    });

    testWidgets(
      'Xray asks again when enabling stored 30s with mobile=$mobile',
      (tester) async {
        final opened = await openDialog(
          tester,
          mobile: mobile,
          simple: true,
          storedInterval: 30,
        );
        expect(tester.widget<Slider>(find.byType(Slider)).value, 1);
        expect(find.text(opened.l10n.autoPingThirtyConfirm), findsNothing);
        tester.widget<Slider>(find.byType(Slider)).onChanged!(0);
        await tester.pumpAndSettle();
        tester.widget<Slider>(find.byType(Slider)).onChanged!(1);
        await tester.pumpAndSettle();
        if (!mobile) {
          // A stationary desktop never asks; the stored 30 s is taken back on.
          expect(find.text(opened.l10n.autoPingThirtyConfirm), findsNothing);
          expect(
            opened.container.read(appSettingProvider).portalPingXrayEnabled,
            isTrue,
          );
          expect(tester.widget<Slider>(find.byType(Slider)).value, 1);
          await close(tester, opened.container);
          return;
        }
        expect(find.text(opened.l10n.autoPingThirtyConfirm), findsOneWidget);
        expect(
          opened.container.read(appSettingProvider).portalPingXrayEnabled,
          isFalse,
        );
        await tester.tap(find.text(opened.l10n.autoPingThirtyCancel));
        await tester.pumpAndSettle();
        expect(tester.widget<Slider>(find.byType(Slider)).value, 0);
        expect(
          opened.container.read(appSettingProvider).portalPingXrayEnabled,
          isFalse,
        );
        await close(tester, opened.container);
      },
    );
  }

  testWidgets(
    'confirming a new network period reapplies the warm native core once',
    (tester) async {
      final opened = await openDialog(tester, mobile: true, readyCore: true);
      final slider = tester.widget<Slider>(find.byType(Slider));
      slider.onChanged!(3.0);
      await tester.pump();
      final action =
          opened.container.read(setupActionProvider.notifier)
              as _RecordingPeriodSetup;
      expect(action.applies, 0);
      await tester.tap(find.text(opened.l10n.confirm));
      await tester.pumpAndSettle();
      expect(action.applies, 1);
      expect(
        opened.container.read(appSettingProvider).portalPingRulesInterval,
        90,
      );
      await close(tester, opened.container);
    },
  );

  testWidgets(
    'Mihomo defaults to an explicit 600s period and offers thirty seconds first',
    (tester) async {
      final opened = await openDialog(tester, mobile: true);
      final slider = tester.widget<Slider>(find.byType(Slider));
      // Off plus the eleven periods, preserving the older four-minute stop and
      // extending the slider to one hour.
      expect(slider.divisions, 11);
      expect(slider.value, 8.0);
      expect(
        opened.container.read(appSettingProvider).portalPingRulesInterval,
        600,
      );
      expect(opened.container.read(autoPingProvider).interval.inSeconds, 600);
      expect(opened.container.read(autoPingProvider).enabled, isTrue);
      expect(opened.container.read(autoPingProvider).asInSubscription, isFalse);
      expect(find.text(opened.l10n.autoPingThirtyConfirm), findsNothing);
      // Moving the slider chooses an explicit override.
      final dialog = tester.widget<Slider>(find.byType(Slider));
      dialog.onChanged!(3.0);
      await tester.pumpAndSettle();
      expect(tester.widget<Slider>(find.byType(Slider)).value, 3.0);
      await close(tester, opened.container);
    },
  );

  testWidgets(
    'a phone asks before thirty seconds; "not now" keeps the current period',
    (tester) async {
      final opened = await openDialog(tester, mobile: true);
      final slider = tester.widget<Slider>(find.byType(Slider));
      slider.onChanged!(1.0);
      await tester.pumpAndSettle();

      expect(find.text(opened.l10n.autoPingThirtyConfirm), findsOneWidget);
      expect(find.text(opened.l10n.autoPingThirtyAccept), findsOneWidget);
      expect(find.text(opened.l10n.autoPingThirtyCancel), findsOneWidget);
      // The question is asked before anything is written, run, or restarted.
      expect(
        opened.container.read(appSettingProvider).portalPingRulesInterval,
        600,
      );
      expect(opened.container.read(autoPingProvider).interval.inSeconds, 600);

      await tester.tap(find.text(opened.l10n.autoPingThirtyCancel));
      await tester.pumpAndSettle();

      expect(find.text(opened.l10n.autoPingThirtyConfirm), findsNothing);
      expect(
        opened.container.read(appSettingProvider).portalPingRulesInterval,
        600,
      );
      expect(opened.container.read(autoPingProvider).interval.inSeconds, 600);
      expect(tester.widget<Slider>(find.byType(Slider)).value, 8.0);
      expect(opened.container.read(autoPingProvider).enabled, isTrue);
      expect(opened.container.read(autoPingProvider).asInSubscription, isFalse);
      await close(tester, opened.container);
    },
  );

  testWidgets('a phone takes thirty seconds after "I understand"', (
    tester,
  ) async {
    final opened = await openDialog(tester, mobile: true);
    final slider = tester.widget<Slider>(find.byType(Slider));
    slider.onChanged!(1.0);
    await tester.pumpAndSettle();
    expect(
      opened.container.read(appSettingProvider).portalPingRulesInterval,
      600,
    );

    await tester.tap(find.text(opened.l10n.autoPingThirtyAccept));
    await tester.pumpAndSettle();

    expect(find.text(opened.l10n.autoPingThirtyConfirm), findsNothing);
    expect(
      opened.container.read(appSettingProvider).portalPingRulesInterval,
      30,
    );
    expect(opened.container.read(autoPingProvider).interval.inSeconds, 30);
    expect(find.text(opened.l10n.secondsCount(30)), findsOneWidget);
    expect(tester.widget<Slider>(find.byType(Slider)).value, 1.0);
    await close(tester, opened.container);
  });

  testWidgets('a stored thirty-second period is honored without a question', (
    tester,
  ) async {
    final opened = await openDialog(tester, mobile: true, storedInterval: 30);
    expect(
      opened.container.read(appSettingProvider).portalPingRulesInterval,
      30,
    );
    expect(opened.container.read(autoPingProvider).interval.inSeconds, 30);
    final slider = tester.widget<Slider>(find.byType(Slider));
    // An explicit 30 s override is honored.
    expect(slider.value, 1.0);
    expect(find.text(opened.l10n.autoPingThirtyConfirm), findsNothing);

    slider.onChanged!(2.0);
    await tester.pumpAndSettle();
    expect(find.text(opened.l10n.autoPingThirtyConfirm), findsNothing);
    expect(
      opened.container.read(appSettingProvider).portalPingRulesInterval,
      60,
    );
    await close(tester, opened.container);
  });

  testWidgets('accepting thirty seconds re-applies the native period once', (
    tester,
  ) async {
    final opened = await openDialog(tester, mobile: true, readyCore: true);
    final slider = tester.widget<Slider>(find.byType(Slider));
    slider.onChanged!(1.0);
    await tester.pumpAndSettle();
    await tester.tap(find.text(opened.l10n.autoPingThirtyAccept));
    await tester.pumpAndSettle();

    final action =
        opened.container.read(setupActionProvider.notifier)
            as _RecordingPeriodSetup;
    expect(action.applies, 0);
    await tester.tap(find.text(opened.l10n.confirm));
    await tester.pumpAndSettle();
    expect(action.applies, 1);
    expect(
      opened.container.read(appSettingProvider).portalPingRulesInterval,
      30,
    );
    await close(tester, opened.container);
  });

  testWidgets('a phone still offers the minute stops above thirty', (
    tester,
  ) async {
    final opened = await openDialog(tester, mobile: true);
    expect(await storedStops(tester, opened.container, opened.l10n), [
      30,
      60,
      90,
      120,
      180,
      240,
      300,
      600,
      900,
      1800,
      3600,
    ]);
    expect(find.text(opened.l10n.autoPingPeriodNote), findsOneWidget);
    expect(find.text(opened.l10n.autoPingHoldHint), findsOneWidget);
    await close(tester, opened.container);
  });

  testWidgets('a desk offers the twelve stops from fifteen seconds up', (
    tester,
  ) async {
    final opened = await openDialog(tester, mobile: false);
    final slider = tester.widget<Slider>(find.byType(Slider));
    expect(slider.divisions, 12);
    // The shortest stop is a desk's own: fifteen seconds, named in seconds.
    slider.onChanged!(1.0);
    await tester.pump();
    expect(find.text('15 ${opened.l10n.seconds}'), findsOneWidget);
    expect(await storedStops(tester, opened.container, opened.l10n), [
      15,
      30,
      45,
      60,
      90,
      120,
      180,
      300,
      600,
      900,
      1800,
      3600,
    ]);
    // A stationary desktop has no battery to warn about.
    expect(find.text(opened.l10n.autoPingPeriodNote), findsNothing);
    await close(tester, opened.container);
  });

  testWidgets('a desk takes thirty seconds without asking', (tester) async {
    final opened = await openDialog(tester, mobile: false);
    final slider = tester.widget<Slider>(find.byType(Slider));
    slider.onChanged!(2.0);
    await tester.pumpAndSettle();
    expect(find.text(opened.l10n.autoPingThirtyConfirm), findsNothing);
    expect(
      opened.container.read(appSettingProvider).portalPingRulesInterval,
      30,
    );
    await close(tester, opened.container);
  });

  testWidgets('a desk period stored before the phone opens is lifted on sight', (
    tester,
  ) async {
    system.setTVForTesting(true);
    addTearDown(() => system.setTVForTesting(false));
    tester.view.physicalSize = const Size(600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final profile = Profile.normal(url: 'https://example.invalid/period');
    final container = ProviderContainer(
      overrides: [
        autoPingMobileProvider.overrideWithValue(true),
        autoPingPowerStatusProvider.overrideWithValue(
          () async => const PowerStatus.unknown(),
        ),
        profilesProvider.overrideWith(() => TestProfiles([profile])),
        currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
        groupsProvider.overrideWithValue([group('Alpha')]),
        portalAvailabilityProvider.overrideWith(
          (ref) => (
            engine: (available: true, strikes: const FeedStrikes(), reason: ''),
            xray: (available: true, strikes: const FeedStrikes(), reason: ''),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    // A write before the tree is up has no listener holding the settings alive.
    container.listen(appSettingProvider, (_, _) {});
    container
        .read(appSettingProvider.notifier)
        .update((s) => s.copyWith(portalPingRulesInterval: 15));
    container
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.rule));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(
          locale: Locale('en'),
          child: Scaffold(body: PortalModeSwitch()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tv-auto-ping-period')));
    await tester.pumpAndSettle();
    expect(find.textContaining('15 '), findsNothing);
    // The stored override follows the phone's floor; subscription timing stays native.
    expect(container.read(autoPingProvider).interval.inSeconds, 30);
    expect(container.read(autoPingProvider).enabled, isTrue);
    await close(tester, container);
  });
}
