import 'dart:convert';
import 'dart:io';

import 'package:fl_clash/core/portal_document.dart';
import 'package:fl_clash/core/xray_measure.dart';
import 'package:fl_clash/core/xray_subscription.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final fixture = File('test/fixtures/xray_happ.json').readAsStringSync();
  final server = parseXraySubscription(fixture).single;

  test(
    'selected Happ fallback document keeps the panel routing and observer when AUTO is off',
    () {
      final child =
          jsonDecode(portalChildDocument([server], selected: server.name))
              as Map<String, dynamic>;

      expect(child['routing'], server.config['routing']);
      expect(child['outbounds'], server.config['outbounds']);
      expect(child['burstObservatory'], server.config['burstObservatory']);
    },
  );

  test('Happ reserve measurement asks the panel fallback tier members', () {
    final measured = measureConfig([server]);
    final outbounds = (jsonDecode(measured.config)['outbounds'] as List)
        .cast<Map>();

    expect(measured.entries, [
      (name: server.name, tag: 'node-0-0'),
      (name: server.name, tag: 'node-0-1'),
    ]);
    expect(outbounds.take(2).map((outbound) => outbound['tag']), [
      'node-0-0',
      'node-0-1',
    ]);
    expect(outbounds.take(2).map((outbound) => outbound['protocol']), [
      'vless',
      'vless',
    ]);
  });

  test(
    'a config without a real fallback keeps the app-owned AUTO document',
    () {
      final config =
          jsonDecode(jsonEncode(server.config)) as Map<String, dynamic>;
      final routing = config['routing'] as Map;
      (routing['balancers'] as List).first.remove('fallbackTag');
      final plain = XrayServerConfig(
        name: server.name,
        config: config,
        protocol: server.protocol,
      );
      expect(xrayHasPanelFallback(config), isFalse);
      expect(xrayPanelReserveBalancerTag(config), isNull);

      final child =
          jsonDecode(
                portalChildDocument(
                  [plain],
                  selected: plain.name,
                  probeInterval: const Duration(seconds: 600),
                ),
              )
              as Map;
      expect(child['routing']['balancers'], isNull);
      expect(child['burstObservatory']['pingConfig']['interval'], '600s');
      expect(measureConfig([plain]).entries.length, 1);
    },
  );

  test('Android tunnel adapter keeps panel-owned IP routes', () {
    final source = File(
      'android/app/src/main/kotlin/com/follow/clashx/plugins/XrayPlugin.kt',
    ).readAsStringSync();
    final detector = source.split('private fun isDirectDnsRule(').last
        .split('private fun isTunnelDnsRule(').first;
    // A broad IP-only shortcut erased tier1 balancer routing and direct geo-IP
    // exclusions in every panel document. Only Portal's exact DNS rule may go.
    expect(
      detector,
      isNot(contains('rule.optJSONArray("inboundTag") == null &&')),
    );
  });

  final privateFixture = Platform.environment['PORTAL_PRIVATE_XRAY_FIXTURE'];
  test(
    'all private Happ documents keep their own fallback and native clock',
    () {
      final servers = parseXraySubscription(
        File(privateFixture!).readAsStringSync(),
      );
      expect(servers.length, 26);
      for (final item in servers) {
        expect(xrayHasPanelFallback(item.config), isTrue);
        expect(xrayPanelReserveBalancerTag(item.config), 'tier2');
        final child = jsonDecode(
          portalChildDocument(
            servers,
            selected: item.name,
            pingAlgorithm: PingAlgorithm.beautiful,
            probeInterval: const Duration(seconds: 600),
          ),
        );
        expect(child, item.config);
        expect(child['burstObservatory']['pingConfig']['interval'], '20s');
      }
      expect(measureConfig(servers).entries.length, 52);
    },
    skip: privateFixture == null,
  );
}
