import 'package:fl_clash/core/auto_node_exclusions.dart';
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
  group('read', () {
    test('no saved decision exists until the editor is saved once', () {
      const settings = AppSettingProps();
      expect(settings.portalAutoExcludedNodes, isEmpty);
      expect(portalAutoExcludedNodesFor(settings, 7), isNull);
      const withExclusions = AppSettingProps(
        portalAutoExcludedNodes: {
          '7': ['Amsterdam 01'],
        },
      );
      expect(
        portalAutoExcludedNodesFor(withExclusions, 7),
        ['Amsterdam 01'],
      );
      expect(portalAutoExcludedNodesFor(withExclusions, 8), isNull);
      expect(portalAutoExcludedNodesFor(withExclusions, null), isNull);
    });

    test('a saved empty list is a decision that allows every server', () {
      const settings = AppSettingProps(
        portalAutoExcludedNodes: {
          '7': <String>[],
        },
      );
      expect(portalAutoExcludedNodesFor(settings, 7), isEmpty);
    });

    test('decisions survive a JSON round trip per profile', () {
      const stored = {
        '7': ['Paris 01', 'Amsterdam 01'],
        '8': <String>[],
      };
      const settings = AppSettingProps(portalAutoExcludedNodes: stored);
      // The whole-settings round trip is lossy for unrelated legacy fields, so the
      // field's own json slice is what persistence reads and writes.
      final json = settings.toJson();
      expect(json['portalAutoExcludedNodes'], stored);
      final restored = AppSettingProps.fromJson({
        'portalAutoExcludedNodes': json['portalAutoExcludedNodes'],
      });
      expect(restored.portalAutoExcludedNodes, stored);
    });
  });

  group('decision', () {
    test('without a saved decision the country ban excludes its servers', () {
      const settings = AppSettingProps();
      expect(
        portalAutoServerExcluded(settings, 7, server('🇷🇺 Россия')),
        isTrue,
      );
      expect(
        portalAutoServerExcluded(settings, 7, server('Riga 01', flag: '🇱🇻')),
        isFalse,
      );
    });

    test('a saved list is the whole truth: a re-checked country row wins', () {
      const settings = AppSettingProps(
        portalAutoExcludedNodes: {
          '7': ['Tallinn 01'],
        },
      );
      // Tallinn was unchecked by hand; the RU row was re-checked: the country
      // ban no longer overrides the owner's checkbox.
      expect(
        portalAutoServerExcluded(
          settings,
          7,
          server('Tallinn 01', flag: '🇪🇪'),
        ),
        isTrue,
      );
      expect(
        portalAutoServerExcluded(settings, 7, server('🇷🇺 Россия')),
        isFalse,
      );
    });

    test('saving an empty list makes every server eligible, even RU and CN',
        () {
      const settings = AppSettingProps(
        portalAutoExcludedNodes: {
          '7': <String>[],
        },
      );
      expect(
        portalAutoServerExcluded(settings, 7, server('🇷🇺 Россия')),
        isFalse,
      );
      expect(
        portalAutoServerExcluded(settings, 7, server('🇨🇳 China')),
        isFalse,
      );
    });

    test('a decision on one profile never leaks to another', () {
      const settings = AppSettingProps(
        portalAutoExcludedNodes: {
          '7': ['Tallinn 01'],
        },
      );
      // Profile 8 has no saved decision: its country ban still applies.
      expect(
        portalAutoServerExcluded(settings, 8, server('🇷🇺 Россия')),
        isTrue,
      );
      expect(
        portalAutoServerExcluded(
          settings,
          8,
          server('Tallinn 01', flag: '🇪🇪'),
        ),
        isFalse,
      );
    });

    test('the merged exclusion view carries either countries or saved names',
        () {
      expect(
        portalAutoExclusion(const AppSettingProps(), 7).countries,
        {'RU', 'CN'},
      );
      const saved = AppSettingProps(
        portalAutoExcludedNodes: {
          '7': ['Tallinn 01'],
        },
      );
      expect(portalAutoExclusion(saved, 7).servers, {'Tallinn 01'});
      expect(portalAutoExclusion(saved, 7).countries, isEmpty);
    });
  });

  group('editor seed', () {
    test('the first editor starts with the country-ban servers unchecked', () {
      final servers = [
        server('🇷🇺 Россия'),
        server('🇨🇳 China'),
        server('Riga 01', flag: '🇱🇻'),
      ];
      expect(
        initialAutoExcludedNodes(const AppSettingProps(), 7, servers),
        ['🇷🇺 Россия', '🇨🇳 China'],
      );
    });

    test('a cleared country ban starts every row checked', () {
      const settings = AppSettingProps(portalAutoExcludedCountries: []);
      expect(
        initialAutoExcludedNodes(settings, 7, [server('🇷🇺 Россия')]),
        isEmpty,
      );
    });

    test('a saved list is the editor seed, untouched by the country ban', () {
      const settings = AppSettingProps(
        portalAutoExcludedNodes: {
          '7': ['Tallinn 01'],
        },
      );
      final servers = [
        server('🇷🇺 Россия'),
        server('Tallinn 01', flag: '🇪🇪'),
      ];
      expect(initialAutoExcludedNodes(settings, 7, servers), ['Tallinn 01']);
    });
  });

  group('working copy', () {
    test('toggling adds and removes a name without persisting', () {
      const working = <String, List<String>>{};
      final added = toggleAutoNodeExclusion(working, 7, 'Paris 01');
      expect(added['7'], ['Paris 01']);
      // The caller's working copy is untouched: the toggle returns a new map.
      expect(working, isEmpty);
      final removed = toggleAutoNodeExclusion(added, 7, 'Paris 01');
      // The profile key stays: an empty list is the "everything checked" decision.
      expect(removed['7'], isEmpty);
    });

    test('toggling one profile never touches another profile', () {
      const working = {
        '7': ['Paris 01'],
      };
      final updated = toggleAutoNodeExclusion(working, 8, 'London 01');
      expect(updated['7'], ['Paris 01']);
      expect(updated['8'], ['London 01']);
    });

    test('the working copy keeps names unique and sorted', () {
      var working = <String, List<String>>{};
      working = toggleAutoNodeExclusion(working, 7, 'Berlin 02');
      working = toggleAutoNodeExclusion(working, 7, 'Amsterdam 01');
      expect(working['7'], ['Amsterdam 01', 'Berlin 02']);
      // A name toggled off and back on appears exactly once.
      working = toggleAutoNodeExclusion(working, 7, 'Berlin 02');
      working = toggleAutoNodeExclusion(working, 7, 'Berlin 02');
      expect(working['7'], ['Amsterdam 01', 'Berlin 02']);
    });

    test('a profile without an id uses the shared zero key', () {
      final updated = toggleAutoNodeExclusion(const {}, null, 'Xray One');
      expect(updated['0'], ['Xray One']);
    });
  });

  group('save', () {
    test('saving commits one profile and leaves the original settings alone',
        () {
      const settings = AppSettingProps();
      final saved = withPortalAutoExcludedNodes(settings, 7, ['Paris 01']);
      expect(settings.portalAutoExcludedNodes, isEmpty);
      expect(saved.portalAutoExcludedNodes['7'], ['Paris 01']);
    });

    test('saving an empty list persists the allow-everything decision', () {
      final saved = withPortalAutoExcludedNodes(const AppSettingProps(), 7, []);
      expect(portalAutoExcludedNodesFor(saved, 7), isEmpty);
      expect(
        portalAutoServerExcluded(saved, 7, server('🇷🇺 Россия')),
        isFalse,
      );
    });
  });

  group('manual eligibility', () {
    test('an excluded server stays eligible for a manual pick', () {
      final node = server('Tallinn 01', flag: '🇪🇪');
      const settings = AppSettingProps(
        portalAutoExcludedNodes: {
          '7': ['Tallinn 01'],
        },
      );
      expect(portalAutoServerEligible(settings, 7, node), isFalse);
      expect(
        portalAutoServerEligible(settings, 7, node, manualPick: true),
        isTrue,
      );
      final russian = server('🇷🇺 Россия');
      expect(
        portalAutoServerEligible(const AppSettingProps(), 7, russian),
        isFalse,
      );
      expect(
        portalAutoServerEligible(
          const AppSettingProps(),
          7,
          russian,
          manualPick: true,
        ),
        isTrue,
      );
    });
  });

  group('simple portal intro', () {
    test('the intro flag is off by default and separate from the general tour',
        () {
      const settings = AppSettingProps();
      expect(settings.portalSimpleIntroSeen, isFalse);
      expect(settings.tutorialSeen, isFalse);
      // Marking the general tour complete never marks the simple intro seen.
      expect(
        settings.copyWith(tutorialSeen: true).portalSimpleIntroSeen,
        isFalse,
      );
    });

    test('the intro flag survives a JSON round trip', () {
      final json = const AppSettingProps(
        portalSimpleIntroSeen: true,
      ).toJson();
      expect(json['portalSimpleIntroSeen'], isTrue);
      final restored = AppSettingProps.fromJson({
        'portalSimpleIntroSeen': true,
      });
      expect(restored.portalSimpleIntroSeen, isTrue);
      expect(AppSettingProps.fromJson({}).portalSimpleIntroSeen, isFalse);
    });
  });
}
