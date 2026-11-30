import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:fl_clash/core/controller.dart';
import 'package:fl_clash/core/interface.dart';
import 'package:fl_clash/core/subscription_health.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/action.dart';
import 'package:fl_clash/providers/config.dart';
import 'package:fl_clash/providers/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:yaml/yaml.dart';

import '../helpers/app_paths.dart';

class _MockCore extends Mock implements CoreHandlerInterface {}

class _TestProfilesAction extends ProfilesAction {
  Future<Profile> fetchProfile(Profile profile) => download(profile);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory home;
  late ProviderContainer container;
  late _MockCore core;
  late String body;
  late String xrayBody;
  const url = 'https://example.invalid/synthetic-wg';
  final privateKey = base64Encode(List<int>.filled(32, 1));
  final publicKey = base64Encode(List<int>.filled(32, 2));

  String conf(String extra) =>
      '''
[Interface]
PrivateKey = $privateKey
Address = 10.9.0.2/32
$extra
[Peer]
PublicKey = $publicKey
Endpoint = synthetic.example:51820
AllowedIPs = 0.0.0.0/0
''';

  setUpAll(() async {
    final root = Directory(
      Platform.environment['SCRATCH_DIR'] ?? '.dart_tool/test_scratch',
    );
    await root.create(recursive: true);
    home = root.createTempSync('portal-wg-url-');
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
        '${quarantine.path}/${home.uri.pathSegments.where((s) => s.isNotEmpty).last}'
        '.${DateTime.now().microsecondsSinceEpoch}',
      );
      expect(await home.exists(), isFalse);
    }
  });
  setUp(() {
    ProfileExtension.panelProbeForTesting = (_, _) async => null;
    addTearDown(() => ProfileExtension.panelProbeForTesting = null);
    core = _MockCore();
    when(
      () => core.fetchSubscription(
        any(),
        userAgent: any(named: 'userAgent'),
        headers: any(named: 'headers'),
        onHeaders: any(named: 'onHeaders'),
      ),
    ).thenAnswer((_) async => null);
    when(() => core.validateConfig(any())).thenAnswer((invocation) async {
      final saved = await File(
        invocation.positionalArguments.single as String,
      ).readAsString();
      return (loadYaml(saved) as Map)['proxies'] is List ? '' : 'invalid';
    });
    container = ProviderContainer(
      overrides: [
        coreHandlerProvider.overrideWithValue(CoreController.scoped(core)),
        profilesActionProvider.overrideWith(_TestProfilesAction.new),
      ],
    );
    addTearDown(container.dispose);
    body = conf('');
    xrayBody = '';
    container.read(profilesActionProvider.notifier).fetch =
        (
          requested, {
          timeout = const Duration(seconds: 1),
          headers = const {},
        }) async {
          expect(requested, url);
          final text = headers.containsKey('User-Agent') ? xrayBody : body;
          return Response<Uint8List>(
            requestOptions: RequestOptions(path: requested),
            statusCode: 200,
            data: Uint8List.fromList(utf8.encode(text)),
          );
        };
  });

  test(
    'URL import and refresh retain WG mode, URL, and independent Xray sibling',
    () async {
      xrayBody =
          'vless://3e1c25a7-1c2d-4cb4-bd12-e9e1305682ce@synthetic.example:443#Sibling';
    final action = container.read(profilesActionProvider.notifier) as _TestProfilesAction;
    final initial = await action.fetchProfile(
        Profile.normal(url: url, sendDeviceHeaders: false),
      );
      final saved = await (await initial.file).readAsString();
      expect(initial.url, url);
      expect(wireGuardHealth(saved).usable, isTrue);
      expect(xrayHealth(await initial.readXrayFormat()).usable, isTrue);
      expect((loadYaml(saved) as Map)['proxies'], hasLength(1));
      container
          .read(portalProfileSlotsProvider.notifier)
          .selectSimple(initial.id, SimplePortalFormat.wireguard);
    final refreshed = await action.fetchProfile(initial);
      expect(refreshed.url, url);
      expect(await (await refreshed.file).readAsString(), saved);
      expect(
        container.read(portalProfileSlotsProvider).simpleProfileFormat,
        SimplePortalFormat.wireguard,
      );
      expect(
        container.read(portalProfileSlotsProvider).networkProfileId,
        isNull,
      );
      body = '[Interface]\nPrivateKey = $privateKey';
    await expectLater(action.fetchProfile(refreshed), throwsFormatException);
      expect(await (await refreshed.file).readAsString(), saved);
      expect(xrayHealth(await refreshed.readXrayFormat()).usable, isTrue);
    },
  );

  test('AmneziaWG URL body becomes a Simple-mode document', () async {
    body = conf('Version=3.1\nJC=3');
    final profile = await (container.read(profilesActionProvider.notifier)
            as _TestProfilesAction)
        .fetchProfile(Profile.normal(url: url, sendDeviceHeaders: false));
    final saved = await (await profile.file).readAsString();
    expect(wireGuardHealth(saved).usable, isTrue);
    expect(
      ((loadYaml(saved) as Map)['proxies'] as List).single,
      containsPair('amnezia-wg-option', isNotNull),
    );
    container
        .read(portalProfileSlotsProvider.notifier)
        .selectSimple(profile.id, SimplePortalFormat.amneziawg);
    expect(
      container.read(portalProfileSlotsProvider).simpleProfileFormat,
      SimplePortalFormat.amneziawg,
    );
    expect(container.read(portalProfileSlotsProvider).networkProfileId, isNull);
  });
}
