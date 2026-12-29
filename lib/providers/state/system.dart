part of '../state.dart';

@riverpod
UpdateParams updateParams(Ref ref) {
  final authentication = ref.watch(
    networkSettingProvider.select((state) => state.authentication),
  );
  final checkCertificate = ref.watch(
    appSettingProvider.select((state) => state.checkCertificate),
  );
  return ref.watch(
    patchClashConfigProvider.select(
      (state) => state.toUpdateParams(
        authentication: authentication.credentials,
        skipCertVerify: !checkCertificate,
      ),
    ),
  );
}

@riverpod
({PatchClashConfig patchConfig, bool appendSystemDns, bool bypassPrivateRoute})
setupPatch(Ref ref) {
  return (
    patchConfig: ref.watch(
      patchClashConfigProvider.select((state) => state.setupOnly),
    ),
    appendSystemDns: ref.watch(
      networkSettingProvider.select((state) => state.appendSystemDns),
    ),
    // Android's VPN service takes it on its next start instead.
    bypassPrivateRoute:
        system.isDesktop &&
        ref.watch(
          networkSettingProvider.select((state) => state.bypassPrivateRoute),
        ),
  );
}

@riverpod
TrayState trayState(Ref ref) {
  final isStart = ref.watch(runTimeProvider.select((state) => state != null));
  final systemProxy = ref.watch(
    networkSettingProvider.select((state) => state.systemProxy),
  );
  final clashConfig = ref.watch(
    patchClashConfigProvider.select(
      (state) => (
        mode: state.mode,
        mixedPort: state.mixedPort,
        tunEnable: state.tun.enable,
      ),
    ),
  );
  final appSetting = ref.watch(
    appSettingProvider.select(
      (state) => (
        autoLaunch: state.autoLaunch,
        showTrayTitle: state.showTrayTitle,
        menuBarMode: state.menuBarMode,
        monochromeTrayIcon: state.monochromeTrayIcon,
      ),
    ),
  );
  final groups = clashConfig.mode == Mode.global
      ? () {
          // The simple portal has no engine groups; the tray lists its Xray servers as one
          // synthetic group instead, so the mode switch is reflected in the menu.
          final servers =
              ref.watch(xrayServersProvider).value ??
              const <XrayServerConfig>[];
          return servers.isEmpty
              ? const <Group>[]
              : [portalGroupOfServers(servers)];
        }()
      : ref.watch(currentGroupsStateProvider).value;
  final selectedMap = ref.watch(selectedMapProvider);
  final safeMode = ref.watch(safeModeProvider);
  final suspended = ref.watch(suspendProvider);
  final hotKeys = _trayHotKeys(ref);

  return TrayState(
    mode: clashConfig.mode,
    port: clashConfig.mixedPort,
    autoLaunch: appSetting.autoLaunch,
    systemProxy: systemProxy,
    tunEnable: clashConfig.tunEnable,
    isStart: isStart,
    suspended: isStart && suspended,
    groups: groups,
    selectedMap: selectedMap,
    showTrayTitle: appSetting.showTrayTitle,
    menuBarMode: appSetting.menuBarMode,
    monochromeTrayIcon: appSetting.monochromeTrayIcon,
    safeMode: safeMode,
    hotKeys: hotKeys,
    globalModeAllowed: ref.watch(globalModeAllowedProvider),
    darkTheme: system.isWindows
        ? system.isWindowsTaskbarDark()
        : ref.watch(currentBrightnessProvider) == Brightness.dark,
  );
}

Map<HotAction, HotKeyAction> _trayHotKeys(Ref ref) {
  final failures = ref.watch(hotKeyFailuresProvider);
  return {
    for (final hotKeyAction in ref.watch(hotKeyActionsProvider))
      if (isValidHotKey(hotKeyAction.modifiers, hotKeyAction.key) &&
          !failures.containsKey(hotKeyAction.action))
        hotKeyAction.action: hotKeyAction,
  };
}

/// Measured delays of the proxies the tray lists, by group and then proxy
/// name. Resolved like a proxy card, so a nested group shows its selection.
@riverpod
Map<String, Map<String, int>> trayDelays(Ref ref) {
  final delayMap = ref.watch(delayDataSourceProvider);
  if (delayMap.isEmpty) {
    return const {};
  }
  final groups = ref.watch(currentGroupsStateProvider).value;
  final allGroups = ref.watch(groupsProvider);
  final selectedMap = ref.watch(selectedMapProvider);
  final defaultTestUrl = ref.watch(
    appSettingProvider.select((state) => state.testUrl),
  );
  final delays = <String, Map<String, int>>{};
  for (final group in groups) {
    final testUrl = group.testUrl.takeFirstValid([defaultTestUrl]);
    final selected = allGroups
        .getGroup(group.name)
        ?.getCurrentSelectedName(selectedMap[group.name] ?? '');
    final groupDelays = <String, int>{};
    for (final proxy in group.trayProxies(selected)) {
      final delay = computeProxyDelayState(
        proxyName: proxy.name,
        testUrl: testUrl,
        groups: allGroups,
        selectedMap: selectedMap,
        delayMap: delayMap,
      ).delay;
      if (delay != 0) {
        groupDelays[proxy.name] = delay;
      }
    }
    if (groupDelays.isNotEmpty) {
      delays[group.name] = groupDelays;
    }
  }
  return delays;
}

@riverpod
TrayTitleState trayTitleState(Ref ref) {
  final showTrayTitle = ref.watch(
    appSettingProvider.select((state) => state.showTrayTitle),
  );
  final traffic = ref.watch(
    trafficsProvider.select((state) => state.list.safeLast(const Traffic())),
  );
  return TrayTitleState(showTrayTitle: showTrayTitle, traffic: traffic);
}

@riverpod
HotKeyAction getHotKeyAction(Ref ref, HotAction hotAction) {
  return ref.watch(
    hotKeyActionsProvider.select((state) {
      final index = state.indexWhere((item) => item.action == hotAction);
      return index != -1 ? state[index] : HotKeyAction(action: hotAction);
    }),
  );
}

@riverpod
bool shouldPatchSystemDns(Ref ref) {
  final autoSetSystemDns = ref.watch(
    networkSettingProvider.select((state) => state.autoSetSystemDns),
  );
  if (!autoSetSystemDns || ref.watch(safeModeProvider)) {
    return false;
  }
  if (system.isDesktop &&
      ref.watch(simpleXrayProvider) &&
      ref.watch(desktopBridgeProvider) == null) {
    return false;
  }
  final isStart = ref.watch(runTimeProvider.select((state) => state != null));
  final tunEnable = ref.watch(
    patchClashConfigProvider.select((state) => state.tun.enable),
  );
  final authorizationState = ref.watch(authorizedTunEnableProvider);
  return isStart &&
      tunEnable &&
      authorizationState == TunAuthorizationState.authorized;
}

@riverpod
SharedState sharedState(Ref ref) {
  ref.watch(loadedLocaleProvider);
  final currentProfile = ref.watch(
    currentProfileProvider.select(
      // A panel's profile label is often the user's name; the VPN notification is titled with
      // the service, as the expiry notice is. The raw `label` can be the whole title header the
      // panel packs (`portal-connect Статус Active 163.76 GiB | 0`), so the cleaned name is used.
      (state) => CurrentProfileSelectorState(
        label: state?.headers.serviceName ?? state?.realLabel ?? '',
        selectedMap: state?.selectedMap ?? {},
      ),
    ),
  );
  final appSetting = ref.watch(
    appSettingProvider.select(
      (state) => (
        showStopAction: state.showNotificationStopAction,
        testUrl: state.testUrl,
        checkCertificate: state.checkCertificate,
      ),
    ),
  );
  final currentProfileName = currentProfile.label;
  final selectedMap = currentProfile.selectedMap;
  final testUrl = appSetting.testUrl;
  final mode = ref.watch(patchClashConfigProvider.select((s) => s.mode));
  final profileId = ref.watch(currentProfileIdProvider);
  final fullSettings = ref.watch(appSettingProvider);
  final liveGroup = portalGroupFor(fullSettings, profileId, false);
  final groups = ref.watch(currentGroupsStateProvider).value;
  // The server the notification names: the Xray node in the simple portal, the pick of the
  // filter whose chip is open in the network mode (the first filter when none is open). The
  // engine's raw selected-map is not the pick — it is the core's own state, not the choice the
  // owner sees.
  final activeGroup = liveGroup ?? groups.firstOrNull?.name ?? '';
  final allGroups = ref.watch(groupsProvider);
  // The pick is the filter's choice — often the "⚡️ Auto" group, not a node. The shade should
  // name the server the tunnel is really on, so the pick is walked through url-test/selector
  // groups down to the leaf node.
  final pick = mode == Mode.global
      ? portalXrayPickFor(fullSettings, profileId)
      : portalRulePickFor(fullSettings, profileId, activeGroup);
  // The stored pick is the owner's choice; when none is stored (a default-DIRECT filter or one
  // never picked) the engine's own selection is the honest route — DIRECT shows DIRECT, never an
  // empty line.
  final pickOrEngine = pick.isNotEmpty
      ? pick
      : (selectedMap[activeGroup] ?? '');
  final resolvedPick = computeRealSelectedProxyState(
    pickOrEngine,
    groups: allGroups,
    selectedMap: selectedMap,
  );
  // A group pick resolves to a node; the shade shows the whole chain so the owner reads both
  // the pick ("⚡ Auto") and the node it landed on ("Южная Корея").
  final resolvedName = resolvedPick.proxyName;
  final serverLine = resolvedName.isNotEmpty && resolvedName != pickOrEngine
      ? '$pickOrEngine - $resolvedName'
      : pickOrEngine;
  // The latency is measured for the actual node, not for the chain name shown above.
  // One source of truth: the notification reads the same newest-first trail the working
  // dashboard and the proxy cards read. The value-deduped scalar map can hold a stale
  // number while the trail has already moved on (or fold two equal-but-distinct records
  // into one), so the shade must never read that scalar directly.
  final connectedDelay = mode == Mode.global
      ? (newestDelay(ref.watch(tcpDelayProvider)[resolvedName]) ?? 0)
      : (newestDelay(ref.watch(engineDelayProvider)[resolvedName]) ?? 0);
  // Name the selected filter before the route so it remains visible if the
  // collapsed shade truncates the end of the server line.
  final filterMark = mode == Mode.global ? '' : shadeFilterMark(activeGroup);
  final currentServer = shadeServerLine(
    mode: mode,
    filterName: activeGroup,
    mark: filterMark,
    serverLine: serverLine,
  );
  // A selected filter without a flag of its own draws the generic filter icon in the shade;
  // a flagged filter keeps its flag in the server line, and the simple portal has no filter.
  final showFilterIcon = shadeShowsFilterIcon(
    isGlobal: mode == Mode.global,
    activeGroup: activeGroup,
    mark: filterMark,
  );
  final latency = connectedDelay > 0 ? '⚡ $connectedDelay ms' : '';
  final pingText = mode == Mode.global
      ? '⚡'
      : currentAppLocalizations.testShort;
  // The info line: used traffic and the subscription's end date. This panel states usage only
  // in its own title and sends no subscription-userinfo, so the title's number is the fallback.
  final profile = ref.watch(currentProfileProvider);
  final subInfo = profile?.subscriptionInfo;
  final trafficText = profile?.subscriptionTrafficText ?? '';
  final expireDate = subInfo?.expireDate;
  final expiryText = expireDate == null
      ? ''
      : '${expireDate.day.toString().padLeft(2, '0')}.'
            '${expireDate.month.toString().padLeft(2, '0')}.${expireDate.year}';
  final detail = [
    trafficText,
    expiryText,
  ].where((part) => part.isNotEmpty).join(' · ');
  // The stats row: data actually transferred through the tunnel. The elapsed
  // time is drawn by the native Android notification's own Chronometer so the
  // Dart side does not need a background one-second tick to keep it fresh.
  // Android Xray feeds the same sample directly to the native notification.
  // Include a snapshot on a real state change, not a JSON sync + save per tick.
  final sessionTraffic = system.isAndroid && mode == Mode.global
      ? ref.read(totalTrafficProvider)
      : ref.watch(totalTrafficProvider);
  final downText = sessionTraffic.down.traffic.show;
  final upText = sessionTraffic.up.traffic.show;
  final stats = '↓ $downText · ↑ $upText';
  // The notification tests the selected filter's route. When that route is a
  // URLTest group (pinned or not), the Test re-measures its members natively,
  // re-picking the fastest member unless the owner pinned it; otherwise it
  // measures the resolved leaf, as holding a server does on the dashboard —
  // never a sweep of every group member.
  final pingTarget = shadePingTargets(
    mode,
    pickOrEngine,
    resolvedName,
    groups: allGroups,
    selectedMap: selectedMap,
  );
  final pingServers = pingTarget.servers;
  final pingGroup = pingTarget.urlTestGroup;
  // Android re-applies config.yaml from these parameters on service start.
  // Keep the scope on later shared-state saves too, even before the first ping.
  String? historyScope;
  if (mode == Mode.rule) {
    ref.watch(portalDelayEpochProvider);
    historyScope = ref
        .read(portalDelayReportsProvider.notifier)
        .activeScopeFor(profileId);
  }
  return SharedState(
    currentProfileName: currentProfileName,
    currentServer: currentServer,
    pingText: pingText,
    pingFailedText: currentAppLocalizations.delayFailed,
    showPing: true,
    pingServers: pingServers,
    pingGroup: pingGroup,
    nextAction: mode == Mode.global,
    showFilterIcon: showFilterIcon,
    filterIcon: ref.watch(shadeFilterIconPngProvider).value ?? '',
    latency: latency,
    detail: detail,
    stats: stats,
    showStopAction: appSetting.showStopAction,
    stopText: currentAppLocalizations.stop,
    stopTip: currentAppLocalizations.stopVpn,
    startTip: currentAppLocalizations.startVpnNetwork,
    localNetworkTip: currentAppLocalizations.localNetworkDeniedTip,
    setupParams: SetupParams(
      selectedMap: selectedMap,
      testUrl: testUrl,
      skipCertVerify: !appSetting.checkCertificate,
      profileId: historyScope == null ? null : profileId,
      historyScope: historyScope,
    ),
    vpnOptions: ref.watch(vpnOptionsProvider).value,
  );
}

/// The shade's Test target: the leaf servers to measure, and the URLTest group
/// whose members must be re-measured (and re-picked unless pinned) when the
/// selected filter's route resolves through one. Empty [urlTestGroup] means
/// "measure the resolved leaf".
({List<String> servers, String urlTestGroup}) shadePingTargets(
  Mode mode,
  String pick,
  String resolvedName, {
  required List<Group> groups,
  required Map<String, String> selectedMap,
}) {
  if (mode == Mode.global) {
    return (servers: const <String>[], urlTestGroup: '');
  }
  final urlTestGroup = shadeUrlTestGroupOf(pick, groups, selectedMap);
  if (urlTestGroup != null) {
    return (
      servers: <String>[if (resolvedName.isNotEmpty) resolvedName],
      urlTestGroup: urlTestGroup,
    );
  }
  if (resolvedName.isEmpty) {
    return (servers: const <String>[], urlTestGroup: '');
  }
  return (servers: <String>[resolvedName], urlTestGroup: '');
}

/// The URLTest group the selected filter's route resolves through.
///
/// A filter picks a node or a group; when that pick is a URLTest group (or a
/// selector that leads to one), the shade's Test re-measures its members
/// natively. A pinned group is still routed natively: the core re-measures
/// every member but preserves the owner's manual pin (Measured=true,
/// Repicked=false), so the shade never re-picks over it and never falls back
/// to a single resolved leaf.
String? shadeUrlTestGroupOf(
  String pick,
  List<Group> groups,
  Map<String, String> selectedMap,
) {
  // A visited set, not a bare self-check: two selectors pointing at each other
  // must not loop the walk forever.
  final visited = <String>{};
  var name = pick;
  while (name.isNotEmpty && visited.add(name)) {
    final group = groups.getGroup(name);
    if (group == null) return null;
    if (group.type == GroupType.URLTest) {
      return group.name;
    }
    if (group.type != GroupType.Selector) return null;
    final next = group.getCurrentSelectedName(selectedMap[name] ?? '');
    if (next.isEmpty) return null;
    name = next;
  }
  return null;
}

String shadeServerLine({
  required Mode mode,
  required String filterName,
  required String mark,
  required String serverLine,
}) {
  if (mode == Mode.global) return serverLine;
  final filter = [mark, filterName].where((part) => part.isNotEmpty).join(' ');
  return [filter, serverLine].where((part) => part.isNotEmpty).join(' · ');
}

@Riverpod(keepAlive: true)
Future<List<String>> vpnRouteAddress(Ref ref) {
  final routes = ref.watch(
    patchClashConfigProvider.select(
      (state) => Tun(
        routeAddress: state.tun.routeAddress,
        routeExcludeAddress: state.tun.routeExcludeAddress,
      ),
    ),
  );
  final bypassPrivateRoute = ref.watch(
    networkSettingProvider.select((state) => state.bypassPrivateRoute),
  );
  return routes.vpnRouteAddress(bypassPrivateRoute: bypassPrivateRoute);
}

@Riverpod(keepAlive: true)
Future<VpnOptions> vpnOptions(Ref ref) async {
  final networkSetting = ref.watch(
    networkSettingProvider.select(
      (state) => (
        bypassDomain: state.bypassDomain,
        authenticated: state.authentication.credentials.isNotEmpty,
        bypassPrivateRoute: state.bypassPrivateRoute,
      ),
    ),
  );
  final clashConfig = ref.watch(
    patchClashConfigProvider.select(
      (state) => (tun: state.tun, mixedPort: state.mixedPort, mode: state.mode),
    ),
  );
  final vpnSetting = ref.watch(vpnSettingProvider);
  final safeMode = ref.watch(safeModeProvider);
  final androidSecure = ref.watch(androidSecureProvider);
  final routeAddress = await ref.watch(vpnRouteAddressProvider.future);
  final tun = clashConfig.tun;
  return VpnOptions(
    enable: vpnSetting.enable && !safeMode,
    stack: tun.stack.name,
    // VpnService.setHttpProxy cannot carry credentials, so an authenticated
    // mixed port is left to TUN instead of declared as the system proxy.
    systemProxy:
        vpnSetting.systemProxy &&
        !networkSetting.authenticated &&
        !safeMode &&
        !androidSecure,
    port: clashConfig.mixedPort,
    ipv6: vpnSetting.ipv6,
    dnsHijacking: vpnSetting.dnsHijacking,
    accessControlProps: vpnSetting.accessControlProps.withPackages(
      include: tun.includePackage,
      exclude: tun.excludePackage,
    ),
    allowBypass: vpnSetting.allowBypass,
    bypassDomain: networkSetting.bypassDomain,
    routeAddress: routeAddress,
    excludesAllRoutes: tun.excludesEveryRoute(
      routeAddress,
      bypassPrivateRoute: networkSetting.bypassPrivateRoute,
    ),
    mtu: tun.mtu,
    congestionController: tun.congestionController,
    // The simple portal has no engine to forward into: the service makes the tunnel and the
    // Xray child reads it. In the network mode the engine keeps it, exactly as before.
    xrayTun: clashConfig.mode == Mode.global,
  );
}

@riverpod
class AccessControlState extends _$AccessControlState
    with AutoDisposeNotifierMixin {
  @override
  AccessControlProps build() => const AccessControlProps();
}

@riverpod
bool suspend(Ref ref) {
  final currentSSID = ref.watch(currentSSIDProvider);
  final excludeSSIDs = ref.watch(excludeSSIDsProvider);
  return excludeSSIDs.contains(currentSSID);
}

/// The filter's own mark for the shade: a leading flag (two regional indicators) when the name
/// carries one, and nothing otherwise. A bare first letter is text where the filter's icon
/// belongs, so it is never returned (R-075).
String shadeFilterMark(String name) {
  final flag = RegExp(
    r'^[\u{1F1E6}-\u{1F1FF}]{2}',
    unicode: true,
  ).firstMatch(name);
  return flag?.group(0) ?? '';
}

/// Whether the shade draws the generic filter icon for the active filter: only a selected
/// (non-global) filter whose own name carries no flag. A bare first letter is text where the
/// filter's icon belongs, so it is never returned by [shadeFilterMark] (R-075).
bool shadeShowsFilterIcon({
  required bool isGlobal,
  required String activeGroup,
  required String mark,
}) => !isGlobal && activeGroup.isNotEmpty && mark.isEmpty;

/// The selected filter's own icon source, or '' when it has none. This is the
/// raw source — a remote URL or a raster/SVG data URI — which the native shade
/// cannot decode directly; [shadeFilterIconPngProvider] resolves it to a
/// bounded PNG data URI first (R-075).
String shadeFilterIcon(String activeGroup, List<Group> groups) =>
    groups.getGroup(activeGroup)?.icon ?? '';

/// The selected filter's own icon, resolved to a bounded PNG data URI the
/// native shade decodes directly, or '' when the filter has none or the icon
/// cannot be resolved (R-075). Keep-alive and memoized by source, so the
/// 1-second stats tick re-reads the cached PNG instead of re-fetching or
/// re-rasterizing; the source is never logged — it may embed credentials.
final shadeFilterIconPngProvider = FutureProvider<String>((ref) async {
  final mode = ref.watch(patchClashConfigProvider.select((s) => s.mode));
  if (mode == Mode.global) return '';
  final settings = ref.watch(appSettingProvider);
  final profileId = ref.watch(currentProfileIdProvider);
  final groups = ref.watch(currentGroupsStateProvider).value;
  final activeGroup = portalGroupFor(settings, profileId, false) ??
      groups.firstOrNull?.name ??
      '';
  if (activeGroup.isEmpty) return '';
  final allGroups = ref.watch(groupsProvider);
  final src = shadeFilterIcon(activeGroup, allGroups);
  if (src.isEmpty) return '';
  return filterIconResolver.resolve(src);
});
