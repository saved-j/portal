import 'package:fl_clash/core/desktop/model.dart';
import 'package:fl_clash/core/interface.dart';
import 'package:fl_clash/core/method.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:test/test.dart';

class _SilentCore extends CoreHandlerInterface {
  final invoked = <CoreMethod>[];
  final sentArguments = <Object?>[];

  @override
  Future<T?> invokeMethod<T>({
    required CoreMethod method,
    Object? arguments,
    Duration? timeout,
    void Function()? onSent,
  }) async {
    invoked.add(method);
    sentArguments.add(arguments);
    return null;
  }

  @override
  Future<CoreLifecycleResult> start() async => _unused;

  @override
  Future<CoreLifecycleResult> restart() async => _unused;

  @override
  Future<CoreLifecycleResult> stop() async => _unused;

  @override
  Future<CoreLifecycleResult> close() async => _unused;
}

const _unused = CoreLifecycleResult(
  revision: 0,
  outcome: CoreLifecycleOutcome.applied,
);

const _setupParams = SetupParams(selectedMap: {}, testUrl: 'http://x.com');

const _updateParams = UpdateParams(
  tun: Tun(),
  mixedPort: 7890,
  allowLan: true,
  findProcessMode: FindProcessMode.off,
  mode: Mode.rule,
  logLevel: LogLevel.info,
  ipv6: false,
  tcpConcurrent: false,
  externalController: '',
  unifiedDelay: false,
);

void main() {
  late _SilentCore core;

  setUp(() => core = _SilentCore());

  final cases = <String, Future<String> Function()>{
    'setupConfig': () => core.setupConfig(_setupParams),
    'updateConfig': () => core.updateConfig(_updateParams),
    'validateConfig': () => core.validateConfig('/tmp/config.yaml'),
    'updateGeoData': () => core.updateGeoData('geoip'),
    'updateExternalProvider': () => core.updateExternalProvider('provider'),
    'sideLoadExternalProvider': () => core.sideLoadExternalProvider(
      providerName: 'p',
      path: '/p.yaml',
      type: 'Proxy',
      data: 'd',
    ),
    'clearEffect': () => core.clearEffect(1),
  };

  group('an unanswered call is not reported as an applied change', () {
    cases.forEach((name, invoke) {
      test('$name surfaces the silence instead of an empty message', () {
        expect(
          invoke(),
          throwsA(
            isA<CoreMethodException>().having(
              (error) => error.code,
              'code',
              'no_response',
            ),
          ),
        );
      });
    });
  });

  test('an unanswered changeProxy is not reported as applied', () {
    expect(
      core.changeProxy(const ChangeProxyParams(groupName: 'G', proxyName: 'P')),
      throwsA(
        isA<CoreMethodException>().having(
          (error) => error.code,
          'code',
          'no_response',
        ),
      ),
    );
  });

  test(
    'a missing reply to a native URLTest is an error, not a timeout result',
    () {
      expect(
        core.forceNativeUrlTest(),
        throwsA(
          isA<CoreMethodException>().having(
            (error) => error.code,
            'code',
            'no_response',
          ),
        ),
      );
      expect(core.invoked, [CoreMethod.forceNativeUrlTest]);
    },
  );

  test('a scoped native URLTest names its group and is not a silent success', () {
    expect(
      core.forceNativeUrlTestGroup('Auto'),
      throwsA(
        isA<CoreMethodException>().having(
          (error) => error.code,
          'code',
          'no_response',
        ),
      ),
    );
    expect(core.invoked, [CoreMethod.forceNativeUrlTest]);
    expect(core.sentArguments, [
      {'group-name': 'Auto'},
    ]);
  });

  test('a scoped native URLTest answer is typed, malformed results are rejected', () {
    final ok = ForceNativeUrlTestGroupResult.fromJson({
      'measured': true,
      'repicked': true,
      'from': 'node-a',
      'to': 'node-b',
    });
    expect(ok.measured, isTrue);
    expect(ok.repicked, isTrue);
    expect(ok.from, 'node-a');
    expect(ok.to, 'node-b');

    // A measured=false answer is parseable but is a no-new-reading failure the
    // caller must surface, never a success.
    final unmeasured = ForceNativeUrlTestGroupResult.fromJson(
      const <String, dynamic>{'measured': false, 'repicked': false},
    );
    expect(unmeasured.measured, isFalse);
    expect(unmeasured.repicked, isFalse);

    // A missing or non-boolean measured/repicked flag is a malformed answer,
    // never a silent success.
    for (final malformed in const [
      <String, dynamic>{}, // neither flag
      <String, dynamic>{'repicked': true}, // missing measured
      <String, dynamic>{'measured': true}, // missing repicked
      <String, dynamic>{'measured': 'yes', 'repicked': true}, // wrong measured
      <String, dynamic>{'measured': true, 'repicked': 'yes'}, // wrong repicked
    ]) {
      expect(
        () => ForceNativeUrlTestGroupResult.fromJson(malformed),
        throwsA(isA<FormatException>()),
      );
    }
  });

  test('a pinned scoped URLTest answer measures without re-picking, never errors', () async {
    // Measured=true, Repicked=false is the pinned group's honest answer: the
    // members were re-measured but the owner's pin was preserved. The interface
    // must surface it as a plain result (no no_new_reading error, no changeProxy
    // on the shade path) instead of treating "unchanged" as a failure.
    final core = _AnsweringValueCore(<String, dynamic>{
      'measured': true,
      'repicked': false,
      'from': 'node-a',
      'to': 'node-a',
    });
    final result = await core.forceNativeUrlTestGroup('Auto');
    expect(result.measured, isTrue);
    expect(result.repicked, isFalse);
    expect(result.from, 'node-a');
    expect(result.to, 'node-a');
    expect(core.invoked, [CoreMethod.forceNativeUrlTest]);
    expect(core.sentArguments, [
      {'group-name': 'Auto'},
    ]);
  });

  test('an answered call still returns the core message verbatim', () async {
    final core = _AnsweringCore('nameserver is empty');
    expect(await core.setupConfig(_setupParams), 'nameserver is empty');
    expect(
      await core.validateConfig('/tmp/config.yaml'),
      'nameserver is empty',
    );
  });

  test('an empty answer still reads as success', () async {
    final core = _AnsweringCore('');
    expect(await core.setupConfig(_setupParams), isEmpty);
  });

  test('calls that legitimately degrade are left alone', () async {
    expect(await core.isInit, isFalse);
    expect(await core.forceGc(), isFalse);
    expect(await core.getMemoryStats(), isNull);
    expect(await core.getExternalProviders(), isEmpty);
    expect(await core.getExternalProvider('p'), isNull);
    expect(await core.watchRoute(true), isNull);
  });

  test('calls nobody waits on absorb a Core that is gone', () async {
    final core = _DisconnectedCore();

    await core.resetTraffic();
    await core.startLog();
    await core.stopLog();

    expect(core.invoked, [
      CoreMethod.resetTraffic,
      CoreMethod.startLog,
      CoreMethod.stopLog,
    ]);
  });
}

class _DisconnectedCore extends _SilentCore {
  @override
  Future<T?> invokeMethod<T>({
    required CoreMethod method,
    Object? arguments,
    Duration? timeout,
    void Function()? onSent,
  }) async {
    invoked.add(method);
    throw const CoreMethodException(
      code: 'transport_disconnected',
      message: 'Core RPC client is closed',
    );
  }
}

class _AnsweringCore extends _SilentCore {
  _AnsweringCore(this.message);

  final String message;

  @override
  Future<T?> invokeMethod<T>({
    required CoreMethod method,
    Object? arguments,
    Duration? timeout,
    void Function()? onSent,
  }) async {
    return message as T;
  }
}

class _AnsweringValueCore extends _SilentCore {
  _AnsweringValueCore(this.value);

  final Object? value;

  @override
  Future<T?> invokeMethod<T>({
    required CoreMethod method,
    Object? arguments,
    Duration? timeout,
    void Function()? onSent,
  }) async {
    invoked.add(method);
    sentArguments.add(arguments);
    return value as T?;
  }
}
