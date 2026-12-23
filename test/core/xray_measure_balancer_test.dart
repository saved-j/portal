import 'dart:convert';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/core/portal_document.dart';
import 'package:fl_clash/core/xray_measure.dart';
import 'package:fl_clash/core/xray_subscription.dart';
import 'package:flutter_test/flutter_test.dart';

/// A balancer server as a panel writes it: four member outbounds and one
/// leastLoad balancer that picks between them.
const balancerServer = XrayServerConfig(
  name: 'Auto',
  description: '',
  protocol: 'vless',
  flag: '',
  config: {
    'inbounds': [
      {'port': 12345, 'protocol': 'socks'},
    ],
    'outbounds': [
      {'tag': 'auto', 'protocol': 'vless', 'settings': {}},
      {'tag': 'auto-2', 'protocol': 'vless', 'settings': {}},
      {'tag': 'auto-3', 'protocol': 'vless', 'settings': {}},
      {'tag': 'direct', 'protocol': 'freedom'},
      {'tag': 'block', 'protocol': 'blackhole'},
    ],
    'routing': {
      'balancers': [
        {
          'tag': 'AutoEU',
          'selector': ['auto'],
          'strategy': {
            'type': 'leastLoad',
            'settings': {
              'maxRTT': '1s',
              'expected': 2,
              'baselines': ['1s'],
            },
          },
          'fallbackTag': 'direct',
        },
      ],
      'rules': [
        {'network': 'tcp,udp', 'balancerTag': 'AutoEU'},
      ],
    },
    'burstObservatory': {
      'subjectSelector': ['auto'],
      'pingConfig': {
        'destination': 'http://www.gstatic.com/generate_204',
        'interval': '20s',
        'timeout': '3s',
        'sampling': 1,
      },
    },
  },
);

const plainServer = XrayServerConfig(
  name: 'Finland',
  description: '',
  protocol: 'vless',
  flag: '',
  config: {
    'outbounds': [
      {'tag': 'node', 'protocol': 'vless', 'settings': {}},
    ],
  },
);

void main() {
  test(
    'AutoEU remains a default balancer with three prefix-selected members',
    () {
      expect(xrayBalancerTag(balancerServer.config), 'AutoEU');
      expect(
        balancerMembers(
          balancerServer.config,
          'AutoEU',
        ).map((node) => node['tag']),
        ['auto', 'auto-2', 'auto-3'],
      );
    },
  );

  test('native child preserves burst observer and creates no probe copies', () {
    final document = jsonDecode(
      portalChildDocument(
        [plainServer],
        selected: plainServer.name,
        probeInterval: const Duration(seconds: 120),
      ),
    );
    expect(document['burstObservatory'], {
      'subjectSelector': ['node:'],
      'pingConfig': {
        'destination': 'https://www.gstatic.com/generate_204',
        'interval': '120s',
        'timeout': '5s',
        'sampling': 3,
        'httpMethod': 'HEAD',
      },
    });
    expect((document['outbounds'] as List).map((o) => o['tag']), [
      'node:Finland',
      'portal-selected',
      'portal-direct',
      'portal-blocked',
    ]);
    expect(
      (document['outbounds'] as List).any((o) => o.containsKey('mux')),
      isFalse,
    );
    expect(
      jsonDecode(
        portalChildDocument([balancerServer], selected: 'Auto'),
      )['outbounds'],
      balancerServer.config['outbounds'],
    );
  });

  test('panel-owned alternatives do not rewrite its routing or native observer', () {
    for (final algorithm in [PingAlgorithm.beautiful, PingAlgorithm.normal]) {
      final document = jsonDecode(
        portalChildDocument(
          [balancerServer, plainServer],
          selected: 'Auto',
          probeInterval: const Duration(seconds: 120),
          probeUrl: 'http://test.example:8080/204',
          pingAlgorithm: algorithm,
        ),
      );
      expect(document, balancerServer.config);
      expect(document['burstObservatory']['pingConfig']['interval'], '20s');
      expect(
        portalChildDocument([balancerServer], selected: 'Auto', pingAlgorithm: algorithm),
        portalChildDocument([balancerServer], selected: 'Auto'),
      );
    }
  });

  test('manual and scheduled HTTPing preserve the outbound mux', () {
    const server = XrayServerConfig(
      name: 'Mux',
      description: '',
      protocol: 'socks',
      flag: '',
      config: {
        'outbounds': [
          {
            'tag': 'proxy',
            'protocol': 'socks',
            'mux': {'enabled': true},
            'settings': {},
          },
        ],
      },
    );
    for (final method in PingAlgorithm.values) {
      final config = jsonDecode(measureConfig([server]).config);
      expect(config['outbounds'][0]['mux']['enabled'], isTrue);
      final child = jsonDecode(
        portalChildDocument(
          [server],
          selected: 'Mux',
          pingAlgorithm: method,
          probeInterval: const Duration(seconds: 120),
        ),
      );
      expect(child['outbounds'][0]['mux']['enabled'], isTrue);
    }
  });

  group('a balancer is measured by its members', () {
    test('an unmeasurable balancer does not drop later ordinary rows', () {
      const empty = XrayServerConfig(
        name: 'Empty',
        description: '',
        protocol: 'vless',
        flag: '',
        config: {
          'outbounds': [
            {'tag': 'direct', 'protocol': 'freedom'},
          ],
          'routing': {
            'balancers': [
              {
                'tag': 'Auto',
                'selector': ['missing'],
              },
            ],
            'rules': [
              {'balancerTag': 'Auto'},
            ],
          },
        },
      );
      final built = measureConfig([empty, plainServer]);
      expect(built.entries.map((e) => e.name), ['Finland']);
      expect(
        jsonDecode(built.config)['outbounds'],
        isNot(contains(predicate<Map>((o) => o['protocol'] == 'loopback'))),
      );
    });

    test('duplicate ordinary names are not folded into one delay', () {
      final built = measureConfig([plainServer, plainServer]);
      expect(built.entries, isEmpty);
      expect(
        portalNameForTag([plainServer, plainServer], 'node:Finland'),
        isNull,
      );
    });
    test('every selectable member gets its own tag, no loopback is built', () {
      final built = measureConfig([balancerServer]);
      final config = jsonDecode(built.config) as Map;
      final outbounds = (config['outbounds'] as List).cast<Map>();
      final protocols = outbounds.map((o) => o['protocol']).toList();

      expect(
        protocols,
        isNot(contains('loopback')),
        reason:
            'a cold balancer picks its first member; the sweep must not ask it',
      );
      expect(built.entries.map((e) => e.name).toSet(), {'Auto'});

      final tags = outbounds.map((o) => '${o['tag']}').toSet();
      for (final entry in built.entries) {
        expect(
          tags,
          contains(entry.tag),
          reason:
              'the entry must name an outbound the document actually carries',
        );
      }
      expect(
        built.entries.length,
        3,
        reason: 'auto, auto-2 and auto-3 are the balancer selector\'s members',
      );
    });

    test('a mixed list fits in one document, with unique tags', () {
      final built = measureConfig([balancerServer, plainServer]);
      final config = jsonDecode(built.config) as Map;
      final tags = (config['outbounds'] as List)
          .cast<Map>()
          .map((o) => '${o['tag']}')
          .toList();

      expect(built.entries.map((e) => e.name).toSet(), {'Auto', 'Finland'});
      expect(tags.toSet().length, tags.length, reason: 'tags must not collide');
      expect(
        config['inbounds'],
        anyOf(isNull, isEmpty),
        reason: 'the measurement document must not open a listener',
      );
      for (final entry in built.entries) {
        expect(tags, contains(entry.tag));
      }
    });

    test('the row carries the fastest member, not the first one', () {
      final entries = [
        (name: 'Auto', tag: 'm1'),
        (name: 'Auto', tag: 'm2'),
        (name: 'Auto', tag: 'm3'),
        (name: 'Finland', tag: 'f'),
      ];
      final rows = [
        const MeasuredNode(tag: 'm1', delay: null, error: 'closed pipe'),
        const MeasuredNode(tag: 'm2', delay: null, error: 'timeout'),
        const MeasuredNode(tag: 'm3', delay: 214),
        const MeasuredNode(tag: 'f', delay: null, error: 'timeout'),
      ];

      final best = bestMeasured(entries, rows);

      expect(
        best['Auto'],
        214,
        reason: 'a dead first member must not turn the group row into an error',
      );
      expect(best['Finland'], isNull);
      expect(
        bestMeasured(entries, [
          const MeasuredNode(tag: 'm1', delay: null),
          const MeasuredNode(tag: 'm2', delay: null),
          const MeasuredNode(tag: 'm3', delay: null),
        ])['Auto'],
        isNull,
        reason:
            'a group with no responding configured member has no measured member RTT',
      );
    });

    test('a group split across two requests keeps its fastest member', () {
      final tally = <String, int?>{};
      mergeBest(tally, {'Auto': 420});
      mergeBest(tally, {'Auto': 180});
      mergeBest(tally, {'Auto': null});
      expect(tally['Auto'], 180);

      final blank = <String, int?>{};
      mergeBest(blank, {'Auto': null});
      mergeBest(blank, {'Auto': 90});
      expect(
        blank['Auto'],
        90,
        reason: 'an answer still arrives after a blank batch',
      );
    });
  });

  group('the child document preserves the panel balancer and its probe', () {
    test('the subscription retains its own HTTP destination', () {
      final built = portalChildDocument(
        [balancerServer],
        selected: 'Auto',
        probeUrl: 'https://example.test/generate_204',
      );
      final config = jsonDecode(built) as Map;
      expect(config, balancerServer.config);
      expect(config['routing']['balancers'][0]['fallbackTag'], 'direct');
      expect(
        config['burstObservatory']['pingConfig']['destination'],
        'http://www.gstatic.com/generate_204',
      );
    });

    test('restart does not replace the subscription probe URL', () {
      final restarted = portalRestartChildDocument(
        [balancerServer],
        selected: 'Auto',
        probeUrl: 'https://probe.example/204',
      );
      expect(jsonDecode(restarted), balancerServer.config);
    });
  });
}
