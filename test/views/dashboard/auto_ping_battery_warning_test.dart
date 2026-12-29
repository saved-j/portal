import 'package:fl_clash/common/system.dart' show system;
import 'package:fl_clash/core/portal_feed.dart' show FeedStrikes;
import 'package:fl_clash/core/power_status.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/providers/portal_window_visual.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/dashboard/portal_controls.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/test_app.dart';
import '../../helpers/test_profiles.dart';

/// The auto-ping dialog's battery warning follows the machine: an Android
/// phone keeps it, Android TV and a stationary desktop never show it, and a
/// laptop shows it only while it is drawing from its battery.
void main() {
  Group group(String name) => Group(
    type: GroupType.Selector,
    name: name,
    hidden: false,
    now: 'Server $name',
    all: [Proxy(name: 'Server $name', type: 'ss')],
  );

  Future<
    ({
      ProviderContainer container,
      ValueNotifier<PowerStatus> power,
      ValueNotifier<int> reads,
      AppLocalizations l10n,
    })
  >
  openDialog(
    WidgetTester tester, {
    required bool mobile,
    required bool tv,
    required PowerStatus power,
    bool simple = false,
  }) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    system.setAndroidForTesting(mobile);
    system.setTVForTesting(tv);
    addTearDown(() {
      system.setAndroidForTesting(null);
      system.setTVForTesting(false);
    });
    final status = ValueNotifier<PowerStatus>(power);
    final reads = ValueNotifier<int>(0);
    addTearDown(status.dispose);
    addTearDown(reads.dispose);
    tester.view.physicalSize = const Size(600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final profile = Profile.normal(url: 'https://example.invalid/warning');
    final container = ProviderContainer(
      overrides: [
        autoPingMobileProvider.overrideWithValue(mobile),
        autoPingTvProvider.overrideWithValue(tv),
        autoPingPowerStatusProvider.overrideWithValue(
          () async {
            reads.value++;
            return status.value;
          },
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
    container.listen(appSettingProvider, (_, _) {});
    container
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: simple ? Mode.global : Mode.rule));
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
    if (tv) {
      await tester.tap(find.byKey(const ValueKey('tv-auto-ping-period')));
    } else {
      await tester.longPress(find.byKey(const ValueKey('portal-test-all')));
    }
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    return (
      container: container,
      power: status,
      reads: reads,
      l10n: await AppLocalizations.load(const Locale('en')),
    );
  }

  int storedInterval(ProviderContainer container, {required bool simple}) {
    final settings = container.read(appSettingProvider);
    return simple
        ? settings.portalPingXrayInterval
        : settings.portalPingRulesInterval;
  }

  Future<void> close(WidgetTester tester, ProviderContainer container) async {
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  }

  const acDesktop = PowerStatus(hasBattery: false, source: PowerSource.ac);
  const laptopAc = PowerStatus(hasBattery: true, source: PowerSource.ac);
  const laptopBattery = PowerStatus(
    hasBattery: true,
    source: PowerSource.battery,
  );

  testWidgets(
    'period dialog pauses battery work on inactive, blur, and minimize',
    (tester) async {
      final opened = await openDialog(
        tester,
        mobile: false,
        tv: false,
        power: laptopAc,
      );
      final visual = opened.container.read(portalWindowVisualProvider.notifier);
      expect(opened.reads.value, greaterThan(0));

      Future<void> expectHeld() async {
        final reads = opened.reads.value;
        final dialog = tester.widget<AlertDialog>(find.byType(AlertDialog));
        await tester.pump(autoPingPowerPollInterval * 2);
        await tester.pump();
        expect(opened.reads.value, reads);
        expect(
          tester.widget<AlertDialog>(find.byType(AlertDialog)),
          same(dialog),
        );
      }

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      await expectHeld();
      opened.power.value = laptopBattery;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump();
      expect(opened.reads.value, greaterThan(1));
      expect(find.text(opened.l10n.autoPingPeriodNote), findsOneWidget);

      visual.setFocused(false);
      await tester.pump();
      await expectHeld();
      final beforeFocus = opened.reads.value;
      visual.setFocused(true);
      await tester.pump();
      expect(opened.reads.value, greaterThan(beforeFocus));

      visual.setVisible(false);
      await tester.pump();
      await expectHeld();
      final beforeShow = opened.reads.value;
      visual.setVisible(true);
      await tester.pump();
      expect(opened.reads.value, greaterThan(beforeShow));
      await close(tester, opened.container);
    },
  );

  for (final simple in [false, true]) {
    final core = simple ? 'Xray' : 'Mihomo';

    testWidgets('$core: phone keeps the battery warning and 30s question', (
      tester,
    ) async {
      final opened = await openDialog(
        tester,
        mobile: true,
        tv: false,
        power: laptopAc,
        simple: simple,
      );
      expect(find.text(opened.l10n.autoPingPeriodNote), findsOneWidget);
      expect(storedInterval(opened.container, simple: simple), 600);
      tester.widget<Slider>(find.byType(Slider)).onChanged!(1);
      await tester.pumpAndSettle();
      expect(find.text(opened.l10n.autoPingThirtyConfirm), findsOneWidget);
      await close(tester, opened.container);
    });

    testWidgets('$core: Android TV has no warning and no 30s question', (
      tester,
    ) async {
      final opened = await openDialog(
        tester,
        mobile: true,
        tv: true,
        power: laptopBattery,
        simple: simple,
      );
      expect(find.text(opened.l10n.autoPingPeriodNote), findsNothing);
      expect(storedInterval(opened.container, simple: simple), 120);
      tester.widget<Slider>(find.byType(Slider)).onChanged!(1);
      await tester.pumpAndSettle();
      expect(find.text(opened.l10n.autoPingThirtyConfirm), findsNothing);
      expect(storedInterval(opened.container, simple: simple), 30);
      await close(tester, opened.container);
    });

    testWidgets('$core: stationary desktop has no warning and no 30s question', (
      tester,
    ) async {
      final opened = await openDialog(
        tester,
        mobile: false,
        tv: false,
        power: acDesktop,
        simple: simple,
      );
      expect(find.text(opened.l10n.autoPingPeriodNote), findsNothing);
      expect(storedInterval(opened.container, simple: simple), 120);
      // Desktop Mihomo stops: 15 s is the first period, 30 s the second.
      tester.widget<Slider>(find.byType(Slider)).onChanged!(
        simple ? 1 : 2,
      );
      await tester.pumpAndSettle();
      expect(find.text(opened.l10n.autoPingThirtyConfirm), findsNothing);
      expect(storedInterval(opened.container, simple: simple), 30);
      await close(tester, opened.container);
    });

    testWidgets('$core: laptop on AC has no warning and no 30s question', (
      tester,
    ) async {
      final opened = await openDialog(
        tester,
        mobile: false,
        tv: false,
        power: laptopAc,
        simple: simple,
      );
      expect(find.text(opened.l10n.autoPingPeriodNote), findsNothing);
      tester.widget<Slider>(find.byType(Slider)).onChanged!(
        simple ? 1 : 2,
      );
      await tester.pumpAndSettle();
      expect(find.text(opened.l10n.autoPingThirtyConfirm), findsNothing);
      expect(storedInterval(opened.container, simple: simple), 30);
      await close(tester, opened.container);
    });

    testWidgets('$core: laptop on battery warns and asks at 30 s', (
      tester,
    ) async {
      final opened = await openDialog(
        tester,
        mobile: false,
        tv: false,
        power: laptopBattery,
        simple: simple,
      );
      expect(find.text(opened.l10n.autoPingPeriodNote), findsOneWidget);
      tester.widget<Slider>(find.byType(Slider)).onChanged!(
        simple ? 1 : 2,
      );
      await tester.pumpAndSettle();
      expect(find.text(opened.l10n.autoPingThirtyConfirm), findsOneWidget);
      await tester.tap(find.text(opened.l10n.autoPingThirtyCancel));
      await tester.pumpAndSettle();
      expect(storedInterval(opened.container, simple: simple), 120);

      tester.widget<Slider>(find.byType(Slider)).onChanged!(
        simple ? 1 : 2,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(opened.l10n.autoPingThirtyAccept));
      await tester.pumpAndSettle();
      expect(storedInterval(opened.container, simple: simple), 30);
      await close(tester, opened.container);
    });
  }

  testWidgets(
    'laptop unplugged and plugged back in while the dialog is open flips the warning',
    (tester) async {
      final opened = await openDialog(
        tester,
        mobile: false,
        tv: false,
        power: laptopAc,
      );
      expect(find.text(opened.l10n.autoPingPeriodNote), findsNothing);

      // Unplug: the next poll sees the battery and the warning appears.
      opened.power.value = laptopBattery;
      await tester.pump(autoPingPowerPollInterval);
      await tester.pumpAndSettle();
      expect(find.text(opened.l10n.autoPingPeriodNote), findsOneWidget);
      tester.widget<Slider>(find.byType(Slider)).onChanged!(2);
      await tester.pumpAndSettle();
      expect(find.text(opened.l10n.autoPingThirtyConfirm), findsOneWidget);
      await tester.tap(find.text(opened.l10n.autoPingThirtyCancel));
      await tester.pumpAndSettle();

      // Plug back in: the warning and the 30 s question are gone again.
      opened.power.value = laptopAc;
      await tester.pump(autoPingPowerPollInterval);
      await tester.pumpAndSettle();
      expect(find.text(opened.l10n.autoPingPeriodNote), findsNothing);
      tester.widget<Slider>(find.byType(Slider)).onChanged!(2);
      await tester.pumpAndSettle();
      expect(find.text(opened.l10n.autoPingThirtyConfirm), findsNothing);
      expect(
        storedInterval(opened.container, simple: false),
        30,
      );
      await close(tester, opened.container);
    },
  );

  testWidgets('Xray "Default" returns to the platform default: 120 s on TV', (
    tester,
  ) async {
    final opened = await openDialog(
      tester,
      mobile: true,
      tv: true,
      power: laptopBattery,
      simple: true,
    );
    expect(tester.widget<Slider>(find.byType(Slider)).value, 3.0);
    tester.widget<Slider>(find.byType(Slider)).onChanged!(7);
    await tester.pumpAndSettle();
    expect(storedInterval(opened.container, simple: true), 900);
    await tester.ensureVisible(find.text(opened.l10n.autoPingDefault));
    await tester.tap(find.text(opened.l10n.autoPingDefault));
    await tester.pumpAndSettle();
    expect(storedInterval(opened.container, simple: true), 120);
    await close(tester, opened.container);
  });

  testWidgets('Xray "Default" stays 600 s on an Android phone', (tester) async {
    final opened = await openDialog(
      tester,
      mobile: true,
      tv: false,
      power: laptopAc,
      simple: true,
    );
    expect(tester.widget<Slider>(find.byType(Slider)).value, 6.0);
    tester.widget<Slider>(find.byType(Slider)).onChanged!(2);
    await tester.pumpAndSettle();
    expect(storedInterval(opened.container, simple: true), 60);
    await tester.ensureVisible(find.text(opened.l10n.autoPingDefault));
    await tester.tap(find.text(opened.l10n.autoPingDefault));
    await tester.pumpAndSettle();
    expect(storedInterval(opened.container, simple: true), 600);
    await close(tester, opened.container);
  });
}
