import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/subscription_health.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/app_paths.dart';
import '../helpers/scratch_temp.dart';

const _url = 'https://sub.example.com/multi';

/// A Network (engine) body the panel serves to the mihomo name.
String _clashBody() =>
    'proxies:\n'
    '  - name: n\n'
    '    type: ss\n'
    '    server: 1.1.1.1\n'
    '    port: 443\n'
    'proxy-groups:\n'
    '  - name: GLOBAL\n'
    '    type: select\n'
    '    proxies: [n]\n'
    'rules:\n'
    '  - MATCH,GLOBAL\n';

/// A Simple (xray) body the panel serves to one client name.
String _vless(String host, String name) => _vlessLink(host: host, name: name);

/// A vless link with an explicit uuid and transport, so two answers can share
/// an endpoint while differing in credentials or transport.
String _vlessLink({
  required String host,
  String name = 'node',
  String uuid = '3e1c25a7-1c2d-4cb4-bd12-e9e1305682ce',
  String type = 'ws',
}) => 'vless://$uuid@$host:443?type=$type#$name\n';

String _wireGuardBody({bool amnezia = false}) {
  final privateKey = base64Encode(List<int>.filled(32, 1));
  final publicKey = base64Encode(List<int>.filled(32, 2));
  return '[Interface]\nPrivateKey = $privateKey\nAddress = 10.9.0.2/32\n'
      '${amnezia ? 'Version=3.1\nJC=3\n' : ''}'
      '[Peer]\nPublicKey = $publicKey\n'
      'Endpoint = synthetic.example:51820\nAllowedIPs = 0.0.0.0/0\n';
}

Response<Uint8List> _answer(String body) => Response(
  requestOptions: RequestOptions(path: _url),
  statusCode: 200,
  data: Uint8List.fromList(utf8.encode(body)),
);

Response<Uint8List> _status(int status) => Response(
  requestOptions: RequestOptions(path: _url),
  statusCode: status,
);

/// Serves the engine body without a user-agent and one Simple body per client
/// name, recording every user-agent it is asked for.
class _Fetcher {
  _Fetcher({required this.simple, this.fail = const {}});

  /// Client name -> Simple body, the two distinct variants the panel serves.
  final Map<String, String> simple;

  /// Client names that answer a non-2xx on refresh, to exercise preservation.
  final Set<String> fail;

  final requestedAgents = <String>[];

  Future<Response<Uint8List>> call(
    String url, {
    Duration timeout = downloadTimeoutDuration,
    Map<String, String> headers = const {},
  }) async {
    final agent = headers['User-Agent'];
    if (agent == null) {
      return _answer(_clashBody());
    }
    requestedAgents.add(agent);
    if (fail.contains(agent)) return _status(502);
    final body = simple[agent];
    if (body == null) return _status(502);
    return _answer(body);
  }
}

Future<String> _ok(String path, String key) async => '';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    tempDir = scratchTempDir('subscription_variants_test');
    await useAppPaths(tempDir);
  });

  tearDownAll(() => trashDir(tempDir));

  // The panel's own names probe would make a live HTTP request; the test seam
  // replaces it with a no-op so no external request is ever made.
  var probeCalls = 0;
  setUp(() {
    probeCalls = 0;
    ProfileExtension.panelProbeForTesting = (_, _) async {
      probeCalls++;
      return null;
    };
  });
  tearDown(() => ProfileExtension.panelProbeForTesting = null);

  Profile profile() =>
      Profile.normal(label: 'multi', url: _url, sendDeviceHeaders: false);

  test(
    'first import discovers two distinct simple variants, each pinned to its agent',
    () async {
      final fetch = _Fetcher(
        simple: {
          'Happ/2.9.1': _vless('a.example', 'A'),
          'v2rayNG/1.8.5': _vless('b.example', 'B'),
        },
      );

      final updated = await profile().update(validate: _ok, fetch: fetch.call);

      final variants = updated.subscriptionVariants;
      expect(variants, hasLength(2));
      expect(variants.map((v) => v.format).toSet(), {SimplePortalFormat.xray});
      expect(variants.map((v) => v.userAgent).toSet(), {
        'Happ/2.9.1',
        'v2rayNG/1.8.5',
      });

      // The primary variant is the saved .xray.txt the simple portal reads.
      final primary = variants.firstWhere((v) => v.userAgent == 'Happ/2.9.1');
      expect(primary.id, ProfileExtension.primaryXrayVariantId);
      expect(await updated.readXrayFormat(), _vless('a.example', 'A'));

      // The second distinct variant survives in its own file.
      final secondary = variants.firstWhere(
        (v) => v.userAgent == 'v2rayNG/1.8.5',
      );
      expect(
        await updated.readVariantFormat(secondary),
        _vless('b.example', 'B'),
      );
    },
  );

  test(
    'one link discovers distinct Xray, WireGuard and AmneziaWG bodies',
    () async {
      final fetch = _Fetcher(
        simple: {
          'Happ/2.9.1': _vless('a.example', 'A'),
          'v2rayNG/1.8.5': _wireGuardBody(),
          'Karing/1.1.0': _wireGuardBody(amnezia: true),
        },
      );
      final accepted = await profile().update(validate: _ok, fetch: fetch.call);
      expect(accepted.subscriptionVariants.map((item) => item.format).toSet(), {
        SimplePortalFormat.xray,
        SimplePortalFormat.wireguard,
        SimplePortalFormat.amneziawg,
      });
      for (final variant in accepted.subscriptionVariants.where(
        (item) => item.format != SimplePortalFormat.xray,
      )) {
        final body = await accepted.readVariantFormat(variant);
        expect(wireGuardHealth(body).usable, isTrue);
        expect(variant.serverCount, 1);
        expect(variant.userAgent, isNotEmpty);
      }
    },
  );

  test('new variant credentials are private on POSIX hosts', () async {
    if (!Platform.isMacOS && !Platform.isLinux) return;
    final fetch = _Fetcher(
      simple: {
        'Happ/2.9.1': _vless('a.example', 'A'),
        'v2rayNG/1.8.5': _vless('b.example', 'B'),
      },
    );
    final accepted = await profile().update(validate: _ok, fetch: fetch.call);
    final main = await appPath.getProfilePath(accepted.id.toString());
    final extra = accepted.subscriptionVariants.last;
    final files = [
      File(main),
      File('$main.xray.txt'),
      File('$main.simple.${extra.id}.txt'),
    ];
    expect(Directory(main).parent.statSync().mode & 0x1FF, 0x1C0);
    for (final file in files) {
      expect(file.statSync().mode & 0x1FF, 0x180, reason: file.path);
    }
  });

  test('a refreshed variant backup journal remains private', () async {
    if (!Platform.isMacOS && !Platform.isLinux) return;
    final original = _Fetcher(
      simple: {
        'Happ/2.9.1': _vless('a.example', 'A'),
        'v2rayNG/1.8.5': _vless('b.example', 'B'),
      },
    );
    final accepted = await profile().update(
      validate: _ok,
      fetch: original.call,
    );
    final next = _Fetcher(
      simple: {
        'Happ/2.9.1': _vless('a.example', 'A2'),
        'v2rayNG/1.8.5': _vless('b.example', 'B2'),
      },
    );
    await accepted.update(validate: _ok, fetch: next.call);
    final main = await appPath.getProfilePath(accepted.id.toString());
    final retained =
        Directory(main).parent
            .listSync()
            .whereType<Directory>()
            .where((entry) => entry.path.startsWith('$main.refresh-retained-'))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path));
    expect(retained, isNotEmpty);
    final journal = retained.last;
    expect(journal.statSync().mode & 0x1FF, 0x1C0);
    final backups = journal.listSync().whereType<File>().where(
      (file) => file.uri.pathSegments.last.startsWith('old.'),
    );
    expect(backups, isNotEmpty);
    for (final backup in backups) {
      expect(backup.statSync().mode & 0x1FF, 0x180);
    }
  });

  test('refresh asks only the pinned agents and keeps every variant', () async {
    final first = _Fetcher(
      simple: {
        'Happ/2.9.1': _vless('a.example', 'A'),
        'v2rayNG/1.8.5': _vless('b.example', 'B'),
      },
    );
    final accepted = await profile().update(validate: _ok, fetch: first.call);

    final refresh = _Fetcher(
      simple: {
        'Happ/2.9.1': _vless('a.example', 'A2'),
        'v2rayNG/1.8.5': _vless('b.example', 'B2'),
      },
    );
    final refreshed = await accepted.update(validate: _ok, fetch: refresh.call);

    // No sweep: exactly the two saved agents were asked, nothing else.
    expect(refresh.requestedAgents, hasLength(2));
    expect(refresh.requestedAgents.toSet(), {'Happ/2.9.1', 'v2rayNG/1.8.5'});

    final variants = refreshed.subscriptionVariants;
    expect(variants, hasLength(2));
    expect(variants.map((v) => v.userAgent).toSet(), {
      'Happ/2.9.1',
      'v2rayNG/1.8.5',
    });
    final secondary = variants.firstWhere(
      (v) => v.userAgent == 'v2rayNG/1.8.5',
    );
    expect(
      await refreshed.readVariantFormat(secondary),
      _vless('b.example', 'B2'),
    );
  });

  test(
    'a failed pinned refresh preserves the variant and the live files',
    () async {
      final first = _Fetcher(
        simple: {
          'Happ/2.9.1': _vless('a.example', 'A'),
          'v2rayNG/1.8.5': _vless('b.example', 'B'),
        },
      );
      final accepted = await profile().update(validate: _ok, fetch: first.call);

      final refresh = _Fetcher(
        simple: {
          'Happ/2.9.1': _vless('a.example', 'A2'),
          'v2rayNG/1.8.5': _vless('b.example', 'B2'),
        },
        fail: {'v2rayNG/1.8.5'},
      );
      final refreshed = await accepted.update(
        validate: _ok,
        fetch: refresh.call,
      );

      // The failing variant still has its saved body, not a dropped file.
      final variants = refreshed.subscriptionVariants;
      expect(variants, hasLength(2));
      final secondary = variants.firstWhere(
        (v) => v.userAgent == 'v2rayNG/1.8.5',
      );
      expect(
        await refreshed.readVariantFormat(secondary),
        _vless('b.example', 'B'),
      );
    },
  );

  test('a saved pre-080 profile refreshes Xray by its old flow', () async {
    final legacy = profile().copyWith(lastUpdateDate: DateTime.now());
    final path = await appPath.getProfilePath(legacy.id.toString());
    await File(path).parent.create(recursive: true);
    await File(path).writeAsString(_clashBody());
    await File('$path.xray.txt').writeAsString(_vless('old.example', 'Old'));

    final fetch = _Fetcher(
      simple: {
        'Happ/2.9.1': _vless('a.example', 'A'),
        'v2rayNG/1.8.5': _vless('b.example', 'B'),
      },
    );

    final updated = await legacy.update(validate: _ok, fetch: fetch.call);

    // Existing subscriptions still try the historical candidates. A successful
    // answer replaces their Xray body without inventing persisted UA metadata.
    expect(fetch.requestedAgents, contains('Happ/2.9.1'));
    expect(await updated.readXrayFormat(), _vless('a.example', 'A'));
    expect(updated.subscriptionVariants, isEmpty);
  });

  test(
    'the panel names probe is a no-op, no external request is made',
    () async {
      final fetch = _Fetcher(simple: {'Happ/2.9.1': _vless('a.example', 'A')});

      await profile().update(validate: _ok, fetch: fetch.call);

      // The seam was asked instead of the real probe, and it answered nothing.
      expect(probeCalls, 1);
    },
  );

  test(
    'same endpoint with different credentials survives as two variants',
    () async {
      final fetch = _Fetcher(
        simple: {
          'Happ/2.9.1': _vlessLink(
            host: 'shared.example',
            uuid: '00000000-0000-0000-0000-000000000001',
            name: 'A',
          ),
          'v2rayNG/1.8.5': _vlessLink(
            host: 'shared.example',
            uuid: '00000000-0000-0000-0000-000000000002',
            name: 'B',
          ),
        },
      );

      final updated = await profile().update(validate: _ok, fetch: fetch.call);

      expect(updated.subscriptionVariants, hasLength(2));
    },
  );

  test(
    'same endpoint with a different transport survives as two variants',
    () async {
      final fetch = _Fetcher(
        simple: {
          'Happ/2.9.1': _vlessLink(
            host: 'shared.example',
            type: 'ws',
            name: 'A',
          ),
          'v2rayNG/1.8.5': _vlessLink(
            host: 'shared.example',
            type: 'grpc',
            name: 'B',
          ),
        },
      );

      final updated = await profile().update(validate: _ok, fetch: fetch.call);

      expect(updated.subscriptionVariants, hasLength(2));
    },
  );

  test(
    'truly identical bodies across client names dedupe to one variant',
    () async {
      final fetch = _Fetcher(
        simple: {
          'Happ/2.9.1': _vlessLink(host: 'shared.example', name: 'X'),
          'v2rayNG/1.8.5': _vlessLink(host: 'shared.example', name: 'X'),
        },
      );

      final updated = await profile().update(validate: _ok, fetch: fetch.call);

      expect(updated.subscriptionVariants, hasLength(1));
    },
  );
}
