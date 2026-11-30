import 'dart:convert';
import 'dart:io';

import 'package:fl_clash/core/subscription_health.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Mihomo placeholder is not a usable subscription', () {
    const fake = '''
proxies:
  - name: App not supported
    type: vless
    server: 0.0.0.0
    port: 1
    uuid: 00000000-0000-0000-0000-000000000000
rules:
  - MATCH,App not supported
''';
    final result = mihomoHealth(fake);
    expect(result.usable, isFalse);
    expect(result.serverCount, 0);
  });

  test('base64 X-Ray placeholder is not a usable subscription', () {
    const stub =
        'vless://00000000-0000-0000-0000-000000000000@0.0.0.0:1?encryption=none#App%20not%20supported';
    final result = xrayHealth(base64Encode(utf8.encode(stub)));
    expect(result.usable, isFalse);
    expect(result.serverCount, 0);
    expect(result.problem, FormatProblem.placeholder);
  });

  test(
    'X-Ray body without servers is not mislabeled as a provider placeholder',
    () {
      final result = xrayHealth('no servers here');
      expect(result.problem, FormatProblem.noNodes);
      expect(result.usable, isFalse);
    },
  );

  test('a YAML node with an unknown type is not ready for the engine', () {
    const yaml = '''
proxies:
  - name: Node
    type: unknown-protocol
    server: example.org
    port: 443
rules:
  - MATCH,Node
''';
    final result = mihomoHealth(yaml);
    expect(result.usable, isFalse);
    expect(result.problem, FormatProblem.invalid);
  });

  test('a X-Ray node with no user credential is not ready for the child', () {
    final result = xrayHealth(
      jsonEncode({
        'outbounds': [
          {
            'tag': 'Node',
            'protocol': 'vless',
            'settings': {
              'vnext': [
                {'address': 'example.org', 'port': 443},
              ],
            },
          },
        ],
      }),
    );
    expect(result.usable, isFalse);
    expect(result.problem, FormatProblem.invalid);
  });

  test('a valid VLESS share-link list is runnable by the Xray child', () {
    final result = xrayHealth(
      base64Encode(
        utf8.encode(
          'vless://3e1c25a7-1c2d-4cb4-bd12-e9e1305682ce@example.org:443#Node',
        ),
      ),
    );
    expect(result.usable, isTrue);
    expect(result.serverCount, 1);
  });

  test('real format status counts only usable nodes', () {
    const yaml = '''
proxies:
  - name: Working
    type: vless
    server: example.org
    port: 443
    uuid: 3e1c25a7-1c2d-4cb4-bd12-e9e1305682ce
rules:
  - MATCH,Working
''';
    final mihomo = mihomoHealth(yaml);
    expect(mihomo.usable, isTrue);
    expect(mihomo.serverCount, 1);
    final xray = xrayHealth(
      jsonEncode({
        'inbounds': [
          {'protocol': 'socks', 'port': 10808},
        ],
        'outbounds': [
          {
            'tag': 'Working',
            'protocol': 'vless',
            'settings': {
              'vnext': [
                {
                  'address': 'example.org',
                  'port': 443,
                  'users': [
                    {'id': '3e1c25a7-1c2d-4cb4-bd12-e9e1305682ce'},
                  ],
                },
              ],
            },
          },
        ],
      }),
    );
    expect(xray.usable, isTrue);
    expect(xray.serverCount, 1);
  });

  test(
    'a failed launch overrides a cached green light for that exact revision',
    () {
      final ledger = FormatLaunchLedger();
      final revision = DateTime.utc(2026, 1, 1);
      const healthy = FormatHealth(2, null);
      expect(
        formatReady(healthy, ledger.verdict(5, revision, FormatKind.xray)),
        isTrue,
      );
      ledger.note(5, revision, FormatKind.xray, LaunchVerdict.failed);
      expect(
        formatReady(healthy, ledger.verdict(5, revision, FormatKind.xray)),
        isFalse,
      );
      expect(ledger.verdict(5, revision, FormatKind.mihomo), isNull);
      expect(
        ledger.verdict(
          5,
          revision.add(const Duration(seconds: 1)),
          FormatKind.xray,
        ),
        isNull,
      );
      ledger.note(5, revision, FormatKind.xray, LaunchVerdict.accepted);
      expect(
        formatReady(healthy, ledger.verdict(5, revision, FormatKind.xray)),
        isTrue,
      );
      ledger.dispose();
    },
  );

  test(
    'opt-in M1 subscription samples separate a cached profile from its live response',
    () {
      final root = Platform.environment['PORTAL_M1_FORMATS_DIR'];
      if (root == null) return;
      final cached = mihomoHealth(
        File('$root/tmvpn_m1_portal_cached.yaml').readAsStringSync(),
      );
      final live = mihomoHealth(
        File('$root/tmvpn_m1_mihomo.yaml').readAsStringSync(),
      );
      final child = xrayHealth(
        File('$root/tmvpn_m1_portal_cached.xray.txt').readAsStringSync(),
      );
      expect(cached.serverCount, 16);
      expect(cached.problem, FormatProblem.noRules);
      expect(live.usable, isTrue);
      expect(child.usable, isTrue);
      expect(child.serverCount, 17);
    },
  );

  test(
    'opt-in local Mihomo cache with routing rules stays structurally accepted',
    () {
      final path = Platform.environment['PORTAL_LOCAL_MIHOMO_FIXTURE'];
      if (path == null) return;
      final result = mihomoHealth(File(path).readAsStringSync());
      expect(result.usable, isTrue);
      expect(result.serverCount, 25);
    },
  );

  test(
    'opt-in local X-Ray cache with hysteria stays structurally accepted',
    () {
      final path = Platform.environment['PORTAL_LOCAL_XRAY_FIXTURE'];
      if (path == null) return;
      final result = xrayHealth(File(path).readAsStringSync());
      expect(result.usable, isTrue);
      expect(result.serverCount, 26);
    },
  );

  test('a format with no routing rules is not marked usable in rules mode', () {
    final result = mihomoHealth(
      'proxies:\n  - name: Working\n    server: example.org\n    port: 443\n',
    );
    expect(result.usable, isFalse);
  });
}
