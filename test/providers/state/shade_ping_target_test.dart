import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/state.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('shadePingTargets', () {
    final nodes = [
      const Proxy(name: 'node-1', type: 'ss'),
      const Proxy(name: 'node-2', type: 'ss'),
    ];

    test('measures the resolved leaf when the route is a plain node', () {
      final target = shadePingTargets(
        Mode.rule,
        'node-1',
        'node-1',
        groups: const [],
        selectedMap: const {},
      );
      expect(target.servers, ['node-1']);
      expect(target.urlTestGroup, isEmpty);
    });

    test('re-picks the URLTest group when the route resolves through one', () {
      final groups = [
        Group(
          type: GroupType.URLTest,
          name: 'Auto',
          now: 'node-1',
          all: nodes,
        ),
      ];
      final target = shadePingTargets(
        Mode.rule,
        'Auto',
        'node-1',
        groups: groups,
        selectedMap: const {},
      );
      expect(target.urlTestGroup, 'Auto');
      expect(target.servers, ['node-1']);
    });

    test('routes a pinned URLTest group natively to re-measure, not re-pick, its members', () {
      final groups = [
        Group(
          type: GroupType.URLTest,
          name: 'Auto',
          now: 'node-2',
          fixed: 'node-2',
          all: nodes,
        ),
      ];
      final target = shadePingTargets(
        Mode.rule,
        'Auto',
        'node-2',
        groups: groups,
        selectedMap: const {},
      );
      // A pinned group is still routed natively: the core re-measures every
      // member and preserves the owner's pin (Measured=true, Repicked=false),
      // so the shade never re-picks over it and never pings a single leaf
      // instead.
      expect(target.urlTestGroup, 'Auto');
      expect(target.servers, ['node-2']);
    });

    test('walks a selector to its URLTest pick', () {
      final groups = [
        Group(
          type: GroupType.Selector,
          name: 'Filter',
          now: 'Auto',
          all: const [Proxy(name: 'Auto', type: 'url-test')],
        ),
        Group(
          type: GroupType.URLTest,
          name: 'Auto',
          now: 'node-1',
          all: nodes,
        ),
      ];
      final target = shadePingTargets(
        Mode.rule,
        'Filter',
        'node-1',
        groups: groups,
        selectedMap: const {'Filter': 'Auto'},
      );
      expect(target.urlTestGroup, 'Auto');
    });

    test('walks a selector to a pinned URLTest pick and routes it natively', () {
      final groups = [
        const Group(
          type: GroupType.Selector,
          name: 'Filter',
          now: 'Auto',
          all: [Proxy(name: 'Auto', type: 'url-test')],
        ),
        Group(
          type: GroupType.URLTest,
          name: 'Auto',
          now: 'node-2',
          fixed: 'node-2',
          all: nodes,
        ),
      ];
      final target = shadePingTargets(
        Mode.rule,
        'Filter',
        'node-2',
        groups: groups,
        selectedMap: const {'Filter': 'Auto'},
      );
      // The pin only stops the core from re-picking; it does not demote the
      // route back to a single resolved leaf.
      expect(target.urlTestGroup, 'Auto');
      expect(target.servers, ['node-2']);
    });

    test('is empty in global mode', () {
      final target = shadePingTargets(
        Mode.global,
        'node-1',
        'node-1',
        groups: const [],
        selectedMap: const {},
      );
      expect(target.servers, isEmpty);
      expect(target.urlTestGroup, isEmpty);
    });
  });

  test('two selectors pointing at each other are not an infinite walk', () {
    final groups = [
      const Group(
        type: GroupType.Selector,
        name: 'A',
        now: 'B',
        all: [Proxy(name: 'B', type: 'select')],
      ),
      const Group(
        type: GroupType.Selector,
        name: 'B',
        now: 'A',
        all: [Proxy(name: 'A', type: 'select')],
      ),
    ];
    expect(
      shadeUrlTestGroupOf('A', groups, const {'A': 'B', 'B': 'A'}),
      isNull,
    );
  });

  test('shade server line names the selected filter before its route', () {
    expect(
      shadeServerLine(
        mode: Mode.rule,
        filterName: 'Chosen filter',
        mark: '🇰🇷',
        serverLine: 'Auto - selected-node',
      ),
      '🇰🇷 Chosen filter · Auto - selected-node',
    );
    expect(
      shadeServerLine(
        mode: Mode.rule,
        filterName: 'Chosen filter',
        mark: '',
        serverLine: 'DIRECT',
      ),
      'Chosen filter · DIRECT',
    );
    expect(
      shadeServerLine(
        mode: Mode.global,
        filterName: 'Chosen filter',
        mark: '',
        serverLine: 'selected-node',
      ),
      'selected-node',
    );
  });

  test('SharedState round-trips the URLTest group the Android shade re-picks', () {
    const state = SharedState(
      stopTip: 'stop',
      startTip: 'start',
      localNetworkTip: 'tip',
      currentProfileName: 'profile',
      stopText: 'Stop',
      pingServers: ['node-1'],
      pingGroup: 'Auto',
    );
    final json = state.toJson();
    expect(json['pingGroup'], 'Auto');
    expect(SharedState.fromJson(json).pingGroup, 'Auto');
  });

  test('SharedState round-trips the explicit next-action flag and failure text', () {
    const state = SharedState(
      stopTip: 'stop',
      startTip: 'start',
      localNetworkTip: 'tip',
      currentProfileName: 'profile',
      stopText: 'Stop',
      nextAction: true,
      pingFailedText: 'Сбой',
    );
    final json = state.toJson();
    expect(json['nextAction'], isTrue);
    expect(json['pingFailedText'], 'Сбой');
    expect(SharedState.fromJson(json).nextAction, isTrue);
    expect(SharedState.fromJson(json).pingFailedText, 'Сбой');
  });

  test('nextAction defaults to false so an empty ping target never routes to next-server', () {
    const state = SharedState(
      stopTip: 'stop',
      startTip: 'start',
      localNetworkTip: 'tip',
      currentProfileName: 'profile',
      stopText: 'Stop',
    );
    expect(state.nextAction, isFalse);
    expect(state.pingFailedText, isEmpty);
  });

  test('shadeFilterIcon returns the selected group icon or empty', () {
    const groups = [
      Group(
        type: GroupType.Selector,
        name: 'Filter',
        icon: 'data:image/png;base64,AAAA',
      ),
      Group(type: GroupType.Selector, name: 'Bare'),
    ];
    expect(shadeFilterIcon('Filter', groups), 'data:image/png;base64,AAAA');
    expect(shadeFilterIcon('Bare', groups), isEmpty);
    expect(shadeFilterIcon('Missing', groups), isEmpty);
  });

  test('SharedState round-trips the selected filter icon source', () {
    const state = SharedState(
      stopTip: 'stop',
      startTip: 'start',
      localNetworkTip: 'tip',
      currentProfileName: 'profile',
      stopText: 'Stop',
      filterIcon: 'data:image/png;base64,AAAA',
    );
    final json = state.toJson();
    expect(json['filterIcon'], 'data:image/png;base64,AAAA');
    expect(SharedState.fromJson(json).filterIcon, 'data:image/png;base64,AAAA');
  });
}
