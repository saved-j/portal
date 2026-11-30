import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:fl_clash/core/refresh_generation.dart';
import 'package:fl_clash/models/profile.dart';
import 'package:fl_clash/common/path.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/app_paths.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory home;
  late Profile profile;
  const url = 'https://example.invalid/synthetic-refresh';
  const oldBody =
      'proxies:\n  - {name: Old, type: ss, server: old.invalid, port: 443}\n';
  const newBody =
      'proxies:\n  - {name: New, type: ss, server: new.invalid, port: 443}\n';
  const oldXray =
      'vless://3e1c25a7-1c2d-4cb4-bd12-e9e1305682ce@old.invalid:443#Old';
  const newXray =
      'vless://3e1c25a7-1c2d-4cb4-bd12-e9e1305682ce@new.invalid:443#New';

  Uint8List bytes(String value) => Uint8List.fromList(utf8.encode(value));

  Future<Profile> save(String body, {String? xray}) => profile.saveFile(
    bytes(body),
    validate: (_, _) async => '',
    xrayBody: xray == null ? null : bytes(xray),
    requireNodes: true,
  );

  setUpAll(() async {
    final scratch = Directory(
      Platform.environment['SCRATCH_DIR'] ?? '.dart_tool/test_scratch',
    );
    await scratch.create(recursive: true);
    home = scratch.createTempSync('refresh-generation-');
    await useAppPaths(home);
  });
  tearDownAll(() async {
    if (Platform.isMacOS) {
      final moved = await Process.run('/usr/bin/trash', [home.path]);
      expect(moved.exitCode, 0, reason: '${moved.stderr}');
      expect(await home.exists(), isFalse);
    } else {
      final quarantine = Directory('${home.parent.path}/.trash');
      await quarantine.create(recursive: true);
      await home.rename(
        '${quarantine.path}/refresh-${DateTime.now().microsecondsSinceEpoch}',
      );
      expect(await home.exists(), isFalse);
    }
  });
  setUp(() async {
    profile = Profile(
      id: DateTime.now().microsecondsSinceEpoch,
      url: url,
      autoUpdateDuration: const Duration(hours: 1),
    );
    ProfileExtension.panelProbeForTesting = (_, _) async => null;
    await save(oldBody, xray: oldXray);
  });
  tearDown(() => ProfileExtension.panelProbeForTesting = null);

  test(
    'core-accepted malformed and empty bodies keep the old generation',
    () async {
      for (final bad in [
        '<html>error</html>',
        'proxies: []\n',
        'proxies: [broken',
      ]) {
        await expectLater(save(bad, xray: newXray), throwsFormatException);
        expect(await (await profile.file).readAsString(), oldBody);
        expect(await profile.readXrayFormat(), oldXray);
      }
    },
  );

  test('identical full generation leaves file and date untouched', () async {
    final file = await profile.file;
    final before = await file.stat();
    var unchanged = false;
    final updated = await profile.saveFile(
      bytes(oldBody),
      validate: (_, _) async => '',
      xrayBody: bytes(oldXray),
      onUnchanged: () => unchanged = true,
      requireNodes: true,
    );
    expect(unchanged, isTrue);
    expect(updated.lastUpdateDate, profile.lastUpdateDate);
    expect((await file.stat()).modified, before.modified);
  });

  test('same main with changed Xray is a changed generation', () async {
    final updated = await save(oldBody, xray: newXray);
    expect(updated.lastUpdateDate, isNotNull);
    expect(await profile.readXrayFormat(), newXray);
    expect(await (await profile.file).readAsString(), oldBody);
  });

  test('changed main and Xray publish together', () async {
    await save(newBody, xray: newXray);
    expect(await (await profile.file).readAsString(), newBody);
    expect(await profile.readXrayFormat(), newXray);
  });

  test('empty Xray client config does not replace the accepted sibling', () async {
    await save(newBody, xray: '{"inbounds": [], "outbounds": []}');
    expect(await (await profile.file).readAsString(), newBody);
    expect(await profile.readXrayFormat(), oldXray);
  });

  test('failed second-member publication restores all old members', () async {
    final main = await appPath.getProfilePath(profile.id.toString());
    final nextMain = File('$main.next-main')..writeAsStringSync(newBody);
    final nextXray = File('$main.next-xray')..writeAsStringSync(newXray);
    await expectLater(
      RefreshGeneration.publish(
        main,
        [
          (live: main, staged: nextMain.path),
          (live: '$main.xray.txt', staged: nextXray.path),
        ],
        afterInstall: (count) async {
          if (count == 1) throw StateError('synthetic publication fault');
        },
      ),
      throwsStateError,
    );
    expect(await (await profile.file).readAsString(), oldBody);
    expect(await profile.readXrayFormat(), oldXray);
  });

  test('injected non-2xx response never publishes its body', () async {
    Future<Response<Uint8List>> fetch(
      String requested, {
      Duration timeout = const Duration(seconds: 1),
      Map<String, String> headers = const {},
    }) async => Response<Uint8List>(
      requestOptions: RequestOptions(path: requested),
      statusCode: 503,
      data: bytes(newBody),
    );
    await expectLater(
      profile.update(
        validate: (_, _) async => '',
        fetch: fetch,
        probeFetch: fetch,
        deviceHeaders: () async => const {},
      ),
      throwsFormatException,
    );
    expect(await (await profile.file).readAsString(), oldBody);
  });
}
