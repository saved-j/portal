import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:fl_clash/common/common.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/android_device_info.dart';

const _channel = MethodChannel('dev.fluttercommunity.plus/device_info');

/// Remnawave validates `x-hwid` with this expression.
final _panelHwid = RegExp(r'^[a-zA-Z0-9=-]{10,64}$');

const _macInfo = {
  'computerName': 'Studio',
  'hostName': 'studio.local',
  'arch': 'arm64',
  'model': 'Mac14,13',
  'modelName': 'Mac Studio',
  'kernelVersion': 'Darwin 27.0.0',
  'osRelease': '26.0.1',
  'majorVersion': 26,
  'minorVersion': 0,
  'patchVersion': 1,
  'activeCPUs': 12,
  'memorySize': 68719476736,
  'cpuFrequency': 0,
  'systemGUID': '0F1E2D3C-4B5A-6978-8796-A5B4C3D2E1F0',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  void answerDeviceInfo(
    WidgetTester tester,
    Future<Map<String, Object?>> Function() answer,
  ) {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      _channel,
      (call) async => call.method == 'getDeviceInfo' ? await answer() : null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        _channel,
        null,
      ),
    );
  }

  test('the compact id is 16 upper-case hex digits of the SHA-256', () {
    expect(compactHwid('machine'), matches(RegExp(r'^[0-9A-F]{16}$')));
    expect(compactHwid('machine'), compactHwid('machine'));
    expect(compactHwid('machine'), isNot(compactHwid('other')));
    expect(
      compactHwid('0F1E2D3C-4B5A-6978-8796-A5B4C3D2E1F0'),
      compactHwid('0F1E2D3C-4B5A-6978-8796-A5B4C3D2E1F0'),
    );
  });

  test('a Windows machine keeps the id FlClashX 0.4 sent for it', () {
    expect(
      compactHwid(windowsHwidSource('4C4C4544-0035-3010-8052-B4C04F4E3732')),
      'F9A4CB257CB6EA43',
    );
  });

  testWidgets(
    'macOS sends the hashed system GUID with the OS, version and model',
    (tester) async {
      answerDeviceInfo(tester, () async => _macInfo);

      final headers = await DeviceIdentity().headers();

      expect(headers, {
        hwidHeader: compactHwid('0F1E2D3C-4B5A-6978-8796-A5B4C3D2E1F0'),
        deviceOsHeader: 'macOS',
        deviceOsVersionHeader: '26.0.1',
        deviceModelHeader: 'Mac14,13',
      });
    },
    skip: !Platform.isMacOS,
  );

  testWidgets('the id is resolved once and then remembered', (tester) async {
    var asked = 0;
    answerDeviceInfo(tester, () async {
      asked++;
      return _macInfo;
    });
    final identity = DeviceIdentity();

    final first = await identity.headers();
    final second = await identity.headers();

    expect(second, first);
    expect(asked, 1);
  }, skip: !Platform.isMacOS);

  testWidgets('a platform without the plugin sends no device headers', (
    tester,
  ) async {
    answerDeviceInfo(tester, () async => throw MissingPluginException());

    expect(await DeviceIdentity().headers(), isEmpty);
  });

  group('Android HWID', () {
    const rawAndroidId = 'a1b2c3d4e5f60718';
    const fallbackId = 'motorola-xt2071-qcom-TP1A.220624.014';

    setUp(() => SharedPreferences.setMockInitialValues({}));

    DeviceInfoPlugin androidPlugin() => DeviceInfoPlugin.setMockInitialValues(
      androidDeviceInfo: fakeAndroidDeviceInfo(),
    );

    List<String> captureLogs() {
      final logs = <String>[];
      final original = debugPrint;
      debugPrint = (message, {wrapWidth}) {
        if (message != null) logs.add(message);
      };
      addTearDown(() => debugPrint = original);
      return logs;
    }

    testWidgets(
      'sends the raw Android ID and the exact manufacturer and model',
      (tester) async {
        final identity = DeviceIdentity.forAndroid(
          plugin: androidPlugin(),
          androidId: () async => rawAndroidId,
        );

        final headers = await identity.headers();

        expect(headers, {
          hwidHeader: rawAndroidId,
          deviceOsHeader: 'Android',
          deviceOsVersionHeader: '11',
          deviceModelHeader: 'motorola XT2071-4',
        });
        expect(headers[hwidHeader], matches(_panelHwid));
      },
    );

    test('the panel expression rejects the old Portal Duo label', () {
      expect('PortalDuo @ vivo v2454da', isNot(matches(_panelHwid)));
      expect(rawAndroidId, matches(_panelHwid));
    });

    test('the model header is manufacturer and model exactly', () {
      expect(androidModel(fakeAndroidDeviceInfo()), 'motorola XT2071-4');
      expect(
        androidModel(
          fakeAndroidDeviceInfo(manufacturer: 'vivo', model: 'V2454DA'),
        ),
        'vivo V2454DA',
      );
    });

    test('the raw Android ID persists and is reused across instances', () async {
      var asked = 0;
      DeviceIdentity identity() => DeviceIdentity.forAndroid(
        plugin: androidPlugin(),
        androidId: () async {
          asked++;
          return rawAndroidId;
        },
      );

      final first = await identity().headers();
      final second = await identity().headers();

      expect(first[hwidHeader], rawAndroidId);
      expect(second, first);
      expect(asked, 1);
      final stored = await SharedPreferences.getInstance();
      expect(stored.getString(hwidStorageKey), rawAndroidId);
    });

    test('an already stored HWID is reused without asking Android', () async {
      SharedPreferences.setMockInitialValues({
        hwidStorageKey: 'STOREDHWID000001',
      });
      var asked = 0;

      final headers = await DeviceIdentity.forAndroid(
        plugin: androidPlugin(),
        androidId: () async {
          asked++;
          return rawAndroidId;
        },
      ).headers();

      expect(headers[hwidHeader], 'STOREDHWID000001');
      expect(asked, 0);
      final stored = await SharedPreferences.getInstance();
      expect(stored.getString(hwidStorageKey), 'STOREDHWID000001');
    });

    for (final missing in <String?>[null, '']) {
      test('without an Android ID ($missing) sends the raw device signature',
          () async {
        final headers = await DeviceIdentity.forAndroid(
          plugin: androidPlugin(),
          androidId: () async => missing,
        ).headers();

        expect(headers[hwidHeader], fallbackId);
        // Upstream's fallback carries the build id with dots, which the panel
        // expression rejects; it is documented, not repaired with a hash.
        expect(fallbackId, isNot(matches(_panelHwid)));
        final stored = await SharedPreferences.getInstance();
        expect(stored.getString(hwidStorageKey), fallbackId);
      });
    }

    test('a failing Android ID lookup falls back and logs no id values',
        () async {
      final logs = captureLogs();

      final headers = await DeviceIdentity.forAndroid(
        plugin: androidPlugin(),
        androidId: () async => throw StateError(rawAndroidId),
      ).headers();

      expect(headers[hwidHeader], fallbackId);
      expect(logs, isNotEmpty);
      for (final line in logs) {
        expect(line, isNot(contains(rawAndroidId)));
        expect(line, isNot(contains(fallbackId)));
      }
    });

    test('a failing HWID store sends no header and logs no id values',
        () async {
      final logs = captureLogs();

      final headers = await DeviceIdentity.forAndroid(
        plugin: androidPlugin(),
        androidId: () async => rawAndroidId,
        readStoredHwid: () async => throw StateError(rawAndroidId),
      ).headers();

      expect(headers[hwidHeader], isNull);
      expect(logs, isNotEmpty);
      for (final line in logs) {
        expect(line, isNot(contains(rawAndroidId)));
      }
    });
  });
}
