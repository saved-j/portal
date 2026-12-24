import 'dart:convert';
import 'dart:io';

import 'package:fl_clash/core/xray_shade_catalog.dart';
import 'package:fl_clash/core/xray_subscription.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final panel = parseXraySubscription(
    File('test/fixtures/xray_happ.json').readAsStringSync(),
  ).single;
  const excluded = XrayServerConfig(
    name: '🇷🇺 Россия',
    protocol: 'vless',
    config: {
      'outbounds': [
        {
          'tag': 'ru',
          'protocol': 'vless',
          'settings': {'address': 'example.invalid', 'port': 443},
        },
      ],
    },
  );

  test(
    'headless and UI receive the same member probes and unchanged panel documents',
    () {
      final catalog =
          jsonDecode(
                xrayShadeCatalog(
                  [excluded, panel],
                  profileId: 42,
                  probeInterval: const Duration(seconds: 600),
                  probeUrl: 'https://example.invalid/204',
                  pingAlgorithm: PingAlgorithm.beautiful,
                  excluded: {'RU', 'CN'},
                ),
              )
              as Map;
      expect(catalog['profileId'], 42);
      expect(catalog['eligible'], [panel.name]);
      final entries = (catalog['entries'] as List).cast<Map>();
      expect(entries.where((item) => item['name'] == panel.name).length, 2);
      expect(entries.where((item) => item['name'] == excluded.name).length, 1);
      final documents = (catalog['documents'] as List).cast<Map>();
      final panelDocument = jsonDecode(
        documents.singleWhere((item) => item['name'] == panel.name)['document'],
      );
      expect(panelDocument['routing'], panel.config['routing']);
      expect(panelDocument['outbounds'], panel.config['outbounds']);
      expect(
        panelDocument['burstObservatory'],
        panel.config['burstObservatory'],
      );
      expect(catalog['url'].toString(), startsWith('portal-ping://beautiful'));
    },
  );

  test(
    'an empty eligible set is explicit rather than picking an excluded node',
    () {
      final catalog =
          jsonDecode(
                xrayShadeCatalog(
                  [excluded],
                  profileId: 42,
                  probeInterval: null,
                  probeUrl: 'https://example.invalid/204',
                  pingAlgorithm: PingAlgorithm.native,
                  excluded: {'RU'},
                ),
              )
              as Map;
      expect(catalog['eligible'], isEmpty);
      expect((catalog['documents'] as List), hasLength(1));
    },
  );
  test(
    'saved per-node exclusions override the initial country ban in the shade',
    () {
      final catalog =
          jsonDecode(
                xrayShadeCatalog(
                  [excluded, panel],
                  profileId: 42,
                  probeInterval: null,
                  probeUrl: 'https://example.invalid/204',
                  pingAlgorithm: PingAlgorithm.native,
                  excluded: const {},
                  excludedNames: {panel.name},
                ),
              )
              as Map;
      expect(catalog['eligible'], [excluded.name]);
      expect((catalog['documents'] as List), hasLength(2));
    },
  );

  final privateFixture = Platform.environment['PORTAL_PRIVATE_XRAY_FIXTURE'];
  test(
    'private panel catalog preserves every raw document and measures all fallback members',
    () {
      final servers = parseXraySubscription(
        File(privateFixture!).readAsStringSync(),
      );
      final catalog =
          jsonDecode(
                xrayShadeCatalog(
                  servers,
                  profileId: 42,
                  probeInterval: const Duration(seconds: 600),
                  probeUrl: 'https://example.invalid/204',
                  pingAlgorithm: PingAlgorithm.beautiful,
                  excluded: {'RU', 'CN'},
                ),
              )
              as Map;
      final documents = (catalog['documents'] as List).cast<Map>();
      expect(documents.length, servers.length);
      expect((catalog['entries'] as List).length, 2 * servers.length);
      for (final node in servers) {
        final stored = jsonDecode(
          documents.singleWhere((e) => e['name'] == node.name)['document'],
        );
        expect(stored, node.config);
      }
      expect((catalog['eligible'] as List).length, lessThan(servers.length));
    },
    skip: privateFixture == null,
  );
}
