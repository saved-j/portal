import 'package:fl_clash/core/auto_country_filter.dart';
import 'package:fl_clash/core/xray_subscription.dart';
import 'package:fl_clash/models/config.dart';
import 'package:flutter_test/flutter_test.dart';

XrayServerConfig server(String name, {String flag = ''}) => XrayServerConfig(
  name: name,
  flag: flag,
  protocol: 'vless',
  config: const {'outbounds': []},
);

void main() {
  test('flags and bounded multilingual names identify Russia and China', () {
    for (final name in [
      '🇷🇺 Россия',
      'Russia | TCP',
      'Российская Федерация',
      'Russie',
      'Rusia',
      'Russland',
      'ロシア',
      '俄罗斯',
      '러시아',
    ]) {
      expect(serverCountryCode(server(name)), 'RU', reason: name);
    }
    for (final name in [
      '🇨🇳 中国',
      'China | TCP',
      'Китай',
      'Chine',
      '中国',
      '中华人民共和国',
      '중국',
      '中国大陆',
    ]) {
      expect(serverCountryCode(server(name)), 'CN', reason: name);
    }
    expect(serverCountryCode(server('Moscow VPN', flag: '🇷🇺')), 'RU');
    expect(serverCountryCode(server('Shanghai VPN', flag: '🇨🇳')), 'CN');
  });

  test('country matching never uses a substring or a server description', () {
    for (final name in ['prussian', 'crusial', 'chinaware', '🇭🇰 Hong Kong']) {
      expect(
        serverCountryCode(server(name)),
        isNot(anyOf('RU', 'CN')),
        reason: name,
      );
    }
    expect(serverCountryCode(server('🇺🇸 Russia relay')), 'US');
    expect(serverCountryCode(server('🇭🇰 Hong Kong')), 'HK');
  });

  test(
    'the default excludes RU and CN but explicit settings may allow them',
    () {
      expect(AppSettingProps.fromJson({}).portalAutoExcludedCountries, [
        'RU',
        'CN',
      ]);
      expect(
        AppSettingProps.fromJson({
          'portalAutoExcludedCountries': <String>[],
        }).portalAutoExcludedCountries,
        isEmpty,
      );
      final nodes = [
        server('🇷🇺 Россия'),
        server('🇨🇳 China'),
        server('🇪🇪 Estonia'),
      ];
      expect(
        eligibleAutoServers(nodes, defaultExcludedCountries).map((s) => s.name),
        ['🇪🇪 Estonia'],
      );
      expect(eligibleAutoServers(nodes, {'CN'}).map((s) => s.name), [
        '🇷🇺 Россия',
        '🇪🇪 Estonia',
      ]);
      expect(
        eligibleAutoServers(nodes.take(2).toList(), defaultExcludedCountries),
        isEmpty,
      );
    },
  );

  test(
    'initial fallback skips exclusions but a remembered manual node is retained',
    () {
      final nodes = [
        server('🇷🇺 Россия'),
        server('🇨🇳 中国'),
        server('🇪🇪 Estonia'),
      ];
      expect(
        initialAutoServer(nodes, '', defaultExcludedCountries)?.name,
        '🇪🇪 Estonia',
      );
      expect(
        initialAutoServer(nodes, 'missing', defaultExcludedCountries)?.name,
        '🇪🇪 Estonia',
      );
      expect(
        initialAutoServer(nodes, '🇷🇺 Россия', defaultExcludedCountries)?.name,
        '🇪🇪 Estonia',
      );
      expect(
        initialAutoServer(
          nodes,
          '🇷🇺 Россия',
          defaultExcludedCountries,
          manual: true,
        )?.name,
        '🇷🇺 Россия',
      );
      expect(
        initialAutoServer(nodes.take(2).toList(), '', defaultExcludedCountries),
        isNull,
      );
    },
  );

  test(
    'saved per-node exclusion changes automatic first node but not a manual pick',
    () {
      final nodes = [server('🇪🇪 Estonia'), server('🇷🇺 Россия')];
      expect(
        initialAutoServer(
          nodes,
          '🇪🇪 Estonia',
          const {},
          excludedNames: {'🇪🇪 Estonia'},
        )?.name,
        '🇷🇺 Россия',
      );
      expect(
        initialAutoServer(
          nodes,
          '🇪🇪 Estonia',
          const {},
          excludedNames: {'🇪🇪 Estonia'},
          manual: true,
        )?.name,
        '🇪🇪 Estonia',
      );
    },
  );

  test('the editor lists discovered country flags and RU/CN defaults', () {
    final names = availableAutoCountries([
      server('🇪🇪 Estonia'),
      server('🇵🇱 Poland'),
      server('China'),
    ]);
    expect(names, containsAll(['RU', 'CN', 'EE', 'PL']));
  });
}
