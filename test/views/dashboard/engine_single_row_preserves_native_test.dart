import 'dart:ui' show Locale;

import 'package:fl_clash/core/controller.dart';
import 'package:fl_clash/core/desktop/model.dart';
import 'package:fl_clash/core/interface.dart';
import 'package:fl_clash/core/method.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/views/dashboard/portal_controls.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _WarmSetup extends SetupAction {
  final runningChanges = <bool>[];

  @override
  Future<bool> setRunning(bool running, {bool initialize = false}) async {
    runningChanges.add(running);
    return true;
  }
}

class _SingleNodeDelay extends ProxiesAction {
  final dartSweeps = <List<Proxy>>[];

  @override
  Future<void> delayTest(List<Proxy> proxies, [String? testUrl]) async {
    dartSweeps.add(proxies);
  }
}

class _NativeDelayCore extends CoreHandlerInterface {
  final calls = <CoreMethod>[];

  @override
  Future<T?> invokeMethod<T>({
    required CoreMethod method,
    Object? arguments,
    Duration? timeout,
    void Function()? onSent,
  }) async {
    calls.add(method);
    if (method == CoreMethod.asyncTestDelay) return null;
    throw StateError('Unexpected native method $method');
  }

  @override
  Future<CoreLifecycleResult> start() =>
      Future.error(StateError('unexpected start'));

  @override
  Future<CoreLifecycleResult> restart() =>
      Future.error(StateError('unexpected restart'));

  @override
  Future<CoreLifecycleResult> stop() =>
      Future.error(StateError('unexpected stop'));

  @override
  Future<CoreLifecycleResult> close() =>
      Future.error(StateError('unexpected close'));
}

class _AppliedGroup extends Groups {
  @override
  List<Group> build() => const [
    Group(
      name: 'Filter',
      type: GroupType.URLTest,
      all: [Proxy(name: 'node', type: 'ss')],
    ),
  ];
}

void main() {
  setUpAll(() async => AppLocalizations.load(const Locale('en')));
  late _NativeDelayCore core;

  ProviderContainer makeContainer() {
    core = _NativeDelayCore();
    final container = ProviderContainer(
      overrides: [
        coreHandlerProvider.overrideWithValue(CoreController.scoped(core)),
        currentProfileIdProvider.overrideWithBuild((_, _) => 1),
        groupsProvider.overrideWith(_AppliedGroup.new),
        setupActionProvider.overrideWith(_WarmSetup.new),
        proxiesActionProvider.overrideWith(_SingleNodeDelay.new),
      ],
    );
    addTearDown(container.dispose);
    container
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.rule));
    return container;
  }

  test(
    'one row asks the core directly, without a Dart measurement sweep',
    () async {
      final container = makeContainer();

      await testDelayWithEngine(container.read, [
        const Proxy(name: 'node', type: 'ss'),
      ], force: true);

      expect(core.calls, [CoreMethod.asyncTestDelay]);
      expect(
        (container.read(proxiesActionProvider.notifier) as _SingleNodeDelay)
            .dartSweeps,
        isEmpty,
      );
      expect(
        (container.read(setupActionProvider.notifier) as _WarmSetup)
            .runningChanges,
        isEmpty,
      );
    },
  );

  test('a missing single-node reply does not become a failed node', () async {
    final container = makeContainer();

    await testDelayWithEngine(container.read, [
      const Proxy(name: 'node', type: 'ss'),
    ], force: true);

    expect(
      container.read(engineDelayProvider.notifier).historyOf('node'),
      isEmpty,
    );
  });
}
