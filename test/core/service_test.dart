import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fl_clash/core/desktop/lifecycle.dart';
import 'package:fl_clash/core/desktop/model.dart';
import 'package:fl_clash/core/desktop/rpc_client.dart';
import 'package:fl_clash/core/event.dart';
import 'package:fl_clash/core/method.dart';
import 'package:fl_clash/core/service.dart';
import 'package:mocktail/mocktail.dart';
import 'package:flutter_test/flutter_test.dart';

final class _MockLifecycle extends Mock
    implements DesktopCoreLifecycleController {}

final class _MockRpcClient extends Mock implements CoreRpcChannel {}

void main() {
  late _MockLifecycle lifecycle;
  late _MockRpcClient rpcClient;
  late StreamController<DesktopCoreFailure> crashes;
  late CoreService service;

  const result = CoreLifecycleResult(
    revision: 1,
    outcome: CoreLifecycleOutcome.applied,
  );

  setUp(() {
    lifecycle = _MockLifecycle();
    rpcClient = _MockRpcClient();
    crashes = StreamController<DesktopCoreFailure>.broadcast();
    when(() => lifecycle.crashEvents).thenAnswer((_) => crashes.stream);
    when(() => lifecycle.start()).thenAnswer((_) async => result);
    when(() => lifecycle.restart()).thenAnswer((_) async => result);
    when(() => lifecycle.stop()).thenAnswer((_) async => result);
    when(() => lifecycle.close()).thenAnswer((_) async => result);
    when(() => rpcClient.close()).thenAnswer((_) async {});
    service = CoreService.forTesting(
      lifecycle: lifecycle,
      rpcClient: rpcClient,
    );
  });

  tearDown(() async {
    await service.close();
    await crashes.close();
  });

  test(
    'delegates lifecycle commands without owning platform details',
    () async {
      expect(await service.start(), same(result));
      expect(await service.restart(), same(result));
      expect(await service.stop(), same(result));

      verify(() => lifecycle.start()).called(1);
      verify(() => lifecycle.restart()).called(1);
      verify(() => lifecycle.stop()).called(1);
    },
  );

  test('delegates Core method calls to the RPC channel', () async {
    when(
      () => rpcClient.invoke<bool>(
        method: CoreMethod.getIsInit,
        arguments: null,
        timeout: null,
      ),
    ).thenAnswer((_) async => true);

    expect(
      await service.invokeMethod<bool>(method: CoreMethod.getIsInit),
      isTrue,
    );
  });

  test('the core subscription request carries the device identity', () async {
    when(
      () => rpcClient.invoke<Map<String, dynamic>>(
        method: CoreMethod.fetchSubscription,
        arguments: any(named: 'arguments'),
        timeout: any(named: 'timeout'),
      ),
    ).thenAnswer(
      (_) async => {
        'body': base64Encode(utf8.encode('proxies: []')),
        'headers': <String, List<String>>{},
      },
    );
    await service.fetchSubscription(
      'https://example.invalid/sub',
      userAgent: 'mihomo/1.19.34',
      headers: const {'x-hwid': 'PortalDuo @ vivo v2454da'},
    );
    final payload =
        verify(
              () => rpcClient.invoke<Map<String, dynamic>>(
                method: CoreMethod.fetchSubscription,
                arguments: captureAny(named: 'arguments'),
                timeout: any(named: 'timeout'),
              ),
            ).captured.single
            as Map;
    expect(payload['userAgent'], 'mihomo/1.19.34');
    expect(
      payload['headers'],
      containsPair('x-hwid', 'PortalDuo @ vivo v2454da'),
    );
  });

  test('forwards lifecycle crash events once', () async {
    final listener = _CrashListener();
    coreEventManager.addListener(listener);

    crashes.add(
      const DesktopCoreFailure(
        code: 'unexpected_disconnect',
        phase: DesktopCorePhase.running,
        revision: 2,
      ),
    );
    await pumpEventQueue();

    expect(listener.messages, ['core done']);
    coreEventManager.removeListener(listener);
  });

  test('names a crash by the report the Core wrote', () async {
    final listener = _CrashListener();
    coreEventManager.addListener(listener);

    crashes.add(
      const DesktopCoreFailure(
        code: 'unexpected_disconnect',
        phase: DesktopCorePhase.running,
        revision: 2,
        cause: SocketException('Connection reset by peer'),
        crashHeadline: 'panic: runtime error: index out of range',
      ),
    );
    await pumpEventQueue();

    expect(listener.messages, ['panic: runtime error: index out of range']);
    coreEventManager.removeListener(listener);
  });

  test('close coalesces lifecycle and RPC cleanup', () async {
    final first = service.close();
    final second = service.close();

    expect(await first, same(result));
    expect(await second, same(result));
    verify(() => lifecycle.close()).called(1);
    verify(() => rpcClient.close()).called(1);
  });
}

final class _CrashListener with CoreEventListener {
  final List<String> messages = [];

  @override
  void onCrash(String message) {
    messages.add(message);
  }
}
