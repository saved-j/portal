// The transport-layer "sent" signal: a request counts as sent only when the RPC frame has
// actually left for Core — after the transport has connected, before any result comes back.
// `onSent` must not fire on Future creation (the disconnected case), so the tour's first OK is
// never unlocked by a request that was never dispatched.
//
//   flutter test test/core/desktop/rpc_client_sent_test.dart

import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' show Locale;

import 'package:fl_clash/core/controller.dart';
import 'package:fl_clash/core/desktop/model.dart';
import 'package:fl_clash/core/desktop/rpc_client.dart';
import 'package:fl_clash/core/desktop/transport.dart';
import 'package:fl_clash/core/interface.dart';
import 'package:fl_clash/core/method.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/views/dashboard/portal_controls.dart'
    show forceMihomoUrlTest;
import 'package:fl_clash/views/tutorial/tutorial_bus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// A transport that stays disconnected until [connect] is called, and records every frame.
class _GatedTransport implements DesktopCoreTransport {
  final _events = StreamController<DesktopTransportEvent>.broadcast();
  final _frames = StreamController<Uint8List>.broadcast();
  final _connect = Completer<TransportConnected>();
  final sentFrames = <List<int>>[];

  @override
  String get address => 'gated';

  @override
  DesktopTransportState get state => DesktopTransportState.idle;

  @override
  Stream<DesktopTransportEvent> get events => _events.stream;

  @override
  Stream<Uint8List> get frames => _frames.stream;

  @override
  Future<void> open() async {}

  @override
  Future<TransportConnected> waitUntilConnected(Duration timeout) =>
      _connect.future;

  @override
  void send(List<int> frame) => sentFrames.add(frame);

  void connect() =>
      _connect.complete(const TransportConnected(pid: 1, generation: 1));

  @override
  Future<void> close() async {
    await _events.close();
    await _frames.close();
  }
}

/// A `CoreHandlerInterface` whose `invokeMethod` runs through the real [CoreRpcClient].
class _RpcCore extends CoreHandlerInterface {
  _RpcCore(this.client);

  final CoreRpcClient client;

  @override
  Future<T?> invokeMethod<T>({
    required CoreMethod method,
    Object? arguments,
    Duration? timeout,
    void Function()? onSent,
  }) {
    return client.invoke<T>(
      method: method,
      arguments: arguments,
      timeout: timeout,
      onSent: onSent,
    );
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
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async => AppLocalizations.load(const Locale('en')));

  setUp(() {
    TutorialBus.last.value = null;
  });

  test('CoreRpcClient fires onSent only when the transport actually sends', () async {
    final transport = _GatedTransport();
    final client = CoreRpcClient(transport);
    var sent = false;
    final pending = client.invoke<bool>(
      method: CoreMethod.forceNativeUrlTest,
      onSent: () => sent = true,
    );
    // The request never gets a response here; swallow the error `close()` will raise.
    unawaited(pending.then((_) {}, onError: (_) {}));
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(
      transport.sentFrames,
      isEmpty,
      reason: 'nothing is sent while disconnected',
    );
    expect(sent, isFalse, reason: 'no send, so no sent signal');

    transport.connect();
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(
      transport.sentFrames,
      isNotEmpty,
      reason: 'the frame is sent once connected',
    );
    expect(
      sent,
      isTrue,
      reason: 'the sent signal fires at the send, before any result',
    );

    await client.close();
  });

  test('forceMihomoUrlTest unlocks the OK only after the transport sends', () async {
    final transport = _GatedTransport();
    final client = CoreRpcClient(transport);
    final container = ProviderContainer(
      overrides: [
        coreHandlerProvider.overrideWithValue(
          CoreController.scoped(_RpcCore(client)),
        ),
      ],
    );
    addTearDown(container.dispose);
    container
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.rule));
    TutorialBus.last.value = null;
    final pending = forceMihomoUrlTest(container.read);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(
      TutorialBus.last.value,
      isNull,
      reason: 'disconnected: no send, no pingAllStarted',
    );

    transport.connect();
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(
      TutorialBus.last.value,
      TutorialEvent.pingAllStarted,
      reason: 'the request left, so the OK unlocks before any result',
    );

    await client.close();
    await pending;
  });
}
