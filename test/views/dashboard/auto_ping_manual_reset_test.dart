import 'dart:async';

import 'package:fl_clash/core/xray_subscription.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/dashboard/portal_controls.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/test_app.dart';
import '../../helpers/test_profiles.dart';

const _servers = [
  XrayServerConfig(name: 'Node', protocol: 'socks', port: 1080, config: {}),
  XrayServerConfig(name: 'Other', protocol: 'socks', port: 1081, config: {}),
];

/// A completed manual ping is the new clock origin: the next automatic sweep
/// must wait one full interval after completion, not fire on the old deadline
/// and not count from the press itself.
void main() {
  Future<
    ({
      ProviderContainer container,
      Completer<void> manualRelease,
      List<int> intervalSweeps,
    })
  >
  mount(
    WidgetTester tester, {
    bool enabled = true,
    int? storedManualAtMillis,
  }) async {
    const profile = Profile(
      id: 1,
      type: ProfileType.url,
      url: 'https://example.invalid/sub',
      autoUpdateDuration: Duration.zero,
    );
    final manualRelease = Completer<void>();
    final intervalSweeps = <int>[];
    final container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(() => TestProfiles([profile])),
        xrayServersProvider.overrideWith((ref) async => _servers),
        xrayStartupSweepProvider.overrideWithValue((servers) async {}),
        xrayIntervalSweepProvider.overrideWithValue((servers) async {
          intervalSweeps.add(servers.length);
        }),
        xrayManualSweepProvider.overrideWithValue((servers, {onRequest}) async {
          await manualRelease.future;
        }),
        autoPingManualPingAtProvider.overrideWithValue(
          (core) async =>
              core == AutoPingCore.xray ? storedManualAtMillis : null,
        ),
        xrayObservatoryReaderProvider.overrideWithValue(
          () async => (ok: false, message: '', rows: ''),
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
    container.listen(appSettingProvider, (_, _) {});
    // Explicit stored interval: it must survive the platform defaults.
    container
        .read(appSettingProvider.notifier)
        .update((s) => s.copyWith(portalPingXrayInterval: 600));
    container.read(currentProfileIdProvider.notifier).value = 1;
    container.read(portalProfileSlotsProvider.notifier).restore((
      networkProfileId: 1,
      simpleProfileId: 1,
      simpleProfileFormat: SimplePortalFormat.xray,
      simpleProfileVariantId: null,
    ));
    container
        .read(patchClashConfigProvider.notifier)
        .update((s) => s.copyWith(mode: Mode.global));
    if (!enabled) {
      container
          .read(appSettingProvider.notifier)
          .update((s) => s.copyWith(portalPingXrayEnabled: false));
    }
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(
          locale: Locale('en'),
          child: Scaffold(body: PortalServerList(showFilterStrip: false)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(container.read(autoPingProvider).enabled, enabled);
    expect(container.read(autoPingProvider).interval.inSeconds, 600);
    return (
      container: container,
      manualRelease: manualRelease,
      intervalSweeps: intervalSweeps,
    );
  }

  testWidgets(
    'manual ping completing 20 s before due moves the next automatic run 600 s from completion',
    (tester) async {
      final opened = await mount(tester);
      final container = opened.container;
      final intervalSweeps = opened.intervalSweeps;

      // At t=570 s the port is still 30 s from its first automatic deadline.
      await tester.pump(const Duration(seconds: 570));
      expect(intervalSweeps, isEmpty);

      final manual = container.read(xrayBestAfterPingProvider)();
      await tester.pump();
      // Manual measurement runs from t=570 s to t=580 s: it completes 20 s
      // before the old deadline at t=600 s.
      await tester.pump(const Duration(seconds: 10));
      opened.manualRelease.complete();
      await manual;
      await tester.pump();
      await tester.pumpAndSettle();

      // The old deadline must not fire an immediate automatic follow-up.
      await tester.pump(const Duration(seconds: 20));
      await tester.pump();
      expect(intervalSweeps, isEmpty);

      // t=1175 s: a reset counted from the manual start (t=570) would already
      // have fired at t=1170 s; completion is at t=580 s, so it must not.
      await tester.pump(const Duration(seconds: 575));
      await tester.pump();
      expect(intervalSweeps, isEmpty);

      // t=1185 s: one full 600 s after manual completion at t=580 s.
      await tester.pump(const Duration(seconds: 10));
      await tester.pump();
      await tester.pump();
      expect(intervalSweeps, hasLength(1));

      await tester.pumpWidget(const SizedBox.shrink());
      expect(tester.takeException(), isNull);
      expect(container.read(autoPingProvider).enabled, isTrue);
    },
  );

  testWidgets(
    'a notification completion event resets the same single countdown from completion',
    (tester) async {
      final opened = await mount(tester);
      final container = opened.container;
      final auto = container.read(autoPingManualProvider.notifier);

      await tester.pump(const Duration(seconds: 570));
      auto.started(AutoPingCore.xray);
      await tester.pump(const Duration(seconds: 10));
      auto.completed(AutoPingCore.xray);
      await tester.pump();

      // Old due at t=600 s must not fire.
      await tester.pump(const Duration(seconds: 20));
      await tester.pump();
      expect(opened.intervalSweeps, isEmpty);
      // Start-based due at t=1170 s must not fire either.
      await tester.pump(const Duration(seconds: 575));
      await tester.pump();
      expect(opened.intervalSweeps, isEmpty);
      // Completion at t=580 s + 600 s.
      await tester.pump(const Duration(seconds: 10));
      await tester.pump();
      await tester.pump();
      expect(opened.intervalSweeps, hasLength(1));
      await tester.pumpWidget(const SizedBox.shrink());
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a headless notification completion stamp leaves only the remaining wait',
    (tester) async {
      final completedAt = DateTime.now().millisecondsSinceEpoch - 400000;
      final opened = await mount(tester, storedManualAtMillis: completedAt);
      // 400 s of the 600 s interval already elapsed at the completion stamp:
      // the next automatic run is 200 s away, not 600 s and not immediate.
      await tester.pump(const Duration(seconds: 190));
      await tester.pump();
      expect(opened.intervalSweeps, isEmpty);
      await tester.pump(const Duration(seconds: 10));
      await tester.pump();
      await tester.pump();
      expect(opened.intervalSweeps, hasLength(1));
      await tester.pumpWidget(const SizedBox.shrink());
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'manual ping with AUTO off keeps AUTO off and never starts a sweep',
    (tester) async {
      final opened = await mount(tester, enabled: false);
      final container = opened.container;
      final manual = container.read(xrayBestAfterPingProvider)();
      await tester.pump();
      opened.manualRelease.complete();
      await manual;
      await tester.pump();
      await tester.pumpAndSettle();

      await tester.pump(const Duration(minutes: 20));
      await tester.pump();
      expect(opened.intervalSweeps, isEmpty);
      expect(container.read(autoPingProvider).enabled, isFalse);
      expect(container.read(runTimeProvider), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      expect(tester.takeException(), isNull);
    },
  );
}
