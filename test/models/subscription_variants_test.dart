import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/panel_api.dart';
import 'package:fl_clash/core/subscription_formats.dart';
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
  Profile profile() =>
      Profile.normal(label: 'multi', url: _url, sendDeviceHeaders: false);

  var probeCalls = 0;
  setUp(() {
    probeCalls = 0;
    ProfileExtension.panelProbeForTesting = (_, _) async {
      probeCalls++;
      return null;
    };
  });
  tearDown(() => ProfileExtension.panelProbeForTesting = null);

  test('a valid Simple response fills missing default metadata on import and refresh', () async {
    var expiry = 1893456000;
    Future<Response<Uint8List>> fetch(
      String url, {
      Duration timeout = downloadTimeoutDuration,
      Map<String, String> headers = const {},
    }) async {
      final agent = headers['User-Agent'];
      if (agent == null) {
        return _answer(_clashBody())
          ..headers.set('profile-title', 'Service')
          ..headers.set('subscription-userinfo', 'download=10; total=0');
      }
      if (agent != 'Happ/2.9.1') return _status(503);
      return _answer(_vless('one.example', 'One'))
        ..headers.set('subscription-userinfo', 'download=5; expire=$expiry')
        ..headers.set('profile-email', 'one@example.invalid')
        ..headers.set('subscription-name', 'Personal')
        ..headers.set('announce', 'Subscription notice')
        ..headers.set('profile-title', 'Alternate')
        ..headers.set('profile-web-page-url', 'https://panel.invalid/account')
        ..headers.set('set-cookie', 'private');
    }

    final first = await profile().update(validate: _ok, fetch: fetch);
    expect(first.subscriptionInfo?.expire, expiry);
    expect(first.subscriptionInfo?.download, 10);
    expect(first.providerHeaders['profile-email'], 'one@example.invalid');
    expect(first.headers.title, 'Service');
    expect(first.headers.fullAnnouncement, 'Subscription notice');
    expect(first.headers.webPageUrl, 'https://panel.invalid/account');
    expect(first.providerHeaders, isNot(contains('set-cookie')));
    expiry++;
    final fresh = await first.update(validate: _ok, fetch: fetch);
    expect(fresh.subscriptionInfo?.expire, expiry);
    expect(fresh.lastUpdateDate, first.lastUpdateDate);
    final legacy = await fresh
        .copyWith(subscriptionVariants: [])
        .update(validate: _ok, fetch: fetch);
    expect(legacy.subscriptionInfo?.expire, expiry);
  });

  test(
    'scoped panel account fills metadata without copying credentials',
    () async {
      ProfileExtension.panelProbeForTesting = (_, _) async =>
          PanelSubscription.fromJson({
            'response': {
              'isFound': true,
              'user': {
                'username': 'sample-user',
                'email': 'sample@example.invalid',
                'expiresAt': '2030-01-01T00:00:00Z',
                'trafficLimitBytes': '1234',
                'trafficUsedBytes': '100',
                'hwidDeviceLimit': 4,
                'userStatus': 'ACTIVE',
                'trafficLimitStrategy': 'MONTH',
                'shortUuid': 'never expose this',
              },
            },
          });
      final result = await profile().update(
        validate: _ok,
        fetch: _Fetcher(simple: {}).call,
      );
      expect(result.subscriptionInfo?.expire, 1893456000);
      expect(result.subscriptionInfo?.total, 1234);
      expect(result.subscriptionInfo?.download, 100);
      expect(result.providerHeaders['subscription-username'], 'sample-user');
      expect(result.providerHeaders['profile-email'], 'sample@example.invalid');
      expect(result.providerHeaders['subscription-device-limit'], '4');
      expect(
        result.providerHeaders.values,
        isNot(contains('never expose this')),
      );
    },
  );

  test('embedded subscription JSON does not read node credentials', () async {
    Future<Response<Uint8List>> fetch(
      String url, {
      Duration timeout = downloadTimeoutDuration,
      Map<String, String> headers = const {},
    }) async {
      if (headers.containsKey('User-Agent')) return _status(404);
      return _answer(jsonEncode({
        'subscriptionInfo': {
          'username': 'subscriber',
          'upload': 2,
          'download': 3,
          'total': 10,
          'expireAt': '2030-01-01T00:00:00Z',
        },
        'proxies': [
          {
            'name': 'Node',
            'server': 'node.example.invalid',
            'email': 'node@example.invalid',
            'type': 'ss',
            'port': 443,
          },
        ],
      }));
    }
    final result = await profile().update(validate: _ok, fetch: fetch);
    expect(result.headers.username, 'subscriber');
    expect(result.headers.email, isNull);
    expect(result.subscriptionInfo?.expire, 1893456000);
    expect(result.subscriptionInfo?.upload, 2);
    expect(result.subscriptionInfo?.download, 3);
    expect(result.subscriptionInfo?.total, 10);
  });

  test('body comments are a fallback; explicit zero clears an expiry', () async {
    var explicit = false;
    Future<Response<Uint8List>> fetch(
      String url, {
      Duration timeout = downloadTimeoutDuration,
      Map<String, String> headers = const {},
    }) async {
      if (headers.containsKey('User-Agent')) return _status(404);
      final answer = _answer(
        '# subscription-userinfo: expire=1893456000; total=20\n${_clashBody()}',
      );
      if (explicit) answer.headers.set('Subscription-Userinfo', 'expire=0');
      return answer;
    }

    final first = await profile().update(validate: _ok, fetch: fetch);
    expect(first.subscriptionInfo?.expire, 1893456000);
    explicit = true;
    final fresh = await first.update(validate: _ok, fetch: fetch);
    expect(fresh.subscriptionInfo?.expireDate, isNull);
  });

  test('a SOCKS listener alone does not outrank a routed answer', () async {
    final routed = File('test/fixtures/xray_happ.json').readAsStringSync();
    final plain = jsonDecode(routed) as Map
      ..remove('routing')
      ..remove('burstObservatory');
    final fetch = _Fetcher(
      simple: {'Incy/3.9.9': routed, 'Happ/3.9.9': jsonEncode(plain)},
    );
    final saved = await profile().update(validate: _ok, fetch: fetch.call);
    expect(saved.bestSimpleVariant()?.userAgent, 'Incy/3.9.9');
  });

  test('an unchanged refresh backfills routing for older profiles', () async {
    final fetch = _Fetcher(
      simple: {
        'Incy/3.9.9': File('test/fixtures/xray_happ.json').readAsStringSync(),
        'Happ/3.9.9': _vless('b.example', 'B'),
      },
    );
    final saved = await profile().update(validate: _ok, fetch: fetch.call);
    final old = saved.copyWith(
      subscriptionVariants: [
        for (final item in saved.subscriptionVariants)
          item.copyWithServerCount(item.serverCount, hasPanelRouting: false),
      ],
    );
    final updated = await old.update(validate: _ok, fetch: fetch.call);
    expect(updated.lastUpdateDate, old.lastUpdateDate);
    expect(updated.bestSimpleVariant()?.userAgent, 'Incy/3.9.9');
  });

  test('a warm probe keeps discovery order and variant IDs', () async {
    final source = profile().copyWith(url: '$_url/warm');
    const winner = 'Happ/2.9.1';
    final links = _vless('a.example', 'A');
    final routed = File('test/fixtures/xray_happ.json').readAsStringSync();
    final panel = _Fetcher(simple: {'Incy/3.9.9': links, winner: routed});
    final saved = await source.update(validate: _ok, fetch: panel.call);
    expect(panel.requestedAgents, xrayUserAgentCandidates);
    expect(saved.bestSimpleVariant()?.userAgent, winner);

    // Probe the same link without pinned metadata, as on a fresh import.
    panel.requestedAgents.clear();
    final again = await source.update(validate: _ok, fetch: panel.call);
    expect(panel.requestedAgents, [
      winner,
      ...xrayUserAgentCandidates.where((agent) => agent != winner),
    ]);
    expect(again.subscriptionVariants, saved.subscriptionVariants);
    expect(await again.readXrayFormat(), links);
    expect(
      await again.readVariantFormat(again.subscriptionVariants.last),
      routed,
    );

    final retry = _Fetcher(simple: {'Incy/3.9.9': links});
    final refreshed = await saved.update(validate: _ok, fetch: retry.call);
    expect(retry.requestedAgents, [winner, 'Incy/3.9.9']);
    expect(refreshed.subscriptionVariants, saved.subscriptionVariants);
    expect(
      await refreshed.readVariantFormat(saved.subscriptionVariants.last),
      routed,
    );
    retry.requestedAgents.clear();
    await refreshed.update(validate: _ok, fetch: retry.call);
    expect(retry.requestedAgents, ['Incy/3.9.9', winner]);
  });

  test('a superseded probe makes no further requests', () async {
    final source = profile().copyWith(url: '$_url/cancel');
    final fetch = _Fetcher(simple: {});
    await expectLater(
      source.update(
        validate: _ok,
        fetch: fetch.call,
        isCurrent: () => fetch.requestedAgents.isEmpty,
      ),
      throwsA(isA<ProfileUpdateSupersededException>()),
    );
    expect(fetch.requestedAgents, [xrayUserAgentCandidates.first]);
    expect(await source.isMissingFile, isTrue);
  });

  test('a panel limit stops probing and leaves pinned bodies intact', () async {
    final fetch = _Fetcher(
      simple: {
        'Incy/3.9.9': _vless('a.example', 'A'),
        'Happ/2.9.1': _vless('b.example', 'B'),
      },
    );
    final saved = await profile()
        .copyWith(url: '$_url/limit')
        .update(validate: _ok, fetch: fetch.call);
    for (final limited in [
      _status(429),
      _status(403)..headers.set('x-hwid-max-devices-reached', 'true'),
      _answer(_vless('blocked.example', 'Blocked'))
        ..headers.set('x-hwid-max-devices-reached', 'true'),
    ]) {
      final attempts = <String>[];
      final result = await saved.update(
        validate: _ok,
        fetch: fetch.call,
        probeFetch:
            (
              url, {
              timeout = downloadTimeoutDuration,
              headers = const {},
            }) async {
              attempts.add(headers['User-Agent']!);
              if (limited.statusCode == 403) {
                throw DioException.badResponse(
                  statusCode: 403,
                  requestOptions: limited.requestOptions,
                  response: limited,
                );
              }
              return limited;
            },
      );
      expect(attempts, ['Happ/2.9.1']);
      expect(result.subscriptionVariants, saved.subscriptionVariants);
      expect(result.lastUpdateDate, saved.lastUpdateDate);
      expect(result.headers.deviceLimitReached, limited.statusCode != 429);
      for (final variant in result.subscriptionVariants) {
        expect(
          await result.readVariantFormat(variant),
          fetch.simple[variant.userAgent],
        );
      }
    }
  });

  test('legacy refresh prefers routing over the first raw list', () async {
    final legacy = profile().copyWith(lastUpdateDate: DateTime.now());
    final body = File('test/fixtures/xray_happ.json').readAsStringSync();
    final routed = jsonEncode((jsonDecode(body) as Map)..remove('meta'));
    final fetch = _Fetcher(
      simple: {'Incy/3.9.9': _vless('b.example', 'B'), 'Happ/3.9.9': routed},
    );
    final updated = await legacy.update(validate: _ok, fetch: fetch.call);
    expect(updated.subscriptionVariants, isEmpty);
    expect(await updated.readXrayFormat(), routed);
  });

  test('a failed primary refresh keeps its own policy', () async {
    final routed = File('test/fixtures/xray_happ.json').readAsStringSync();
    final links = _vless('b.example', 'B');
    final first = _Fetcher(simple: {'Incy/3.9.9': routed, 'Happ/3.9.9': links});
    final saved = await profile().update(validate: _ok, fetch: first.call);
    expect(await saved.readXrayFormat(), routed);
    final refresh = _Fetcher(simple: {'Happ/3.9.9': links});
    final refreshed = await saved.update(validate: _ok, fetch: refresh.call);
    expect(await refreshed.readXrayFormat(), routed);
    expect(refreshed.bestSimpleVariant()?.userAgent, 'Incy/3.9.9');
  });

  test(
    'a routed response outranks a longer share-link list after reload',
    () async {
      final routed = File('test/fixtures/xray_happ.json').readAsStringSync();
      final links = _vless('a.example', 'A') + _vless('b.example', 'B');
      final fetch = _Fetcher(
        simple: {
          'Happ/3.9.9': links,
          'Incy/3.9.9': routed,
          'v2rayNG/1.8.5': links + _vless('c.example', 'C'),
        },
      );
      final saved = await profile().update(validate: _ok, fetch: fetch.call);
      final reloaded = saved.copyWith(
        subscriptionVariants: [
          for (final item in saved.subscriptionVariants)
            SubscriptionVariant.fromJson(
              jsonDecode(jsonEncode(item)) as Map<String, dynamic>,
            ),
        ],
      );
      final selected = reloaded.bestSimpleVariant()!;
      expect(selected.userAgent, 'Incy/3.9.9');
      expect(reloaded.simpleVariantFor(null), selected);
      expect(await reloaded.readVariantFormat(selected), routed);
      final refresh = _Fetcher(
        simple: {'Happ/3.9.9': routed, 'Incy/3.9.9': links},
      );
      final refreshed = await reloaded.update(
        validate: _ok,
        fetch: refresh.call,
      );
      expect(refreshed.bestSimpleVariant()?.userAgent, 'Happ/3.9.9');
      expect(refreshed.simpleVariantFor(selected.id)?.userAgent, 'Incy/3.9.9');
      expect(await refreshed.readVariantFormat(selected), links);
    },
  );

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

  test('a saved pre-080 profile remembers even a plain link response', () async {
    final legacy = profile().copyWith(
      url: '$_url/legacy',
      lastUpdateDate: DateTime.now(),
    );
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

    final retry = _Fetcher(simple: {'v2rayNG/1.8.5': _vless('b.example', 'B')});
    final result = await updated.update(validate: _ok, fetch: retry.call);
    expect(retry.requestedAgents, [
      'Happ/2.9.1',
      ...xrayUserAgentCandidates.where((agent) => agent != 'Happ/2.9.1'),
    ]);
    expect(result.subscriptionVariants, isEmpty);
    expect(await result.readXrayFormat(), _vless('b.example', 'B'));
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
