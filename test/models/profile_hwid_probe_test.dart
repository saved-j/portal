import 'dart:convert';

import '../helpers/scratch_temp.dart';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/android_device_info.dart';
import '../helpers/app_paths.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Xray format probe sends the same HWID as the engine fetch', () async {
    final root = scratchTempDir('portal-hwid-probe-');
    await useAppPaths(root);
    SharedPreferences.setMockInitialValues({});
    final device = await DeviceIdentity.forAndroid(
      plugin: DeviceInfoPlugin.setMockInitialValues(
        androidDeviceInfo: fakeAndroidDeviceInfo(),
      ),
      androidId: () async => 'a1b2c3d4e5f60718',
    ).headers();
    expect(device, {
      hwidHeader: 'a1b2c3d4e5f60718',
      deviceOsHeader: 'Android',
      deviceOsVersionHeader: '11',
      deviceModelHeader: 'motorola XT2071-4',
    });
    expect(device[hwidHeader], matches(RegExp(r'^[a-zA-Z0-9=-]{10,64}$')));
    final engineRequests = <Map<String, String>>[];
    final xrayRequests = <Map<String, String>>[];
    const url = 'http://127.0.0.1:1/subscription';
    Response<Uint8List> response(String body) => Response(
      requestOptions: RequestOptions(path: url),
      statusCode: 200,
      data: Uint8List.fromList(utf8.encode(body)),
    );
    try {
      final profile = Profile.normal(url: url, sendDeviceHeaders: true);
      final saved = await profile.update(
        validate: (_, _) async => '',
        deviceHeaders: () async => device,
        fetch:
            (
              _, {
              timeout = const Duration(seconds: 1),
              headers = const {},
            }) async {
              engineRequests.add(Map.of(headers));
              return response(
                'proxies:\n  - name: test\n    type: ss\n'
                '    server: 127.0.0.1\n    port: 8388\n'
                '    password: pw\n    cipher: aes-128-gcm\n',
              );
            },
        probeFetch:
            (
              _, {
              timeout = const Duration(seconds: 1),
              headers = const {},
            }) async {
              xrayRequests.add(Map.of(headers));
              return response(
                jsonEncode({
                  'inbounds': [
                    {'tag': 'in', 'protocol': 'socks', 'port': 10808},
                  ],
                  'meta': {'serverDescription': 'Test server'},
                  'outbounds': [
                    {
                      'tag': 'test',
                      'protocol': 'vless',
                      'settings': {
                        'vnext': [
                          {
                            'address': '127.0.0.1',
                            'port': 443,
                            'users': [
                              {'id': '00000000-0000-0000-0000-000000000000'},
                            ],
                          },
                        ],
                      },
                    },
                  ],
                }),
              );
            },
      );
      expect(engineRequests.single, containsPair('x-hwid', device['x-hwid']));
      for (final entry in device.entries) {
        expect(engineRequests.single, containsPair(entry.key, entry.value));
      }
      expect(xrayRequests, isNotEmpty);
      for (final headers in xrayRequests) {
        for (final entry in device.entries) {
          expect(headers, containsPair(entry.key, entry.value));
        }
        expect(headers['User-Agent'], isNotEmpty);
      }
      expect(await saved.readXrayFormat(), isNotNull);
    } finally {
      await trashDir(root);
    }
  });
}
