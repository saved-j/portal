import 'dart:async';

import 'package:fl_clash/common/system.dart';
import 'package:fl_clash/core/controller.dart';
import 'package:fl_clash/core/interface.dart';
import 'package:fl_clash/plugins/portal_runtime.dart';
import 'package:flutter/services.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/action.dart';
import 'package:fl_clash/providers/app.dart';
import 'package:fl_clash/providers/config.dart';
import 'package:fl_clash/providers/core.dart';
import 'package:fl_clash/providers/database.dart';
import 'package:fl_clash/providers/state.dart';
import 'package:fl_clash/state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:riverpod/riverpod.dart';

import '../helpers/test_profiles.dart';

class MockCoreHandlerInterface extends Mock implements CoreHandlerInterface {}

const runningVersion = '0.8.96';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MockCoreHandlerInterface core;

  setUpAll(() {
    core = MockCoreHandlerInterface();
    globalState.packageInfo = PackageInfo(
      appName: 'FlClash',
      packageName: 'com.follow.clashx',
      version: runningVersion,
      buildNumber: '1',
    );
  });

  setUp(() => reset(core));

  ProviderContainer buildContainer() {
    final container = ProviderContainer(
      overrides: [
        coreHandlerProvider.overrideWithValue(CoreController.scoped(core)),
        profilesProvider.overrideWith(TestProfiles.new),
      ],
    );
    // The app UI keeps these alive; the harness must too, or addTraffic/value
    // writes are dropped once the auto-dispose notifier is unmounted.
    container.listen(trafficsProvider, (_, _) {});
    container.listen(totalTrafficProvider, (_, _) {});
    // These tests drive the mocked core traffic path; on a desktop host the
    // global mode would route through DesktopXrayChild and skip the mock.
    container
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.rule));
    addTearDown(container.dispose);
    return container;
  }

  group('CommonAction.updateMode', () {
    test('advances through every mode and wraps back to the first', () {
      final container = buildContainer();
      final action = container.read(commonActionProvider.notifier);
      final modes = container.read(availableModesProvider);
      container
          .read(patchClashConfigProvider.notifier)
          .update((state) => state.copyWith(mode: modes.first));

      final seen = <Mode>[container.read(patchClashConfigProvider).mode];
      for (var i = 0; i < modes.length; i++) {
        action.updateMode();
        seen.add(container.read(patchClashConfigProvider).mode);
      }

      expect(seen.sublist(0, modes.length), modes);
      expect(seen.last, modes.first, reason: 'wraps after the last mode');
    });

    test('takes the mode over from a subscription that sets it', () {
      final container = buildContainer();
      container.listen(appSettingProvider, (_, _) {});
      container.listen(managedClashKeysProvider, (_, _) {});
      container.read(managedClashKeysProvider.notifier).set({'clash.mode'});

      container.read(commonActionProvider.notifier).updateMode();

      expect(container.read(appSettingProvider).ownedSettings, {'clash.mode'});
    });
  });

  group('CommonAction.updateSpeedStatistics', () {
    test('toggles the tray title flag both ways', () {
      final container = buildContainer();
      final action = container.read(commonActionProvider.notifier);
      final initial = container.read(appSettingProvider).showTrayTitle;

      action.updateSpeedStatistics();
      expect(container.read(appSettingProvider).showTrayTitle, !initial);

      action.updateSpeedStatistics();
      expect(container.read(appSettingProvider).showTrayTitle, initial);
    });
  });

  group('CommonAction.updateTraffic', () {
    test('records the sampled traffic and the running total', () async {
      final container = buildContainer();
      container
          .read(appSettingProvider.notifier)
          .update((state) => state.copyWith(onlyStatisticsProxy: true));
      when(
        () => core.getTraffic(true),
      ).thenAnswer((_) async => const Traffic(up: 10, down: 20));
      when(
        () => core.getTotalTraffic(true),
      ).thenAnswer((_) async => const Traffic(up: 100, down: 200));

      await container.read(commonActionProvider.notifier).updateTraffic();

      expect(container.read(trafficsProvider).list.last.up, 10);
      expect(container.read(trafficsProvider).list.last.down, 20);
      expect(
        container.read(totalTrafficProvider),
        const Traffic(up: 100, down: 200),
      );
      verify(() => core.getTraffic(true)).called(1);
      verify(() => core.getTotalTraffic(true)).called(1);
    });

    test('swallows a core failure and leaves the total untouched', () async {
      final container = buildContainer();
      final before = container.read(totalTrafficProvider);
      when(() => core.getTraffic(any())).thenThrow(StateError('core down'));

      await expectLater(
        container.read(commonActionProvider.notifier).updateTraffic(),
        completes,
      );
      expect(container.read(totalTrafficProvider), before);
    });

    test('does not record a total when only the total call fails', () async {
      final container = buildContainer();
      final before = container.read(totalTrafficProvider);
      when(
        () => core.getTraffic(any()),
      ).thenAnswer((_) async => const Traffic(up: 1, down: 2));
      when(() => core.getTotalTraffic(any())).thenThrow(StateError('boom'));

      await container.read(commonActionProvider.notifier).updateTraffic();

      expect(container.read(trafficsProvider).list.last.up, 1);
      expect(container.read(totalTrafficProvider), before);
    });

    test('a late desktop Xray poll cannot overwrite the new mode', () async {
      final container = buildContainer();
      final config = container.read(patchClashConfigProvider.notifier);
      config.update((state) => state.copyWith(mode: Mode.global));
      final pending = container
          .read(commonActionProvider.notifier)
          .updateTraffic();
      config.update((state) => state.copyWith(mode: Mode.rule));
      const current = Traffic(up: 50, down: 100);
      container.read(totalTrafficProvider.notifier).value = current;
      await pending;
      expect(container.read(totalTrafficProvider), current);
      expect(container.read(trafficsProvider).list, isEmpty);
    });

    test('Android Xray samples tunnel totals without calling Mihomo', () async {
      system.setAndroidForTesting(true);
      final previous = PortalRuntime.instance.status.value;
      PortalRuntime.instance.status.value = const PortalRuntimeStatus(
        generation: 7,
        fdEpoch: 11,
        phase: 'Active',
        owner: PortalOwner.xray,
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const channel = MethodChannel('com.follow.clashx/portal');
      var calls = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'traffic');
        calls++;
        return {
          'ok': true,
          'generation': 7,
          'fdEpoch': 11,
          'up': calls == 1 ? 100 : 600,
          'down': calls == 1 ? 200 : 1200,
        };
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(channel, null);
        PortalRuntime.instance.status.value = previous;
        system.setAndroidForTesting(null);
      });
      final container = buildContainer();
      final action = container.read(commonActionProvider.notifier);
      await action.updateTraffic();
      expect(
        container.read(totalTrafficProvider),
        const Traffic(up: 100, down: 200),
      );
      expect(container.read(trafficsProvider).list.last, const Traffic());
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await action.updateTraffic();
      expect(
        container.read(totalTrafficProvider),
        const Traffic(up: 600, down: 1200),
      );
      expect(container.read(trafficsProvider).list.last.down, greaterThan(0));
      verifyNever(() => core.getTraffic(any()));
      verifyNever(() => core.getTotalTraffic(any()));
    });

    test(
      'Android Xray rejects a sample from the previous generation',
      () async {
        system.setAndroidForTesting(true);
        final previous = PortalRuntime.instance.status.value;
        PortalRuntime.instance.status.value = const PortalRuntimeStatus(
          generation: 8,
          fdEpoch: 12,
          phase: 'Active',
          owner: PortalOwner.xray,
        );
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        const channel = MethodChannel('com.follow.clashx/portal');
        messenger.setMockMethodCallHandler(
          channel,
          (call) async => {
            'ok': true,
            'generation': 7,
            'fdEpoch': 12,
            'up': 9000,
            'down': 9000,
          },
        );
        addTearDown(() {
          messenger.setMockMethodCallHandler(channel, null);
          PortalRuntime.instance.status.value = previous;
          system.setAndroidForTesting(null);
        });
        final container = buildContainer();
        await container.read(commonActionProvider.notifier).updateTraffic();
        expect(container.read(totalTrafficProvider), const Traffic());
        expect(container.read(trafficsProvider).list, isEmpty);
        verifyNever(() => core.getTraffic(any()));
      },
    );

    test('Android Xray drops a reply after ownership changes', () async {
      system.setAndroidForTesting(true);
      final previous = PortalRuntime.instance.status.value;
      PortalRuntime.instance.status.value = const PortalRuntimeStatus(
        generation: 18,
        fdEpoch: 5,
        phase: 'Active',
        owner: PortalOwner.xray,
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const channel = MethodChannel('com.follow.clashx/portal');
      final answer = Completer<Map<String, Object>>();
      messenger.setMockMethodCallHandler(channel, (_) => answer.future);
      addTearDown(() {
        messenger.setMockMethodCallHandler(channel, null);
        PortalRuntime.instance.status.value = previous;
        system.setAndroidForTesting(null);
      });
      final container = buildContainer();
      final updating = container
          .read(commonActionProvider.notifier)
          .updateTraffic();
      PortalRuntime.instance.status.value = const PortalRuntimeStatus(
        generation: 19,
        fdEpoch: 5,
        phase: 'Active',
        owner: PortalOwner.xray,
      );
      answer.complete({
        'ok': true,
        'generation': 18,
        'fdEpoch': 5,
        'up': 900,
        'down': 1000,
      });
      await updating;
      expect(container.read(totalTrafficProvider), const Traffic());
      expect(container.read(trafficsProvider).list, isEmpty);
    });

    test(
      'Android Xray keeps the native session total across a child pick',
      () async {
        system.setAndroidForTesting(true);
        final previous = PortalRuntime.instance.status.value;
        PortalRuntime.instance.status.value = const PortalRuntimeStatus(
          generation: 14,
          fdEpoch: 5,
          phase: 'Active',
          owner: PortalOwner.xray,
        );
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        const channel = MethodChannel('com.follow.clashx/portal');
        messenger.setMockMethodCallHandler(channel, (_) async {
          final status = PortalRuntime.instance.status.value;
          return {
            'ok': true,
            'generation': status.generation,
            'fdEpoch': status.fdEpoch,
            'up': status.fdEpoch == 6
                ? 50
                : status.generation == 14
                ? 1000
                : 1400,
            'down': status.fdEpoch == 6
                ? 70
                : status.generation == 14
                ? 2000
                : 2600,
          };
        });
        addTearDown(() {
          messenger.setMockMethodCallHandler(channel, null);
          PortalRuntime.instance.status.value = previous;
          system.setAndroidForTesting(null);
        });
        final container = buildContainer();
        final action = container.read(commonActionProvider.notifier);
        await action.updateTraffic();
        PortalRuntime.instance.status.value = const PortalRuntimeStatus(
          generation: 15,
          fdEpoch: 5,
          phase: 'Active',
          owner: PortalOwner.xray,
        );
        await action.updateTraffic();
        expect(
          container.read(totalTrafficProvider),
          const Traffic(up: 1400, down: 2600),
        );
        expect(container.read(trafficsProvider).list.last, const Traffic());
        PortalRuntime.instance.status.value = const PortalRuntimeStatus(
          generation: 16,
          fdEpoch: 6,
          phase: 'Active',
          owner: PortalOwner.xray,
        );
        await action.updateTraffic();
        expect(
          container.read(totalTrafficProvider),
          const Traffic(up: 50, down: 70),
        );
        expect(container.read(trafficsProvider).list.last, const Traffic());
      },
    );

    test('Android Mihomo owner still reads the engine counters', () async {
      system.setAndroidForTesting(true);
      final previous = PortalRuntime.instance.status.value;
      PortalRuntime.instance.status.value = const PortalRuntimeStatus(
        generation: 9,
        fdEpoch: 4,
        phase: 'Active',
        owner: PortalOwner.mihomo,
      );
      addTearDown(() {
        PortalRuntime.instance.status.value = previous;
        system.setAndroidForTesting(null);
      });
      final container = buildContainer();
      when(
        () => core.getTraffic(false),
      ).thenAnswer((_) async => const Traffic(up: 2, down: 3));
      when(
        () => core.getTotalTraffic(false),
      ).thenAnswer((_) async => const Traffic(up: 20, down: 30));
      await container.read(commonActionProvider.notifier).updateTraffic();
      expect(
        container.read(totalTrafficProvider),
        const Traffic(up: 20, down: 30),
      );
      verify(() => core.getTraffic(false)).called(1);
      verify(() => core.getTotalTraffic(false)).called(1);
    });

    test(
      'drops concurrent in-flight updates while one is in progress',
      () async {
        final container = buildContainer();
        final completer = Completer<Traffic>();
        when(() => core.getTraffic(any())).thenAnswer((_) => completer.future);
        when(
          () => core.getTotalTraffic(any()),
        ).thenAnswer((_) => completer.future);

        final first = container
            .read(commonActionProvider.notifier)
            .updateTraffic();
        final second = container
            .read(commonActionProvider.notifier)
            .updateTraffic();

        await expectLater(second, completes);
        completer.complete(const Traffic(up: 5, down: 10));
        await first;

        verify(() => core.getTraffic(any())).called(1);
        verify(() => core.getTotalTraffic(any())).called(1);
      },
    );
  });

  group('CommonAction.autoCheckUpdate', () {
    test('returns without a network call when the setting is off', () async {
      final container = buildContainer();
      container
          .read(appSettingProvider.notifier)
          .update((state) => state.copyWith(autoCheckUpdate: false));

      await expectLater(
        container.read(commonActionProvider.notifier).autoCheckUpdate(),
        completion(isFalse),
      );
    });
  });
}
