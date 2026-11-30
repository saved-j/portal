import 'dart:convert';
import 'package:fl_clash/core/portal_document.dart';
import 'package:fl_clash/core/xray_measure.dart';
import 'package:fl_clash/core/xray_subscription.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const server = XrayServerConfig(
    name: 'Auto', description: '', protocol: 'vless', flag: '',
    config: {
      'inbounds': [{'port': 12345, 'protocol': 'socks'}],
      'outbounds': [
        {'tag': 'a', 'protocol': 'vless', 'settings': {}},
        {'tag': 'b', 'protocol': 'vless', 'settings': {}},
        {'tag': 'direct', 'protocol': 'freedom'},
      ],
      'routing': {
        'balancers': [{'tag': 'auto', 'selector': ['a', 'b'], 'strategy': {'type': 'random'}}],
        'rules': [{'network': 'tcp,udp', 'balancerTag': 'auto'}],
      },
    },
  );
  test('selected auto retains its balancer instead of becoming its first node', () {
    final built = portalChildDocument([server], selected: 'Auto');
    final config = jsonDecode(built) as Map;
    expect(config['routing']['balancers'][0]['tag'], 'auto');
    expect(config['routing']['rules'][0]['balancerTag'], 'auto');
    expect((config['outbounds'] as List).map((e) => e['tag']), containsAll(['a', 'b']));
  });
  test('auto delay times the members, never one forced first outbound', () {
    final built = measureConfig([server]);
    final config = jsonDecode(built.config) as Map;
    final outbounds = (config['outbounds'] as List).cast<Map>();
    // A cold balancer answers with its first member whatever that member's state; the sweep
    // asks the members themselves and keeps the fastest answer.
    expect(outbounds.map((o) => o['protocol']), isNot(contains('loopback')));
    final tags = outbounds.map((o) => '${o['tag']}').toSet();
    expect(built.entries.map((e) => e.tag).toSet(), {'node-0-0', 'node-0-1'});
    for (final entry in built.entries) {
      expect(tags, contains(entry.tag));
      expect(entry.name, 'Auto');
    }
  });
}
