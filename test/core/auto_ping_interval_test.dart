import 'package:fl_clash/common/constant.dart' show defaultTestUrl;
import 'package:fl_clash/core/auto_ping_interval.dart';
import 'package:flutter_test/flutter_test.dart';

/// An explicit owner interval overrides the subscription's period. Passing null
/// preserves the subscription's settings for "as in the subscription".
void main() {
  Map<String, dynamic> document(List<Map<String, dynamic>> groups) => {
    'proxy-groups': groups,
  };

  test('a url-test with interval 0 takes the owner period', () {
    final doc = document([
      {'name': 'Auto', 'type': 'url-test', 'interval': 0},
    ]);
    expect(applyAutoPingInterval(doc, 90), 1);
    expect(doc['proxy-groups'][0]['interval'], 90);
  });

  test('a url-test without an interval takes it too', () {
    final doc = document([
      {'name': 'Auto', 'type': 'url-test'},
    ]);
    expect(applyAutoPingInterval(doc, 60), 1);
    expect(doc['proxy-groups'][0]['interval'], 60);
  });

  test('the selected period overrides the subscription group interval', () {
    final doc = document([
      {'name': 'Auto', 'type': 'url-test', 'interval': 180, 'lazy': true},
    ]);
    expect(applyAutoPingInterval(doc, 60), 1);
    expect(doc['proxy-groups'][0]['interval'], 60);
    // The subscription's lazy flag is preserved: the owner overrides the period, not lazy.
    expect(doc['proxy-groups'][0]['lazy'], true);
  });

  test('a use group applies the selected period to its native provider', () {
    final doc = {
      'proxy-groups': [
        {
          'name': 'Auto',
          'type': 'url-test',
          'use': ['nodes'],
          'interval': 300,
        },
      ],
      'proxy-providers': {
        'nodes': {
          'type': 'inline',
          'payload': <Object>[],
          'health-check': {
            'enable': false,
            'url': 'https://example.test/native',
            'interval': 300,
            'lazy': true,
          },
        },
      },
    };
    expect(applyAutoPingInterval(doc, 60), 2);
    final group = (doc['proxy-groups'] as List).single as Map;
    final provider = (doc['proxy-providers'] as Map)['nodes'] as Map;
    final health = provider['health-check'] as Map;
    expect(group['interval'], 60);
    expect(group.containsKey('lazy'), false);
    expect(group.containsKey('url'), false);
    expect(health, containsPair('url', 'https://example.test/native'));
    expect(health, containsPair('enable', true));
    expect(health, containsPair('interval', 60));
    expect(health, containsPair('lazy', true));
  });

  test('a provider without a health-check gets the engine default URL', () {
    final doc = {
      'proxy-groups': [
        {
          'name': 'Auto',
          'type': 'url-test',
          'use': ['nodes'],
        },
      ],
      'proxy-providers': {
        'nodes': {'type': 'inline', 'payload': <Object>[]},
      },
    };
    expect(applyAutoPingInterval(doc, 60), 2);
    final health =
        ((doc['proxy-providers'] as Map)['nodes'] as Map)['health-check']
            as Map;
    expect(health['url'], defaultTestUrl);
    expect(health['enable'], true);
    expect(health['interval'], 60);
    expect(health.containsKey('lazy'), false);
  });

  test('a select group is left alone: it has no clock', () {
    final doc = document([
      {'name': 'Choice', 'type': 'select'},
    ]);
    expect(applyAutoPingInterval(doc, 60), 0);
    expect(doc['proxy-groups'][0].containsKey('interval'), isFalse);
  });

  test('fallback and load-balance are timed groups as well', () {
    final doc = document([
      {'name': 'A', 'type': 'fallback', 'interval': 0},
      {'name': 'B', 'type': 'load-balance', 'interval': '0'},
    ]);
    expect(applyAutoPingInterval(doc, 120), 2);
    expect(doc['proxy-groups'][0]['interval'], 120);
    expect(doc['proxy-groups'][1]['interval'], 120);
  });

  test('no opinion changes nothing', () {
    final doc = document([
      {'name': 'Auto', 'type': 'url-test', 'interval': 0},
    ]);
    expect(applyAutoPingInterval(doc, null), 0);
    expect(doc['proxy-groups'][0]['interval'], 0);
  });

  test('as in subscription preserves provider and group timing', () {
    final doc = {
      'proxy-groups': [
        {'name': 'Auto', 'type': 'url-test', 'interval': 180, 'lazy': true},
      ],
      'proxy-providers': {
        'nodes': {
          'health-check': {'enable': true, 'interval': 180, 'lazy': true},
        },
      },
    };
    expect(applyAutoPingInterval(doc, null), 0);
    expect((doc['proxy-groups'] as List).single, containsPair('interval', 180));
    expect(
      ((doc['proxy-providers'] as Map)['nodes'] as Map)['health-check'],
      containsPair('interval', 180),
    );
  });

  test('zero is never written, even if it is asked for', () {
    final doc = document([
      {'name': 'Auto', 'type': 'url-test', 'interval': 0},
    ]);
    expect(applyAutoPingInterval(doc, 0), 0);
    expect(doc['proxy-groups'][0]['interval'], 0);
  });
}
