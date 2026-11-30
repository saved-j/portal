import 'dart:async';
import 'dart:ui' show Locale;

import 'package:fl_clash/core/controller.dart';
import 'package:fl_clash/core/desktop/model.dart';
import 'package:fl_clash/core/interface.dart';
import 'package:fl_clash/core/method.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/views/dashboard/portal_controls.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _NativeCheckCore extends CoreHandlerInterface {
  _NativeCheckCore({this.reply = true, this.hold = false});

  final bool? reply;
  final bool hold;
  final calls = <CoreMethod>[];
  final pending = <Completer<bool>>[];

  @override
  Future<T?> invokeMethod<T>({
    required CoreMethod method,
    Object? arguments,
    Duration? timeout,
    void Function()? onSent,
  }) async {
    calls.add(method);
    if (method == CoreMethod.forceNativeUrlTest) {
      onSent?.call();
      if (hold) {
        final response = Completer<bool>();
        pending.add(response);
        return await response.future as T?;
      }
      return reply as T?;
    }
    throw StateError('The dashboard must not call $method to measure nodes');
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

void main() {
  setUpAll(() async => AppLocalizations.load(const Locale('en')));

  test(
    'the Mihomo bolt requests one native URLTest without a node sweep',
    () async {
      final core = _NativeCheckCore();
      final container = ProviderContainer(
        overrides: [
          coreHandlerProvider.overrideWithValue(CoreController.scoped(core)),
        ],
      );
      addTearDown(container.dispose);
      container
          .read(patchClashConfigProvider.notifier)
          .update((state) => state.copyWith(mode: Mode.rule));

      await forceMihomoUrlTest(container.read);

      expect(core.calls, [CoreMethod.forceNativeUrlTest]);
      expect(container.read(delayRunMessageProvider), isEmpty);
    },
  );

  test(
    'a missing native acknowledgement shows an error, not a fake delay',
    () async {
      final core = _NativeCheckCore(reply: null);
      final container = ProviderContainer(
        overrides: [
          coreHandlerProvider.overrideWithValue(CoreController.scoped(core)),
        ],
      );
      addTearDown(container.dispose);
      container
          .read(patchClashConfigProvider.notifier)
          .update((state) => state.copyWith(mode: Mode.rule));

      await forceMihomoUrlTest(container.read);

      expect(core.calls, [CoreMethod.forceNativeUrlTest]);
      expect(container.read(delayRunMessageProvider), isNotEmpty);
      expect(
        container.read(engineDelayProvider.notifier).historyOf('node'),
        isEmpty,
      );
    },
  );

  test(
    'queued native bolt requests keep progress until the last reply',
    () async {
      final core = _NativeCheckCore(hold: true);
      final container = ProviderContainer(
        overrides: [
          coreHandlerProvider.overrideWithValue(CoreController.scoped(core)),
        ],
      );
      addTearDown(container.dispose);
      container
          .read(patchClashConfigProvider.notifier)
          .update((state) => state.copyWith(mode: Mode.rule));

      final first = forceMihomoUrlTest(container.read);
      final second = forceMihomoUrlTest(container.read);
      expect(core.pending, hasLength(2));
      expect(container.read(nativeForceCountProvider), 2);

      core.pending[0].complete(true);
      await first;
      expect(container.read(nativeForceCountProvider), 1);

      core.pending[1].complete(true);
      await second;
      expect(container.read(nativeForceCountProvider), 0);
      expect(core.calls, [
        CoreMethod.forceNativeUrlTest,
        CoreMethod.forceNativeUrlTest,
      ]);
    },
  );
}
