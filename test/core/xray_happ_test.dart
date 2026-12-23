import 'dart:convert';
import 'dart:io';

import 'package:fl_clash/core/portal_document.dart';
import 'package:fl_clash/core/xray_measure.dart';
import 'package:fl_clash/core/xray_subscription.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Happ's two-tier fallback layout, with synthetic credentials and helper hosts.
  final body = File('test/fixtures/xray_happ.json').readAsStringSync();
  late XrayServerConfig server;
  late Map<String, dynamic> config;
  late Map routing;

  setUp(() {
    server = parseXraySubscription(body).single;
    config = server.config;
    routing = config['routing'] as Map;
  });

  test('Happ fallback tiers do not turn a single server into a balancer', () {
    expect(server.name, '🇪🇪 Эстония');
    expect(server.address, 'ee.bb008.co.uk');
    expect(server.port, 443);
    expect(server.protocol, 'xhttp/tls/vless');
    expect(server.description, 'Максимальная скорость');
    expect(server.described, isTrue);
    expect(xrayBalancerTag(config), isNull);
  });

  test('Happ reserve measurement asks the configured fallback members', () {
    final measured = measureConfig([server]);
    expect(measured.entries, [
      (name: server.name, tag: 'node-0-0'),
      (name: server.name, tag: 'node-0-1'),
    ]);
    final outbounds = (jsonDecode(measured.config)['outbounds'] as List).cast<Map>();
    expect(outbounds.take(2).map((outbound) => outbound['tag']), [
      'node-0-0',
      'node-0-1',
    ]);
    expect(xrayPanelReserveBalancerTag(config), 'tier2');
  });

  for (final algorithm in PingAlgorithm.values) {
    for (final interval in [null, const Duration(seconds: 120)]) {
      test('Happ child preserves its own route and clock (${algorithm.name}, $interval)', () {
        final child = jsonDecode(
          portalChildDocument(
            [server],
            selected: server.name,
            pingAlgorithm: algorithm,
            probeInterval: interval,
          ),
        ) as Map;
        expect(child, config);
        expect(child['routing']['balancers'][0]['fallbackTag'], 'loop-to-fb');
        expect(
          child['burstObservatory']['pingConfig']['interval'],
          config['burstObservatory']['pingConfig']['interval'],
        );
      });
    }
  }

  group('default route classification', () {
    test('chooses the catch-all balancer instead of from-loop-fb', () {
      routing['balancers'][0]['selector'] = ['proxy', 'fb1'];
      expect(xrayBalancerTag(config), 'tier1');
    });

    test('a fallback-only balancer is not the default route', () {
      (routing['rules'] as List).removeLast();
      expect(xrayBalancerTag(config), isNull);
    });

    test('the first catch-all wins even if a later one is a balancer', () {
      (routing['rules'] as List).insert(1, {
        'network': 'tcp,udp',
        'outboundTag': 'proxy',
      });
      routing['balancers'][0]['selector'] = ['proxy', 'fb1'];
      expect(xrayBalancerTag(config), isNull);
    });

    for (final network in [null, '', 'tcp,udp', 'udp,tcp', 'tcp, udp']) {
      test('accepts an unrestricted network: $network', () {
        routing['balancers'][0]['selector'] = ['proxy', 'fb1'];
        routing['rules'][1]['network'] = network;
        expect(xrayBalancerTag(config), 'tier1');
      });
    }

    test('empty matchers and routing metadata do not restrict the default', () {
      routing['balancers'][0]['selector'] = ['proxy', 'fb1'];
      (routing['rules'][1] as Map).addAll(<String, dynamic>{
        'ruleTag': 'default',
        'domainMatcher': 'hybrid',
        'inboundTag': [],
        'domain': [],
        'ip': [],
        'port': '',
        'source': null,
        'attrs': {},
      });
      expect(xrayBalancerTag(config), 'tier1');
    });

    final conditions = <String, Object>{
      'inboundTag': ['socks-in'],
      'domain': ['full:example.test'],
      'ip': ['10.0.0.0/8'],
      'port': '443',
      'source': ['127.0.0.1'],
      'sourcePort': '12345',
      'user': ['user@example.test'],
      'protocol': ['http'],
      'attrs': "attrs[':method'] == 'GET'",
    };
    for (final condition in conditions.entries) {
      test('a ${condition.key} match is not a catch-all', () {
        routing['balancers'][0]['selector'] = ['proxy', 'fb1'];
        routing['rules'][1][condition.key] = condition.value;
        expect(xrayBalancerTag(config), isNull);
      });
    }
    for (final network in ['tcp', 'udp']) {
      test('a $network-only route is not a catch-all', () {
        routing['balancers'][0]['selector'] = ['proxy', 'fb1'];
        routing['rules'][1]['network'] = network;
        expect(xrayBalancerTag(config), isNull);
      });
    }

    test('selector prefixes count each real outbound once', () {
      routing['balancers'][0]['selector'] = ['prox', 'proxy'];
      expect(xrayBalancerTag(config), isNull);
      routing['balancers'][0]['selector'] = ['fb'];
      expect(xrayBalancerTag(config), 'tier1');
      expect(balancerMembers(config, 'tier1').map((member) => member['tag']), [
        'fb1',
        'fb2',
        'fb3',
      ]);
    });

    test('a real fallback proxy does not expand the default selector', () {
      routing['balancers'][0]['fallbackTag'] = 'fb3';
      expect(xrayBalancerTag(config), isNull);
    });

    for (final protocol in ['freedom', 'blackhole', 'dns', 'loopback']) {
      test('$protocol does not count as a second proxy member', () {
        (config['outbounds'] as List).add({
          'tag': 'proxy-helper',
          'protocol': protocol,
        });
        expect(xrayBalancerTag(config), isNull);
      });
    }

    test('missing balancer or members does not classify as a balancer', () {
      routing['balancers'][0]['selector'] = ['missing'];
      expect(xrayBalancerTag(config), isNull);
      routing['rules'][1]['balancerTag'] = 'missing';
      expect(xrayBalancerTag(config), isNull);
    });
  });
}
