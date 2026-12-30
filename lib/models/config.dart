import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/auto_ping_period.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/ui/color.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

import 'models.dart';

part 'generated/config.freezed.dart';
part 'generated/config.g.dart';

const defaultBypassDomain = [
  'localhost',
  '*.local',
  '127.*',
  '10.*',
  '172.16.*',
  '172.17.*',
  '172.18.*',
  '172.19.*',
  '172.2*',
  '172.30.*',
  '172.31.*',
  '192.168.*',
];

const defaultFilters = [
  Filter(
    label: 'Hong Kong',
    regex: r'(?i)🇭🇰|港|(?<![a-z])hk(?![a-z])|hong\s*kong',
  ),
  Filter(
    label: 'Taiwan',
    regex: r'(?i)🇹🇼|台湾|台灣|台北|新北|彰化|(?<![a-z])tw(?![a-z])|taiwan',
  ),
  Filter(
    label: 'Japan',
    regex: r'(?i)🇯🇵|日本|东京|東京|大阪|埼玉|(?<![a-z])jp(?![a-z])|japan|tokyo|osaka',
  ),
  Filter(
    label: 'Singapore',
    regex: r'(?i)🇸🇬|新加坡|狮城|獅城|(?<![a-z])sg(?![a-z])|singapore',
  ),
  Filter(
    label: 'United States',
    regex:
        r'(?i)🇺🇸|美国|美國|美西|美东|美東|洛杉矶|圣何塞|西雅图|硅谷|纽约'
        r'|(?<![a-z])usa?(?![a-z])|united\s*states',
  ),
  Filter(
    label: 'South Korea',
    regex: r'(?i)🇰🇷|韩国|韓國|首尔|首爾|(?<![a-z])kr(?![a-z])|korea|seoul',
  ),
  Filter(
    label: 'United Kingdom',
    regex:
        r'(?i)🇬🇧|英国|英國|伦敦|倫敦|(?<![a-z])(uk|gb)(?![a-z])'
        r'|united\s*kingdom|britain|london',
  ),
  Filter(
    label: 'Remaining Traffic',
    regex: r'(?i)剩余|剩餘|已用|流量\s*[:：]|traffic|remaining',
  ),
  Filter(label: 'Expiry Date', regex: r'(?i)到期|过期|過期|有效期|expir'),
  Filter(label: 'Traffic Reset', regex: r'(?i)重置|reset'),
  Filter(
    label: 'Website & Notices',
    regex:
        r'(?i)官网|官網|网址|網址|域名|公告|套餐|客服|群组|群組|频道|頻道'
        r'|website|telegram|(?<![a-z])tg(?![a-z])',
  ),
];

const defaultAppSettingProps = AppSettingProps();
const defaultVpnProps = VpnProps();
const defaultAuthenticationProps = AuthenticationProps();
const defaultNetworkProps = NetworkProps();
const defaultProxiesStyleProps = ProxiesStyleProps();
const defaultWindowProps = WindowProps();
const defaultAccessControlProps = AccessControlProps();
const defaultThemeProps = ThemeProps(primaryColor: defaultPrimaryColor);

HotKeyAction _defaultHotKeyAction(HotAction action, PhysicalKeyboardKey key) {
  return HotKeyAction(
    action: action,
    key: key.usbHidUsage,
    modifiers: const {KeyboardModifier.control, KeyboardModifier.alt},
  );
}

// Windows reports AltGr as Ctrl+Alt, and every letter is an AltGr character
// on some layout (@ on German Q, ś on Polish S), so a default there would fire
// while the user types.
final List<HotKeyAction> defaultHotKeyActions = system.isWindows
    ? const []
    : [
        _defaultHotKeyAction(HotAction.view, PhysicalKeyboardKey.keyV),
        _defaultHotKeyAction(HotAction.start, PhysicalKeyboardKey.keyS),
        _defaultHotKeyAction(HotAction.mode, PhysicalKeyboardKey.keyM),
        _defaultHotKeyAction(HotAction.proxy, PhysicalKeyboardKey.keyP),
        _defaultHotKeyAction(HotAction.delayTest, PhysicalKeyboardKey.keyD),
      ];

const List<DashboardWidget> defaultDashboardWidgets = [
  DashboardWidget.currentOutbound,
  DashboardWidget.profiles,
];

/// Use the same diagnostic sequence on every platform. Keep adjacent cards
/// compatible with the wide grid and the expandable connections table last.
const defaultDiagnosticsWidgets = [
  DashboardWidget.currentOutbound,
  DashboardWidget.networkSpeed,
  DashboardWidget.outboundMode,
  DashboardWidget.serviceStatus,
  DashboardWidget.intranetIp,
  DashboardWidget.memoryInfo,
  DashboardWidget.connectionStats,
];

List<DashboardWidget> _diagnosticsWidgetsFromJson(List<dynamic> names) {
  final cards = dashboardWidgetsNamed(names.whereType<String>())
    ..remove(DashboardWidget.announcement);
  return cards.isEmpty ? defaultDiagnosticsWidgets : cards;
}

/// A phone starts without the VPN switch and the diagnostic cards, which stay
/// addable. The field default keeps the shared list because it must be const.
final List<DashboardWidget> platformDefaultDashboardWidgets = system.isAndroid
    ? _androidDefaultDashboardWidgets
    : defaultDashboardWidgets;

const _androidDefaultDashboardWidgets = [
  DashboardWidget.currentOutbound,
  DashboardWidget.networkSpeed,
  DashboardWidget.outboundMode,
  DashboardWidget.profiles,
  DashboardWidget.proxyGroups,
];

const _legacyDefaultDashboardWidgets = {
  'networkSpeed',
  'systemProxyButton',
  'tunButton',
  'outboundMode',
  'networkDetection',
  'trafficUsage',
  'intranetIp',
};

/// The run time has no replacement: it moved onto the current outbound card,
/// as did the outbound IP, whose card became the intranet one.
const _legacyDashboardWidgets = {
  'announce': DashboardWidget.announcement,
  'metainfo': DashboardWidget.profiles,
  'serviceInfo': DashboardWidget.profiles,
  'changeServerButton': DashboardWidget.currentOutbound,
  'networkDetection': DashboardWidget.intranetIp,
  'outboundModeV2': DashboardWidget.outboundMode,
  'systemProxyButton': DashboardWidget.networkTakeover,
  'tunButton': DashboardWidget.networkTakeover,
  'connections': DashboardWidget.connectionStats,
  'requests': DashboardWidget.connectionStats,
  'dnsQueries': DashboardWidget.connectionStats,
  'trafficUsage': DashboardWidget.networkSpeed,
};

const _retiredDashboardWidgets = {
  'zashboardButton',
  'runTime',
  'overrideDnsButton',
  'overrideNtpButton',
};

List<DashboardWidget> dashboardWidgetsNamed(Iterable<String> names) {
  final byName = {
    for (final widget in DashboardWidget.values)
      widget.name.toLowerCase(): widget,
  };
  return {
    for (final name in names) ?byName[name.trim().toLowerCase()],
  }.toList();
}

/// The current outbound card cannot be removed: a list without it predates it.
List<DashboardWidget> dashboardWidgetsFromJson(
  List<dynamic>? dashboardWidgets,
) {
  if (dashboardWidgets == null) {
    return platformDefaultDashboardWidgets;
  }
  final byName = DashboardWidget.values.asNameMap();
  if (dashboardWidgets.contains(DashboardWidget.currentOutbound.name)) {
    return dashboardWidgets
        .map((e) => _legacyDashboardWidgets[e] ?? byName[e])
        .nonNulls
        .toSet()
        .toList();
  }
  final names = {
    for (final name in dashboardWidgets)
      name == 'outboundModeV2' ? DashboardWidget.outboundMode.name : name,
  };
  if (names.length == _legacyDefaultDashboardWidgets.length &&
      names.containsAll(_legacyDefaultDashboardWidgets)) {
    return platformDefaultDashboardWidgets;
  }
  final kept = dashboardWidgets
      .map((e) => _legacyDashboardWidgets[e] ?? byName[e])
      .nonNulls;
  if (kept.isEmpty &&
      !dashboardWidgets.every(_retiredDashboardWidgets.contains)) {
    return platformDefaultDashboardWidgets;
  }
  return {DashboardWidget.currentOutbound, ...kept}.toList();
}

Object? _readDashboardWidgetsChosen(Map<dynamic, dynamic> json, String key) {
  if (json.containsKey(key)) {
    return json[key];
  }
  final saved = json['dashboardWidgets'];
  if (saved is! List) {
    return false;
  }
  final widgets = dashboardWidgetsFromJson(saved);
  // A backup carries another platform's default across.
  return !const [
    defaultDashboardWidgets,
    _androidDefaultDashboardWidgets,
  ].any((defaults) => listEquals(widgets, defaults));
}

Object? _readSidebarExpanded(Map<dynamic, dynamic> json, String key) {
  return json.containsKey(key) ? json[key] : json['showLabel'];
}

Object? _readTabAnimation(Map<dynamic, dynamic> json, String key) {
  if (json.containsKey(key)) {
    return json[key];
  }
  return switch (json['isAnimateToPage']) {
    true => TabAnimation.slide.name,
    false => TabAnimation.fade.name,
    _ => null,
  };
}

Object? _readAppSettingProps(Map<dynamic, dynamic> json, String key) =>
    json[key] ?? const <String, Object?>{};

@freezed
abstract class Filter with _$Filter {
  const factory Filter({required String label, required String regex}) =
      _Filter;

  factory Filter.fromJson(Map<String, Object?> json) => _$FilterFromJson(json);
}

// The platform-aware fromJson uses a block body, so Freezed cannot infer
// serializer generation from the usual expression-bodied factory.
@Freezed(fromJson: true, toJson: true)
abstract class AppSettingProps with _$AppSettingProps {
  const factory AppSettingProps({
    String? locale,
    @Default(defaultDashboardWidgets)
    @JsonKey(fromJson: dashboardWidgetsFromJson)
    List<DashboardWidget> dashboardWidgets,

    /// The wide dashboard keeps its full arrangement until this is set.
    @Default(false)
    @JsonKey(readValue: _readDashboardWidgetsChosen)
    bool dashboardWidgetsChosen,

    /// Separate from the dashboard layout and any provider-supplied cards.
    @Default(defaultDiagnosticsWidgets)
    @JsonKey(fromJson: _diagnosticsWidgetsFromJson)
    List<DashboardWidget> diagnosticsWidgets,
    @Default(false) bool onlyStatisticsProxy,
    @Default(true) bool showNotificationStopAction,
    @Default(false) bool autoLaunch,
    @Default(false) bool silentLaunch,
    @Default(false) bool autoRun,
    @Default(false) bool openLogs,
    @Default(true) bool closeConnections,
    @Default(RequestFeed.live) RequestFeed requestFeed,
    @Default(defaultTestUrl) String testUrl,
    @Default(defaultDelayTestTimeout) int delayTestTimeout,

    /// The server-list order in each mode, stored separately: the rules list and the simple
    /// portal show different builds of one subscription and are ordered for different reasons.
    @Default('') String portalSortRules,
    @Default('') String portalSortXray,

    /// The filters the owner hid and the order he put them in, per mode. A row of chips is a
    /// workspace, not a session: a filter turned off must stay off after a restart.
    @Default([]) List<String> portalHiddenFiltersRules,
    @Default([]) List<String> portalHiddenFiltersXray,
    @Default([]) List<String> portalFilterOrderRules,
    @Default([]) List<String> portalFilterOrderXray,

    /// App-owned AUTO choice exclusions. These never edit a subscription's routing.
    /// A saved empty list means the owner deliberately allowed every country.
    @Default(['RU', 'CN']) List<String> portalAutoExcludedCountries,

    /// Per-server AUTO choice exclusions, keyed by profile: a server name belongs to
    /// the subscription it was delivered in, so an exclusion on one profile must never
    /// hide a server on another. A saved list is the whole truth for that profile — the
    /// automatic fastest choice skips its names, everything else (including a re-checked
    /// RU/CN row) stays eligible, and manual picks are never blocked. No key for a
    /// profile means the editor was never saved for it and the country ban
    /// ([portalAutoExcludedCountries], RU/CN by default) still decides; a saved empty
    /// list is a deliberate allow-everything decision. See `core/auto_node_exclusions.dart`
    /// for the reads and writes.
    @Default({}) Map<String, List<String>> portalAutoExcludedNodes,

    /// The filter chip the strip had open, per mode. Its own key for the same reason the
    /// order has one: the two lists are different builds of a subscription, and a group
    /// highlighted in one says nothing about the other.
    @Default('') String portalGroupRules,
    @Default('') String portalGroupXray,

    /// Which profile each of those names belongs to. A group named in one subscription does
    /// not exist in another, so a name read under the wrong profile would empty the strip.
    @Default('') String portalGroupRulesProfile,
    @Default('') String portalGroupXrayProfile,

    /// How the filter chips are drawn (icon, icon + name, name). Stored because
    /// a view the owner chose is a choice, not a session: it comes back after a restart
    /// instead of falling back to the default while nobody is looking.
    @Default(1) int portalDisplay,

    /// Auto-ping, per mode: two switches and two periods, stored apart.
    /// The engine (mihomo) times its nodes natively and the rules switch only
    /// chooses whether the owner's interval overrides the subscription's own.
    /// Since 0.7.93 the fresh/default period is per platform — 600 s on an
    /// Android phone, 120 s on Android TV and on desktop — and Mihomo no
    /// longer starts as "as in the subscription"; the simple portal's child
    /// (Xray) keeps its schedule on by default. The compile-time defaults here
    /// are the stationary (TV/desktop) 120 s; the phone's 600 s is applied in
    /// [AppSettingProps.fromJson] because a const default cannot see the
    /// platform. The owner sees one control per list, and each list remembers
    /// its own number — a period chosen for the engine must not become the
    /// child's, and vice versa.
    @JsonKey(unknownEnumValue: PingAlgorithm.native)
    @Default(PingAlgorithm.native)
    PingAlgorithm portalPingXrayAlgorithm,
    @Default(true) bool portalPingRulesEnabled,
    @Default(120) int portalPingRulesInterval,
    @Default(false) bool portalPingRulesAsInSubscription,
    @Default(true) bool portalPingXrayEnabled,
    /// Whether Portal automatically changes the Xray server after periodic pings.
    /// This does not control measurements or the panel's own reserve policy.
    @Default(false) bool portalXrayAutoSelectEnabled,
    @Default(120) int portalPingXrayInterval,

    /// Which default policy this settings file has already been migrated to.
    /// 0 (absent) is a pre-0.7.93 file: its old untouched 120 s / as-in-the-
    /// subscription values are moved to this platform's 0.7.93 default (600 s
    /// on an Android phone, 120 s on Android TV and desktop), while every
    /// explicit historical choice is preserved. Once this is 1, every stored
    /// auto-ping value is the owner's and is never migrated again.
    @Default(0) int portalAutoPingPolicyVersion,

    /// The server picked in each mode, kept apart for the same reason the order is: the
    /// rules list names the engine's servers, the simple portal names the child's, and a
    /// name picked in one means nothing in the other.
    ///
    /// Both are keyed by profile: a name belongs to the subscription it was delivered in, so
    /// a pick made on one profile must never move the highlight on another. See
    /// `models/portal_selection.dart` for the reads and writes.
    @Default({}) Map<String, String> portalXrayPicks,

    /// A remembered selection overrides AUTO exclusions only after an explicit row tap.
    /// Older automatic picks have no marker and are re-evaluated on upgrade.
    @Default({}) Map<String, String> portalXrayManualPicks,
    @Default({}) Map<String, Map<String, String>> portalRulesPicks,

    /// The deterministic fallback each filter activates onto when it was never explicitly
    /// picked: the first url-test member of that filter (or its first real member), assigned
    /// once when the configuration first loads. It is keyed by profile beside the picks, but
    /// kept apart from [portalRulesPicks] so a fallback never masquerades as a chosen server.
    /// See `models/portal_selection.dart` for the reads and writes.
    @Default({}) Map<String, Map<String, String>> portalRuleFallbacks,

    /// The shape these picks had before they were per profile: one Xray name and one filter
    /// map for every subscription. Read once while nothing has been picked in the new shape,
    /// then cleared by the first successful pick — a migration, not a second source of truth.
    @Default({}) Map<String, String> portalSelectionRules,
    @Default('') String portalSelectionXray,
    @Default(TabAnimation.fade)
    @JsonKey(readValue: _readTabAnimation)
    TabAnimation tabAnimation,
    // Retired with the bottom bar: stored and restored, never read.
    @JsonKey(includeFromJson: false, includeToJson: false)
    @Default(true)
    bool floatingNavigationBar,

    /// On by default: an app that can update itself should say so when there is a new
    /// build, without the owner having to find a switch first.
    @Default(true) bool autoCheckUpdate,

    /// Whether the portal asks a public address service (api.ipify.org) for its own
    /// egress address. Off by default: the request is a third-party network call every
    /// 30 s while the app runs and is not needed to carry traffic. The owner can turn
    /// it on when he wants to see which address his traffic leaves by.
    @Default(false) bool portalCheckIp,

    /// Whether the portal's own diagnostic record is written (portal-status.log heartbeat
    /// every 5 s, portal-transitions.log, the notes). Off by default: it is a background
    /// wake and file write per 5 s for diagnostics only, never part of carrying traffic.
    @Default(false) bool portalTelemetryEnabled,

    /// The release tag the user hid; automatic checks skip only that one.
    String? hiddenUpdate,

    /// The one-time explanation shown shortly after the first connection, when the numbers
    /// appear: what a delay is and what it is not.
    @Default(false) bool delayExplained,

    /// Whether the general tour was completed or dismissed. Persisted so a
    /// returning user is never auto-prompted again, including after an upgrade.
    @Default(false) bool tutorialSeen,

    /// Only unfinished tours use this version to decide where to resume.
    @Default(1) int tutorialVersion,

    /// The step the tour stopped on, so a tour interrupted by a restart resumes where it was.
    @Default(0) int tutorialStep,

    /// The Simple portal's first-entry intro has been shown. Its own flag, apart from
    /// [tutorialSeen] and [tutorialVersion]: completing the general tour must never
    /// mark the simple intro seen, and vice versa. The dashboard owns showing and
    /// marking it.
    @Default(false) bool portalSimpleIntroSeen,
    @Default(true)
    @JsonKey(readValue: _readSidebarExpanded)
    bool sidebarExpanded,
    @Default(0) int acceptedDisclaimerVersion,
    @Default(false) bool minimizeOnExit,
    @Default(false) bool menuBarMode,
    @Default(false) bool hidden,
    @Default(false) bool developerMode,

    /// Permit interactive agent pairing. Never persist a grant, PIN,
    /// session or listener; each pairing needs fresh on-device consent.
    @Default(false) bool agentAccessEnabled,
    @Default(RestoreStrategy.compatible) RestoreStrategy restoreStrategy,
    @Default(true) bool showTrayTitle,
    @Default(true) bool monochromeTrayIcon,
    // Retired from the settings: a stored or restored false is never read back.
    @JsonKey(includeFromJson: false, includeToJson: false)
    @Default(true)
    bool checkCertificate,
    @Default(defaultFilters) List<Filter> filters,
    @Default(false) bool hideIp,
    @Default(true) bool vibration,
    @Default(false) bool editorLineWrap,
    @Default(EditorFontSize.standard) EditorFontSize editorFontSize,
    @Default([]) List<String> serviceOrder,
    @Default([]) List<String> disabledServices,
    @Default({}) Map<String, Map<String, double>> tableColumnWidths,
    @Default({}) Map<String, int> subscriptionNotices,
    @Default({}) Set<String> ownedSettings,

    /// Special flags the panel set, put back once its headers drop them.
    @Default({}) Set<String> panelSetSettings,

    /// The profile update whose panel headers the settings last took.
    String? appliedHeadersUpdate,
  }) = _AppSettingProps;

  factory AppSettingProps.fromJson(
    Map<String, Object?> json, {
    bool? isWindows,
  }) {
    final parsed = _$AppSettingPropsFromJson(json);
    return _applyAutoPingPolicy(
      json,
      json.containsKey('minimizeOnExit')
          ? parsed
          : parsed.copyWith(minimizeOnExit: isWindows ?? system.isWindows),
    );
  }

  factory AppSettingProps.safeFromJson(Map<String, Object?>? json) {
    if (json == null) {
      return defaultPlatformAppSettingProps();
    }
    return decodeSalvaging('app settings', json, AppSettingProps.fromJson);
  }
}

const autoPingPolicyVersion = 2;

/// The settings a fresh install starts with on this platform.
///
/// The compile-time defaults are the stationary TV/desktop 120 s; an Android
/// phone starts at 600 s in both cores. Only Windows hides to the tray on close
/// by default; a saved minimizeOnExit value always takes precedence.
AppSettingProps defaultPlatformAppSettingProps({
  List<DashboardWidget>? dashboardWidgets,
  bool? isWindows,
}) {
  final seconds = autoPingDefaultSeconds(
    mobile: system.isMobile,
    tv: system.isTV,
  );
  return AppSettingProps(
    dashboardWidgets: dashboardWidgets ?? defaultDashboardWidgets,
    portalPingRulesInterval: seconds,
    portalPingXrayInterval: seconds,
    minimizeOnExit: isWindows ?? system.isWindows,
  );
}

/// Applies the 0.7.93 auto-ping defaults for this platform once.
///
/// A period the file never stored starts at this platform's default (600 s on
/// an Android phone, 120 s on Android TV and desktop) — also for a later file
/// that predates a key. A pre-0.7.93 file whose only values are the untouched
/// legacy defaults (Mihomo 120 s as-in-the-subscription, Xray 120 s) is moved
/// to the platform default with Mihomo as an explicit interval. Every explicit
/// historical choice — an override stored as `asInSubscription = false` even
/// at 120 s, a subscription choice with a non-default stored number, any other
/// period, and either off switch — survives unchanged. Later files carry
/// [autoPingPolicyVersion] and are never migrated again.
AppSettingProps _applyAutoPingPolicy(
  Map<String, Object?> json,
  AppSettingProps parsed,
) {
  final defaultSeconds = autoPingDefaultSeconds(
    mobile: system.isMobile,
    tv: system.isTV,
  );
  var rulesInterval = json.containsKey('portalPingRulesInterval')
      ? parsed.portalPingRulesInterval
      : defaultSeconds;
  var rulesAsInSubscription = parsed.portalPingRulesAsInSubscription;
  var xrayInterval = json.containsKey('portalPingXrayInterval')
      ? parsed.portalPingXrayInterval
      : defaultSeconds;
  final needsPolicy =
      parsed.portalAutoPingPolicyVersion < autoPingPolicyVersion &&
      (json.containsKey('portalPingRulesInterval') ||
          json.containsKey('portalPingRulesAsInSubscription') ||
          json.containsKey('portalPingXrayInterval'));
  if (needsPolicy) {
    if (parsed.portalAutoPingPolicyVersion < 1) {
      // Mihomo's old default was 120 s with the subscription's timing in charge.
      // A stored 120 s override (asInSubscription=false) or any other interval
      // paired with asInSubscription=true is an explicit owner choice and stays.
      if (rulesAsInSubscription && rulesInterval == 120) {
        rulesInterval = defaultSeconds;
        rulesAsInSubscription = false;
      }
      // Xray's old untouched default was 120 s; an explicit off switch is
      // preserved by the boolean itself.
      if (json.containsKey('portalPingXrayInterval') && xrayInterval == 120) {
        xrayInterval = defaultSeconds;
      }
    }
    if (parsed.portalAutoPingPolicyVersion < 2) {
      // 0.8.10: the very short stops cost battery and radio wake-ups; an owner
      // who still carries 30 s or 2 minutes moves to this platform's default
      // once (600 s on a phone, 120 s on TV and desktop).
      if (xrayInterval == 30 || xrayInterval == 120) {
        xrayInterval = defaultSeconds;
      }
      if (!rulesAsInSubscription &&
          (rulesInterval == 30 || rulesInterval == 120)) {
        rulesInterval = defaultSeconds;
      }
    }
  }
  return parsed.copyWith(
    portalPingRulesInterval: rulesInterval,
    portalPingRulesAsInSubscription: rulesAsInSubscription,
    portalPingXrayInterval: xrayInterval,
    portalAutoPingPolicyVersion:
        parsed.portalAutoPingPolicyVersion < autoPingPolicyVersion
        ? autoPingPolicyVersion
        : parsed.portalAutoPingPolicyVersion,
  );
}

@freezed
abstract class AccessControlProps with _$AccessControlProps {
  const factory AccessControlProps({
    @Default(false) bool enable,
    @Default(AccessControlMode.rejectSelected) AccessControlMode mode,
    @Default([]) List<String> acceptList,
    @Default([]) List<String> rejectList,
    // Desktop discovery can miss portable apps. Keep explicit imports separate
    // from stale installed selections and from the other mode's choices.
    @JsonKey(includeIfNull: false) Set<String>? importedAcceptNames,
    @JsonKey(includeIfNull: false) Set<String>? importedRejectNames,
    @Default(AccessSortType.none) AccessSortType sort,
    @Default(true) bool isFilterSystemApp,
    @Default(true) bool isFilterNonInternetApp,
  }) = _AccessControlProps;

  factory AccessControlProps.fromJson(Map<String, Object?> json) =>
      _$AccessControlPropsFromJson(json);
}

extension AccessControlPropsExt on AccessControlProps {
  bool get hasPackages => acceptList.isNotEmpty || rejectList.isNotEmpty;

  List<String> get currentList => switch (mode) {
    AccessControlMode.acceptSelected => acceptList,
    AccessControlMode.rejectSelected => rejectList,
  };

  Set<String> get currentImports => switch (mode) {
    AccessControlMode.acceptSelected => importedAcceptNames ?? const {},
    AccessControlMode.rejectSelected => importedRejectNames ?? const {},
  };

  AccessControlProps copyWithNewList(
    List<String> value, {
    bool imported = false,
  }) {
    final names = imported
        ? value.toSet()
        : value.where(currentImports.contains).toSet();
    final imports = names.isEmpty ? null : names;
    return switch (mode) {
      AccessControlMode.acceptSelected => copyWith(
        acceptList: value,
        importedAcceptNames: imports,
      ),
      AccessControlMode.rejectSelected => copyWith(
        rejectList: value,
        importedRejectNames: imports,
      ),
    };
  }

  /// The profile's app lists always bound the tunnel and the picked apps
  /// only narrow them; Android's VPN allows apps or disallows them, never both.
  AccessControlProps withPackages({
    required List<String> include,
    required List<String> exclude,
  }) {
    if (include.isEmpty && exclude.isEmpty) {
      return this;
    }
    final accepting = enable && mode == AccessControlMode.acceptSelected;
    final rejecting = enable && mode == AccessControlMode.rejectSelected;
    if (include.isEmpty && !accepting) {
      return copyWith(
        enable: true,
        mode: AccessControlMode.rejectSelected,
        rejectList: {if (rejecting) ...rejectList, ...exclude}.toList(),
      );
    }
    final picked = acceptList.toSet();
    final excluded = {...exclude, if (rejecting) ...rejectList};
    return copyWith(
      enable: true,
      mode: AccessControlMode.acceptSelected,
      acceptList: {
        for (final name in include.isEmpty ? acceptList : include)
          if (!excluded.contains(name) &&
              (!accepting || include.isEmpty || picked.contains(name)))
            name,
      }.toList(),
    );
  }
}

@freezed
abstract class WindowProps with _$WindowProps {
  const factory WindowProps({
    @Default(0) double width,
    @Default(0) double height,
    double? top,
    double? left,
    double? scale,
  }) = _WindowProps;

  factory WindowProps.fromJson(Map<String, Object?>? json) =>
      json == null ? const WindowProps() : _$WindowPropsFromJson(json);
}

/// Four dashboard columns at full density beside the expanded sidebar, with
/// room for the Windows and Linux title bar.
/// Below maxMobileWidth, so a fresh install opens in the phone layout.
const defaultWindowSize = Size(450, 900);

extension WindowPropsExt on WindowProps {
  Size? get savedSize {
    final size = Size(width, height);
    return size.isEmpty ? null : size;
  }

  Size get size => savedSize ?? defaultWindowSize;
}

@freezed
abstract class VpnProps with _$VpnProps {
  const factory VpnProps({
    @Default(true) bool enable,
    @Default(false) bool systemProxy,
    @Default(true) bool ipv6,
    @Default(false) bool allowBypass,
    @Default(false) bool dnsHijacking,
    @Default(defaultAccessControlProps) AccessControlProps accessControlProps,
  }) = _VpnProps;

  factory VpnProps.fromJson(Map<String, Object?>? json) =>
      json == null ? defaultVpnProps : _$VpnPropsFromJson(json);
}

@freezed
abstract class AuthenticationProps with _$AuthenticationProps {
  const factory AuthenticationProps({
    @Default(false) bool enable,
    @Default('') String username,
    @Default('') String password,
  }) = _AuthenticationProps;

  factory AuthenticationProps.fromJson(Map<String, Object?>? json) =>
      json == null
      ? defaultAuthenticationProps
      : _$AuthenticationPropsFromJson(json);
}

extension AuthenticationPropsExt on AuthenticationProps {
  List<String> get credentials =>
      enable && username.isNotEmpty ? ['$username:$password'] : [];
}

@freezed
abstract class NetworkProps with _$NetworkProps {
  const factory NetworkProps({
    @Default(false) bool systemProxy,
    @Default(defaultBypassDomain) List<String> bypassDomain,
    @Default(true) bool bypassPrivateRoute,
    @Default(true) bool autoSetSystemDns,
    @Default(false) bool appendSystemDns,
    @Default(defaultAuthenticationProps) AuthenticationProps authentication,
  }) = _NetworkProps;

  factory NetworkProps.fromJson(Map<String, Object?>? json) =>
      json == null ? const NetworkProps() : _$NetworkPropsFromJson(json);
}

/// Reads the styles named `standard`, `icon` and `none` before they became
/// [ProxiesIconStyle.filled], [ProxiesIconStyle.plain] and
/// [ProxiesIconStyle.hidden].
ProxiesIconStyle proxiesIconStyleSafeFromJson(Object? iconStyle) {
  return switch (iconStyle) {
    'filled' || 'standard' => ProxiesIconStyle.filled,
    'plain' || 'icon' => ProxiesIconStyle.plain,
    'hidden' || 'none' => ProxiesIconStyle.hidden,
    _ => ProxiesIconStyle.filled,
  };
}

ProxyCardType proxyCardTypeSafeFromJson(Object? cardType) {
  return switch (cardType) {
    'loose' || 'expand' => ProxyCardType.loose,
    'standard' || 'shrink' => ProxyCardType.standard,
    'compact' || 'min' => ProxyCardType.compact,
    'oneline' => ProxyCardType.oneline,
    _ => ProxyCardType.standard,
  };
}

@freezed
abstract class ProxiesStyleProps with _$ProxiesStyleProps {
  const factory ProxiesStyleProps({
    @Default(ProxiesType.list) ProxiesType type,
    @Default(ProxiesSortType.none) ProxiesSortType sortType,
    @Default(ProxiesLayout.standard) ProxiesLayout layout,
    @Default(ProxiesIconStyle.filled)
    @JsonKey(fromJson: proxiesIconStyleSafeFromJson)
    ProxiesIconStyle iconStyle,
    @Default(ProxyCardType.standard)
    @JsonKey(fromJson: proxyCardTypeSafeFromJson)
    ProxyCardType cardType,
    @Default(false) bool hideTimeoutProxies,
  }) = _ProxiesStyleProps;

  factory ProxiesStyleProps.fromJson(Map<String, Object?>? json) => json == null
      ? defaultProxiesStyleProps
      : _$ProxiesStylePropsFromJson(json);
}

@freezed
abstract class TextScale with _$TextScale {
  const factory TextScale({
    @Default(false) bool enable,
    @Default(1.0) double scale,
  }) = _TextScale;

  factory TextScale.fromJson(Map<String, Object?> json) =>
      _$TextScaleFromJson(json);
}

// Older configs name one of Material's nine scheme variants instead.
Object? _readColorStyle(Map<dynamic, dynamic> json, String key) {
  if (json.containsKey(key)) {
    return json[key];
  }
  return switch (json['schemeVariant']) {
    'monochrome' => ColorStyle.monochrome.name,
    'tonalSpot' || 'neutral' => ColorStyle.soft.name,
    _ => null,
  };
}

// Older configs say whether glass is on.
Object? _readLiquidGlass(Map<dynamic, dynamic> json, String key) {
  return switch (json[key]) {
    true => LiquidGlassMode.standard.name,
    false => LiquidGlassMode.none.name,
    final value => value,
  };
}

@freezed
abstract class ThemeProps with _$ThemeProps {
  const factory ThemeProps({
    int? primaryColor,
    @Default(defaultPrimaryColors) List<int> primaryColors,
    @Default(ThemeMode.system) ThemeMode themeMode,
    @Default(ThemeStyle.space) ThemeStyle style,
    @Default(ColorStyle.vivid)
    @JsonKey(readValue: _readColorStyle)
    ColorStyle colorStyle,
    @Default(false) bool pureBlack,
    @Default(false) bool sidebarBlur,
    @Default(LiquidGlassMode.none)
    @JsonKey(readValue: _readLiquidGlass)
    LiquidGlassMode liquidGlass,
    @Default(TextScale()) TextScale textScale,
    // `fontFamily` held the names of a removed enum, which old configs may
    // still carry.
    @JsonKey(name: 'systemFontFamily') String? fontFamily,
  }) = _ThemeProps;

  factory ThemeProps.fromJson(Map<String, Object?> json) =>
      _$ThemePropsFromJson(json);

  factory ThemeProps.safeFromJson(Map<String, Object?>? json) {
    if (json == null) {
      return defaultThemeProps;
    }
    return decodeSalvaging('theme settings', json, ThemeProps.fromJson);
  }
}

@freezed
abstract class Config with _$Config {
  const factory Config({
    int? currentProfileId,
    int? networkProfileId,
    int? simpleProfileId,
    SimplePortalFormat? simpleProfileFormat,
    String? simpleProfileVariantId,
    @Default([]) List<HotKeyAction> hotKeyActions,
    @JsonKey(
      fromJson: AppSettingProps.safeFromJson,
      readValue: _readAppSettingProps,
    )
    @Default(defaultAppSettingProps)
    AppSettingProps appSettingProps,
    DAVProps? davProps,
    @Default(defaultNetworkProps) NetworkProps networkProps,
    @Default(defaultVpnProps) VpnProps vpnProps,
    @JsonKey(fromJson: ThemeProps.safeFromJson) required ThemeProps themeProps,
    @Default(defaultProxiesStyleProps) ProxiesStyleProps proxiesStyleProps,
    // A new key opens every window once at defaultWindowSize.
    @Default(defaultWindowProps)
    @JsonKey(name: 'windowGeometry')
    WindowProps windowProps,
    @Default(defaultClashConfig) PatchClashConfig patchClashConfig,
    @Default([]) List<String> excludeSSIDs,
  }) = _Config;

  factory Config.fromJson(Map<String, Object?> json) =>
      decodeSalvaging('config', json, Config.strictFromJson);

  factory Config.strictFromJson(Map<String, Object?> json) =>
      _withLegacyOverrideDns(
        _$ConfigFromJson(_withLegacyRouteMode(json)),
        json,
      );

  factory Config.realFromJson(Map<String, Object?>? json) {
    if (json == null) {
      return Config(
        themeProps: defaultThemeProps,
        hotKeyActions: defaultHotKeyActions,
        appSettingProps: defaultPlatformAppSettingProps(
          dashboardWidgets: platformDefaultDashboardWidgets,
        ),
      );
    }
    return Config.fromJson(json);
  }
}

const _legacyOverrideDnsKey = 'overrideDns';

/// An off `overrideDns` left a profile's own DNS section alone.
Config _withLegacyOverrideDns(Config config, Map<String, Object?> json) {
  if (!json.containsKey(_legacyOverrideDnsKey)) {
    return config;
  }
  final keys = json[_legacyOverrideDnsKey] == true
      ? config.patchClashConfig.dnsOverrideKeys.intersection(
          DnsOverrideKey.normalProfileKeys,
        )
      : <DnsOverrideKey>{};
  return config.copyWith.patchClashConfig(dnsOverrideKeys: keys);
}

Map<String, Object?> _withLegacyRouteMode(Map<String, Object?> json) {
  final network = json['networkProps'];
  if (network is! Map ||
      !network.containsKey('routeMode') ||
      network.containsKey('bypassPrivateRoute')) {
    return json;
  }
  final bypassPrivate = network['routeMode'] == 'bypassPrivate';
  final clash = json['patchClashConfig'];
  final tun = clash is Map ? clash['tun'] : null;
  return {
    ...json,
    'networkProps': {
      ...Map<String, Object?>.from(network),
      'bypassPrivateRoute': bypassPrivate,
    },
    if (bypassPrivate && clash is Map && tun is Map)
      'patchClashConfig': {
        ...Map<String, Object?>.from(clash),
        'tun': {...Map<String, Object?>.from(tun), 'route-address': <String>[]},
      },
  };
}
