import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/xray_subscription.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/app_paths.dart';
import '../helpers/scratch_temp.dart';

const _url = 'https://sub.example.com/multi';
const _uuid = '3e1c25a7-1c2d-4cb4-bd12-e9e1305682ce';

/// The Network (engine) body the panel serves to the mihomo name.
String _clashBody() =>
    'proxies:\n'
    '  - name: n\n'
    '    type: ss\n'
    '    server: 1.1.1.1\n'
    '    port: 443\n'
    '    cipher: aes-128-gcm\n'
    '    password: secret\n'
    'proxy-groups:\n'
    '  - name: GLOBAL\n'
    '    type: select\n'
    '    proxies: [n]\n'
    'rules:\n'
    '  - MATCH,GLOBAL\n';

/// One Xray client config. `meta` only feeds the display line; the outbounds
/// are what the second core actually runs.
Map<String, Object?> _xrayConfig({
  String uuid = _uuid,
  String network = 'ws',
  String host = 'node.example',
  bool withMeta = true,
}) => {
  'remarks': '🇪🇪 Estonia · Max speed',
  if (withMeta)
    'meta': {'serverFlag': '🇪🇪', 'serverDescription': 'Max speed'},
  'outbounds': [
    {
      'tag': 'proxy',
      'protocol': 'vless',
      'settings': {
        'vnext': [
          {
            'address': host,
            'port': 443,
            'users': [
              {'id': uuid, 'encryption': 'none'},
            ],
          },
        ],
      },
      'streamSettings': {'network': network, 'security': 'tls'},
    },
    {'tag': 'direct', 'protocol': 'freedom'},
  ],
};

/// A whole subscription answer. [reorderKeys] writes the same document with a
/// different object-key order, which is not a runnable difference.
String _xrayBody({
  bool withMeta = true,
  String uuid = _uuid,
  String network = 'ws',
  bool reorderKeys = false,
}) {
  final config = _xrayConfig(
    uuid: uuid,
    network: network,
    withMeta: withMeta,
  );
  if (!reorderKeys) return jsonEncode([config]);
  final outbound = config['outbounds']! as List;
  return jsonEncode([
    {
      'outbounds': outbound,
      ...config,
    },
  ]);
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

class _Fetcher {
  _Fetcher({required this.simple});

  final Map<String, String> simple;
  final requestedAgents = <String>[];

  Future<Response<Uint8List>> call(
    String url, {
    Duration timeout = downloadTimeoutDuration,
    Map<String, String> headers = const {},
  }) async {
    final agent = headers['User-Agent'];
    if (agent == null) return _answer(_clashBody());
    requestedAgents.add(agent);
    final body = simple[agent];
    if (body == null) return _status(502);
    return _answer(body);
  }
}

Future<String> _ok(String path, String key) async => '';

bool _described(String? body) =>
    body != null &&
    parseXraySubscription(body).any((server) => server.described);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    tempDir = scratchTempDir('cosmetic_variant_collapse_test');
    await useAppPaths(tempDir);
  });

  tearDownAll(() => trashDir(tempDir));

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

  group('first import', () {
    test('answers differing only in meta collapse into one described variant',
        () async {
      final fetch = _Fetcher(
        simple: {
          'Incy/3.9.9': _xrayBody(withMeta: true),
          'Happ/3.9.9': _xrayBody(withMeta: false, reorderKeys: true),
        },
      );

      final accepted = await profile().update(
        validate: _ok,
        fetch: fetch.call,
      );

      final variants = accepted.subscriptionVariants;
      expect(variants, hasLength(1));
      expect(variants.single.id, ProfileExtension.primaryXrayVariantId);
      expect(variants.single.userAgent, 'Incy/3.9.9');
      // The described body survives: the line the owner reads is kept.
      expect(await accepted.readXrayFormat(), _xrayBody(withMeta: true));
      expect(_described(await accepted.readXrayFormat()), isTrue);
      expect(probeCalls, 1);
    });

    test('identical meta does not hide a different credential or transport',
        () async {
      final fetch = _Fetcher(
        simple: {
          'Incy/3.9.9': _xrayBody(withMeta: true),
          'Happ/3.9.9': _xrayBody(
            withMeta: true,
            uuid: '11111111-2222-4333-8444-555555555555',
          ),
          'Karing/1.1.0': _xrayBody(withMeta: true, network: 'grpc'),
        },
      );

      final accepted = await profile().update(
        validate: _ok,
        fetch: fetch.call,
      );

      expect(accepted.subscriptionVariants, hasLength(3));
      expect(
        accepted.subscriptionVariants.map((v) => v.id).toSet(),
        {'xray-0', 'xray-1', 'xray-2'},
      );
    });
  });

  test('a refresh preserves saved variants; cleanup stays import-only', () async {
    final existing = profile().copyWith(
      lastUpdateDate: DateTime.now().subtract(const Duration(minutes: 1)),
      subscriptionVariants: const [
        SubscriptionVariant(
          id: 'xray-0',
          format: SimplePortalFormat.xray,
          userAgent: 'Incy/3.9.9',
          serverCount: 1,
        ),
        SubscriptionVariant(
          id: 'xray-1',
          format: SimplePortalFormat.xray,
          userAgent: 'Happ/3.9.9',
          serverCount: 1,
        ),
      ],
    );
    final main = await appPath.getProfilePath(existing.id.toString());
    await File(main).parent.create(recursive: true);
    await File(main).writeAsString(_clashBody());
    await File('$main.xray.txt').writeAsString(_xrayBody(withMeta: true));
    await File(
      '$main.simple.xray-1.txt',
    ).writeAsString(_xrayBody(withMeta: false));

    final refreshed = await existing.update(
      validate: _ok,
      fetch: _Fetcher(
        simple: {
          'Incy/3.9.9': _xrayBody(withMeta: true),
          'Happ/3.9.9': _xrayBody(withMeta: false),
        },
      ).call,
    );

    // Bounded scope: collapsing is a discovery decision for new imports, not a
    // migration of saved rows, so both saved variants and their files remain.
    expect(refreshed.subscriptionVariants, hasLength(2));
    expect(await File('$main.simple.xray-1.txt').exists(), isTrue);
  });
}
