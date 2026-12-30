part of '../state.dart';

@riverpod
GroupsState currentGroupsState(Ref ref) {
  final mode = ref.watch(
    patchClashConfigProvider.select((state) => state.mode),
  );
  final groups = ref.watch(groupsProvider);
  final globalOverride = ref.watch(globalOverrideProvider);
  bool isGlobal(Group group) => group.name == GroupName.GLOBAL.name;
  final shown = switch (mode) {
    Mode.direct => const <Group>[],
    Mode.global when globalOverride => groups.where(isGlobal),
    Mode.global => groups.where(_selectable),
    Mode.rule => groups.where(
      (item) =>
          item.hidden == false &&
          _selectable(item) &&
          !(globalOverride && isGlobal(item)),
    ),
  };
  return GroupsState(value: shown.map(_withoutSelection).toList());
}

/// Portal Connect never shows the engine's built-in outbounds as choices: DIRECT
/// and REJECT are routing targets, not portals, and picking one by hand is how a
/// user silently ends up without a tunnel. GLOBAL stays: it is the mihomo
/// selector the global mode relies on.
bool _selectable(Group group) => !isBuiltinOutboundName(group.name);

Group _withoutSelection(Group group) {
  final all = group.all.any(_hasSelection)
      ? [
          for (final proxy in group.all)
            _hasSelection(proxy) ? proxy.copyWith(now: '') : proxy,
        ]
      : group.all;
  // The GLOBAL group lists every outbound the engine knows, including the built-in
  // DIRECT and REJECT. They are routing targets, not portals, so they never reach
  // the picker even when they sit as members of a selectable group.
  final selectable = [
    for (final proxy in all)
      if (_selectableMember(proxy)) proxy,
  ];
  return group.copyWith(now: '', all: selectable);
}

bool _selectableMember(Proxy proxy) => !isBuiltinOutboundName(proxy.name);

bool _hasSelection(Proxy proxy) => proxy.now?.isNotEmpty ?? false;

// WireGuard variants already run in the engine, without an Xray child.
final simpleXrayProvider = Provider<bool>((ref) {
  if (ref.watch(patchClashConfigProvider.select((s) => s.mode)) !=
      Mode.global) {
    return false;
  }
  final format = ref.watch(portalProfileSlotsProvider).simpleProfileFormat;
  return format == null || format == SimplePortalFormat.xray;
});

final simpleAccessRulesProvider = Provider<List<Rule>>((ref) {
  if (system.isAndroid ||
      !(system.isMacOS || system.isWindows) ||
      ref.watch(safeModeProvider)) {
    return const [];
  }
  return buildDesktopAccessRules(
    ref.watch(vpnSettingProvider.select((s) => s.accessControlProps)),
    strictWhitelist: true,
  );
});

/// Publish only an acknowledged bridge, paired with the child it routes to.
typedef DesktopBridge = ({int inlet, int mixed});

class DesktopBridgeState extends Notifier<DesktopBridge?>
    with AutoDisposeNotifierMixin {
  @override
  DesktopBridge? build() {
    // A replacement core must acknowledge its own listener.
    ref.watch(coreStatusProvider);
    return null;
  }
}

final desktopBridgeProvider =
    NotifierProvider<DesktopBridgeState, DesktopBridge?>(
      DesktopBridgeState.new,
    );

/// Process readiness is observable: the runtime clock can start before Xray binds.
final desktopXrayPortProvider = Provider<int?>((ref) {
  final source = DesktopXrayChild.readyPort;
  void changed() => ref.invalidateSelf();
  source.addListener(changed);
  ref.onDispose(() => source.removeListener(changed));
  return source.value;
});

@riverpod
ProxyState proxyState(Ref ref) {
  final suspend = ref.watch(suspendProvider);
  // The tunnel that exists, not the last tap this screen made: `runTime` is this side's own
  // clock and is empty when the portal was started from the shade, while the record knows.
  final isStart = ref.watch(runTimeProvider.select((s) => s != null)) ||
      ref.watch(portalStatusProvider.select((s) => s.active || s.busy));
  // A crash keeps the run on, so a Core restart resumes it, but until then
  // nothing listens on the port the proxy would send traffic to.
  final coreAlive = ref.watch(
    coreStatusProvider.select((status) => status != CoreStatus.disconnected),
  );
  final systemProxySelector = ref.watch(
    networkSettingProvider.select(
      (state) => SystemProxySelectorState(
        systemProxy: state.systemProxy,
        bypassDomain: state.bypassDomain,
      ),
    ),
  );
  final mixedPort = ref.watch(
    patchClashConfigProvider.select((state) => state.mixedPort),
  );
  final simple =
      system.isDesktop &&
      ref.watch(patchClashConfigProvider.select((s) => s.mode)) == Mode.global;
  final child = simple && ref.watch(simpleXrayProvider);
  int? port = mixedPort;
  if (child) {
    port = ref.watch<int?>(desktopXrayPortProvider);
    if (ref.watch(simpleAccessRulesProvider).isNotEmpty) {
      // Never expose the unfiltered inlet during startup or a node switch.
      final bridge = ref.watch(desktopBridgeProvider);
      port = coreAlive && bridge?.inlet == port ? bridge?.mixed : null;
    }
  }
  return ProxyState(
    isStart: !suspend && isStart && (child ? port != null : coreAlive),
    systemProxy: !system.isWindows && (simple || systemProxySelector.systemProxy),
    bassDomain: systemProxySelector.bypassDomain,
    port: port ?? 0,
  );
}

/// Watching the delay map instead would drop nodes one probe at a time, and
/// reading it on any other rebuild would drop them whenever something
/// unrelated changed mid-test.
@riverpod
DelayMap delaysAtLastTestBatch(Ref ref) {
  ref.watch(sortNumProvider);
  ref.listen(delayDataSourceProvider.select((state) => state.isEmpty), (
    _,
    isEmpty,
  ) {
    if (isEmpty) ref.invalidateSelf();
  });
  return {
    for (final entry in ref.read(delayDataSourceProvider).entries)
      entry.key: {...entry.value},
  };
}

/// Which filters the strip and both server lists show, and in what order — stored per mode.
///
/// A chip turned off is a preference, not a step: it is written to the settings beside the
/// open chip and the picks, one key per mode, because the two modes list different groups of
/// the same subscription and hiding a name in one says nothing about the other.
class PortalFiltersNotifier
    extends Notifier<({Set<String> hidden, List<String> order})> {
  bool get _simple =>
      ref.read(patchClashConfigProvider.select((s) => s.mode)) == Mode.global;

  @override
  ({Set<String> hidden, List<String> order}) build() {
    final mode = ref.watch(patchClashConfigProvider.select((s) => s.mode));
    final settings = ref.watch(appSettingProvider);
    return (
      hidden: {
        ...(mode == Mode.global
            ? settings.portalHiddenFiltersXray
            : settings.portalHiddenFiltersRules),
      },
      order: [
        ...(mode == Mode.global
            ? settings.portalFilterOrderXray
            : settings.portalFilterOrderRules),
      ],
    );
  }

  void _write({Set<String>? hidden, List<String>? order}) {
    final simple = _simple;
    final next = (hidden: hidden ?? state.hidden, order: order ?? state.order);
    state = next;
    ref
        .read(appSettingProvider.notifier)
        .update(
          (settings) => simple
              ? settings.copyWith(
                  portalHiddenFiltersXray: next.hidden.toList(),
                  portalFilterOrderXray: next.order,
                )
              : settings.copyWith(
                  portalHiddenFiltersRules: next.hidden.toList(),
                  portalFilterOrderRules: next.order,
                ),
        );
  }

  void toggle(String name) {
    final hidden = {...state.hidden};
    if (hidden.remove(name)) {
      // Turning a tile back on is always allowed.
      _write(hidden: hidden);
      return;
    }
    // Turning a tile off must leave at least two tiles visible — except for a subscription
    // whose servers were spread into a single category, where one is the floor. Without the
    // floor the owner can hide the last tile and lose the strip.
    final groups = portalGroups(ref.read(groupsProvider));
    final minVisible = groups.length <= 1 ? 1 : 2;
    final visible = groups.where((group) => !hidden.contains(group.name));
    if (visible.length <= minVisible) return;
    hidden.add(name);
    _write(hidden: hidden);
  }

  void reorder(List<String> order) => _write(order: order);
}

final portalFiltersProvider =
    NotifierProvider<
      PortalFiltersNotifier,
      ({Set<String> hidden, List<String> order})
    >(PortalFiltersNotifier.new);

List<Group> portalGroups(List<Group> all) => [
  for (final item in all)
    if (item.hidden != true && !isBuiltinOutboundName(item.name)) item,
];

/// A group can also occur as a member of another group (for example Auto).
/// Hide that reference too, but never blacklist a real server shared by two
/// filters or change the engine's routing graph.
Group portalVisibleMembers(Group group, Set<String> hidden) {
  if (hidden.isEmpty || !group.all.any((p) => hidden.contains(p.name))) {
    return group;
  }
  return group.copyWith(
    all: group.all.where((p) => !hidden.contains(p.name)).toList(),
  );
}

/// Stable feed order for new groups, even with a long saved order. The
/// editor uses this same projection with an empty hidden set.
List<Group> portalVisibleGroups(
  List<Group> all,
  Set<String> hidden,
  List<String> order,
) {
  final groups = {
    for (final group in portalGroups(all))
      if (!hidden.contains(group.name))
        group.name: portalVisibleMembers(group, hidden),
  };
  return [
    for (final name in order) ?groups.remove(name),
    ...groups.values,
  ];
}

GroupsState _visiblePortalGroups(Ref ref) {
  final current = ref.watch(currentGroupsStateProvider);
  final filters = ref.watch(portalFiltersProvider);
  if (filters.hidden.isEmpty && filters.order.isEmpty) return current;
  return current.copyWith(
    value: portalVisibleGroups(current.value, filters.hidden, filters.order),
  );
}

@riverpod
GroupsState visibleGroupsState(Ref ref) {
  return _hideTimeoutProxies(ref, _visiblePortalGroups(ref));
}

GroupsState _hideTimeoutProxies(Ref ref, GroupsState groups) {
  final hideTimeoutProxies = ref.watch(
    proxiesStyleSettingProvider.select((state) => state.hideTimeoutProxies),
  );
  if (!hideTimeoutProxies) {
    return groups;
  }
  return groups.copyWith(
    value: computeHideTimeout(
      groups: groups.value,
      allGroups: ref.watch(groupsProvider),
      delayMap: ref.watch(delaysAtLastTestBatchProvider),
      selectedMap: ref.watch(selectedMapProvider),
      defaultTestUrl: ref.watch(realTestUrlProvider()),
    ),
  );
}

/// Searches before hiding, so a group whose matches all timed out keeps them,
/// and with them its delay test, instead of dropping out of the results.
@riverpod
GroupsState filterGroupsState(Ref ref, String query) {
  final searchQuery = SearchQuery(query);
  if (searchQuery.isEmpty) {
    return ref.watch(visibleGroupsStateProvider);
  }
  final currentGroups = _visiblePortalGroups(ref);
  final matches = <Proxy, bool>{};
  final groups = currentGroups.value
      .map((group) {
        return group.copyWith(
          all: group.all
              .where(
                (proxy) =>
                    matches[proxy] ??= searchQuery.matches(proxy.searchFields),
              )
              .toList(),
        );
      })
      .where((group) => group.all.isNotEmpty)
      .toList();
  return _hideTimeoutProxies(ref, currentGroups.copyWith(value: groups));
}

@riverpod
ProxiesListState proxiesListState(Ref ref) {
  final query = ref.watch(queryProvider(QueryTag.proxies));
  final currentGroups = ref.watch(filterGroupsStateProvider(query));
  final currentUnfoldSet = ref.watch(unfoldSetProvider);
  final cardType = ref.watch(
    proxiesStyleSettingProvider.select((state) => state.cardType),
  );
  return ProxiesListState(
    groups: currentGroups.value,
    currentUnfoldSet: currentUnfoldSet,
    proxyCardType: cardType,
  );
}

@riverpod
ProxiesTabState proxiesTabState(Ref ref) {
  final query = ref.watch(queryProvider(QueryTag.proxies));
  final currentGroups = ref.watch(filterGroupsStateProvider(query));
  final currentGroupName = ref.watch(
    currentProfileProvider.select((state) => state?.currentGroupName),
  );
  final cardType = ref.watch(
    proxiesStyleSettingProvider.select((state) => state.cardType),
  );
  return ProxiesTabState(
    groups: currentGroups.value,
    currentGroupName: currentGroupName,
    proxyCardType: cardType,
  );
}

@riverpod
bool isStart(Ref ref) {
  return ref.watch(runTimeProvider.select((state) => state != null));
}

@riverpod
ProxiesTabControllerState proxiesTabControllerState(Ref ref) {
  return ref.watch(
    proxiesTabStateProvider.select(
      (state) => ProxiesTabControllerState(
        groupNames: state.groups.map((group) => group.name).toList(),
        currentGroupName: state.currentGroupName,
      ),
    ),
  );
}

@riverpod
bool currentGroupDelayTesting(Ref ref) {
  final currentGroupName = ref.watch(
    proxiesTabControllerStateProvider.select((state) => state.currentGroupName),
  );
  return ref.watch(
    delayTestingGroupsProvider.select(
      (state) => state.contains(currentGroupName),
    ),
  );
}

@riverpod
String realTestUrl(Ref ref, [String? testUrl]) {
  final currentTestUrl = ref.watch(appSettingProvider).testUrl;
  return testUrl.takeFirstValid([currentTestUrl]);
}

@riverpod
int? delay(Ref ref, {required String proxyName, String? testUrl}) {
  final currentTestUrl = ref.watch(realTestUrlProvider(testUrl));
  final proxyState = ref.watch(realSelectedProxyStateProvider(proxyName));
  final effectiveTestUrl = proxyState.testUrl.takeFirstValid([currentTestUrl]);
  final effectiveProxyName = proxyState.proxyName;
  return ref.watch(
    delayDataSourceProvider.select(
      (state) => state[effectiveTestUrl]?[effectiveProxyName],
    ),
  );
}

@riverpod
DelayTestPhase? delayTestPhase(
  Ref ref, {
  required String proxyName,
  String? testUrl,
}) {
  final currentTestUrl = ref.watch(realTestUrlProvider(testUrl));
  final proxyState = ref.watch(realSelectedProxyStateProvider(proxyName));
  final effectiveTestUrl = proxyState.testUrl.takeFirstValid([currentTestUrl]);
  final key = delayTestKey(effectiveTestUrl, proxyState.proxyName);
  return ref.watch(pendingDelayTestsProvider.select((state) => state[key]));
}

@riverpod
Map<String, String> selectedMap(Ref ref) {
  final selectedMap = ref.watch(
    currentProfileProvider.select((state) => state?.selectedMap ?? {}),
  );
  return selectedMap;
}

@riverpod
Set<String> unfoldSet(Ref ref) {
  final unfoldSet = ref.watch(
    currentProfileProvider.select((state) => state?.unfoldSet ?? {}),
  );
  return unfoldSet;
}

/// The distinct flags in [groupName]'s proxy names, nested groups four deep.
@riverpod
List<String> groupFlags(Ref ref, String groupName) {
  final groups = ref.watch(groupsProvider);
  final group = groups.getGroup(groupName);
  return group == null ? const [] : _groupFlagsOf(groups, group);
}

List<String> _groupFlagsOf(List<Group> groups, Group group) {
  final codes = <String>{};
  final seen = {group.name};
  var layer = [group];
  for (var depth = 0; depth <= 4 && layer.isNotEmpty; depth++) {
    final next = <Group>[];
    for (final current in layer) {
      codes.addAll(current.memberFlags);
      for (final name in current.memberGroups) {
        if (groups.getGroup(name) case final nested? when seen.add(name)) {
          next.add(nested);
        }
      }
    }
    layer = next;
  }
  return codes.toList();
}

@riverpod
SelectedProxyState realSelectedProxyState(Ref ref, String proxyName) {
  final groups = ref.watch(groupsProvider);
  final selectedMap = ref.watch(selectedMapProvider);
  return computeRealSelectedProxyState(
    proxyName,
    groups: groups,
    selectedMap: selectedMap,
  );
}

@riverpod
String? proxyName(Ref ref, String groupName) {
  final proxyName = ref.watch(
    selectedMapProvider.select((state) => state[groupName]),
  );
  return proxyName;
}

@riverpod
String? selectedProxyName(Ref ref, String groupName) {
  final proxyName = ref.watch(proxyNameProvider(groupName));
  final group = ref.watch(
    groupsProvider.select((state) => state.getGroup(groupName)),
  );
  return group?.getCurrentSelectedName(proxyName ?? '');
}

@riverpod
({bool isProxies, int sortNum, ProxiesSortType sortType}) needUpdateGroups(
  Ref ref,
) {
  final isProxies = ref.watch(
    currentPageLabelProvider.select((state) => state == PageLabel.proxies),
  );
  final sortNum = ref.watch(sortNumProvider);
  final sortType = ref.watch(
    proxiesStyleSettingProvider.select((state) => state.sortType),
  );
  return (isProxies: isProxies, sortNum: sortNum, sortType: sortType);
}
