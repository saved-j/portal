// GENERATED CODE - DO NOT MODIFY BY HAND

part of '../config.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_Filter _$FilterFromJson(Map<String, dynamic> json) =>
    _Filter(label: json['label'] as String, regex: json['regex'] as String);

Map<String, dynamic> _$FilterToJson(_Filter instance) => <String, dynamic>{
  'label': instance.label,
  'regex': instance.regex,
};

_AppSettingProps _$AppSettingPropsFromJson(
  Map<String, dynamic> json,
) => _AppSettingProps(
  locale: json['locale'] as String?,
  dashboardWidgets: json['dashboardWidgets'] == null
      ? defaultDashboardWidgets
      : dashboardWidgetsFromJson(json['dashboardWidgets'] as List?),
  dashboardWidgetsChosen:
      _readDashboardWidgetsChosen(json, 'dashboardWidgetsChosen') as bool? ??
      false,
  diagnosticsWidgets: json['diagnosticsWidgets'] == null
      ? defaultDiagnosticsWidgets
      : _diagnosticsWidgetsFromJson(json['diagnosticsWidgets'] as List),
  onlyStatisticsProxy: json['onlyStatisticsProxy'] as bool? ?? false,
  showNotificationStopAction:
      json['showNotificationStopAction'] as bool? ?? true,
  autoLaunch: json['autoLaunch'] as bool? ?? false,
  silentLaunch: json['silentLaunch'] as bool? ?? false,
  autoRun: json['autoRun'] as bool? ?? false,
  openLogs: json['openLogs'] as bool? ?? false,
  closeConnections: json['closeConnections'] as bool? ?? true,
  requestFeed:
      $enumDecodeNullable(_$RequestFeedEnumMap, json['requestFeed']) ??
      RequestFeed.live,
  testUrl: json['testUrl'] as String? ?? defaultTestUrl,
  delayTestTimeout:
      (json['delayTestTimeout'] as num?)?.toInt() ?? defaultDelayTestTimeout,
  portalSortRules: json['portalSortRules'] as String? ?? '',
  portalSortXray: json['portalSortXray'] as String? ?? '',
  portalHiddenFiltersRules:
      (json['portalHiddenFiltersRules'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      const [],
  portalHiddenFiltersXray:
      (json['portalHiddenFiltersXray'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      const [],
  portalFilterOrderRules:
      (json['portalFilterOrderRules'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      const [],
  portalFilterOrderXray:
      (json['portalFilterOrderXray'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      const [],
  portalAutoExcludedCountries:
      (json['portalAutoExcludedCountries'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      const ['RU', 'CN'],
  portalAutoExcludedNodes:
      (json['portalAutoExcludedNodes'] as Map<String, dynamic>?)?.map(
        (k, e) =>
            MapEntry(k, (e as List<dynamic>).map((e) => e as String).toList()),
      ) ??
      const {},
  portalGroupRules: json['portalGroupRules'] as String? ?? '',
  portalGroupXray: json['portalGroupXray'] as String? ?? '',
  portalGroupRulesProfile: json['portalGroupRulesProfile'] as String? ?? '',
  portalGroupXrayProfile: json['portalGroupXrayProfile'] as String? ?? '',
  portalDisplay: (json['portalDisplay'] as num?)?.toInt() ?? 1,
  portalPingXrayAlgorithm:
      $enumDecodeNullable(
        _$PingAlgorithmEnumMap,
        json['portalPingXrayAlgorithm'],
        unknownValue: PingAlgorithm.native,
      ) ??
      PingAlgorithm.native,
  portalPingRulesEnabled: json['portalPingRulesEnabled'] as bool? ?? true,
  portalPingRulesInterval:
      (json['portalPingRulesInterval'] as num?)?.toInt() ?? 120,
  portalPingRulesAsInSubscription:
      json['portalPingRulesAsInSubscription'] as bool? ?? false,
  portalPingXrayEnabled: json['portalPingXrayEnabled'] as bool? ?? true,
  portalXrayAutoSelectEnabled:
      json['portalXrayAutoSelectEnabled'] as bool? ?? false,
  portalPingXrayInterval:
      (json['portalPingXrayInterval'] as num?)?.toInt() ?? 120,
  portalAutoPingPolicyVersion:
      (json['portalAutoPingPolicyVersion'] as num?)?.toInt() ?? 0,
  portalXrayPicks:
      (json['portalXrayPicks'] as Map<String, dynamic>?)?.map(
        (k, e) => MapEntry(k, e as String),
      ) ??
      const {},
  portalXrayManualPicks:
      (json['portalXrayManualPicks'] as Map<String, dynamic>?)?.map(
        (k, e) => MapEntry(k, e as String),
      ) ??
      const {},
  portalRulesPicks:
      (json['portalRulesPicks'] as Map<String, dynamic>?)?.map(
        (k, e) => MapEntry(k, Map<String, String>.from(e as Map)),
      ) ??
      const {},
  portalRuleFallbacks:
      (json['portalRuleFallbacks'] as Map<String, dynamic>?)?.map(
        (k, e) => MapEntry(k, Map<String, String>.from(e as Map)),
      ) ??
      const {},
  portalSelectionRules:
      (json['portalSelectionRules'] as Map<String, dynamic>?)?.map(
        (k, e) => MapEntry(k, e as String),
      ) ??
      const {},
  portalSelectionXray: json['portalSelectionXray'] as String? ?? '',
  tabAnimation:
      $enumDecodeNullable(
        _$TabAnimationEnumMap,
        _readTabAnimation(json, 'tabAnimation'),
      ) ??
      TabAnimation.fade,
  autoCheckUpdate: json['autoCheckUpdate'] as bool? ?? true,
  portalCheckIp: json['portalCheckIp'] as bool? ?? false,
  portalTelemetryEnabled: json['portalTelemetryEnabled'] as bool? ?? false,
  hiddenUpdate: json['hiddenUpdate'] as String?,
  delayExplained: json['delayExplained'] as bool? ?? false,
  tutorialSeen: json['tutorialSeen'] as bool? ?? false,
  tutorialVersion: (json['tutorialVersion'] as num?)?.toInt() ?? 1,
  tutorialStep: (json['tutorialStep'] as num?)?.toInt() ?? 0,
  portalSimpleIntroSeen: json['portalSimpleIntroSeen'] as bool? ?? false,
  sidebarExpanded:
      _readSidebarExpanded(json, 'sidebarExpanded') as bool? ?? true,
  acceptedDisclaimerVersion:
      (json['acceptedDisclaimerVersion'] as num?)?.toInt() ?? 0,
  minimizeOnExit: json['minimizeOnExit'] as bool? ?? false,
  menuBarMode: json['menuBarMode'] as bool? ?? false,
  hidden: json['hidden'] as bool? ?? false,
  developerMode: json['developerMode'] as bool? ?? false,
  agentAccessEnabled: json['agentAccessEnabled'] as bool? ?? false,
  restoreStrategy:
      $enumDecodeNullable(_$RestoreStrategyEnumMap, json['restoreStrategy']) ??
      RestoreStrategy.compatible,
  showTrayTitle: json['showTrayTitle'] as bool? ?? true,
  monochromeTrayIcon: json['monochromeTrayIcon'] as bool? ?? true,
  filters:
      (json['filters'] as List<dynamic>?)
          ?.map((e) => Filter.fromJson(e as Map<String, dynamic>))
          .toList() ??
      defaultFilters,
  hideIp: json['hideIp'] as bool? ?? false,
  vibration: json['vibration'] as bool? ?? true,
  editorLineWrap: json['editorLineWrap'] as bool? ?? false,
  editorFontSize:
      $enumDecodeNullable(_$EditorFontSizeEnumMap, json['editorFontSize']) ??
      EditorFontSize.standard,
  serviceOrder:
      (json['serviceOrder'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      const [],
  disabledServices:
      (json['disabledServices'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      const [],
  tableColumnWidths:
      (json['tableColumnWidths'] as Map<String, dynamic>?)?.map(
        (k, e) => MapEntry(
          k,
          (e as Map<String, dynamic>).map(
            (k, e) => MapEntry(k, (e as num).toDouble()),
          ),
        ),
      ) ??
      const {},
  subscriptionNotices:
      (json['subscriptionNotices'] as Map<String, dynamic>?)?.map(
        (k, e) => MapEntry(k, (e as num).toInt()),
      ) ??
      const {},
  ownedSettings:
      (json['ownedSettings'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toSet() ??
      const {},
  panelSetSettings:
      (json['panelSetSettings'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toSet() ??
      const {},
  appliedHeadersUpdate: json['appliedHeadersUpdate'] as String?,
);

Map<String, dynamic> _$AppSettingPropsToJson(
  _AppSettingProps instance,
) => <String, dynamic>{
  'locale': instance.locale,
  'dashboardWidgets': instance.dashboardWidgets
      .map((e) => _$DashboardWidgetEnumMap[e]!)
      .toList(),
  'dashboardWidgetsChosen': instance.dashboardWidgetsChosen,
  'diagnosticsWidgets': instance.diagnosticsWidgets
      .map((e) => _$DashboardWidgetEnumMap[e]!)
      .toList(),
  'onlyStatisticsProxy': instance.onlyStatisticsProxy,
  'showNotificationStopAction': instance.showNotificationStopAction,
  'autoLaunch': instance.autoLaunch,
  'silentLaunch': instance.silentLaunch,
  'autoRun': instance.autoRun,
  'openLogs': instance.openLogs,
  'closeConnections': instance.closeConnections,
  'requestFeed': _$RequestFeedEnumMap[instance.requestFeed]!,
  'testUrl': instance.testUrl,
  'delayTestTimeout': instance.delayTestTimeout,
  'portalSortRules': instance.portalSortRules,
  'portalSortXray': instance.portalSortXray,
  'portalHiddenFiltersRules': instance.portalHiddenFiltersRules,
  'portalHiddenFiltersXray': instance.portalHiddenFiltersXray,
  'portalFilterOrderRules': instance.portalFilterOrderRules,
  'portalFilterOrderXray': instance.portalFilterOrderXray,
  'portalAutoExcludedCountries': instance.portalAutoExcludedCountries,
  'portalAutoExcludedNodes': instance.portalAutoExcludedNodes,
  'portalGroupRules': instance.portalGroupRules,
  'portalGroupXray': instance.portalGroupXray,
  'portalGroupRulesProfile': instance.portalGroupRulesProfile,
  'portalGroupXrayProfile': instance.portalGroupXrayProfile,
  'portalDisplay': instance.portalDisplay,
  'portalPingXrayAlgorithm':
      _$PingAlgorithmEnumMap[instance.portalPingXrayAlgorithm]!,
  'portalPingRulesEnabled': instance.portalPingRulesEnabled,
  'portalPingRulesInterval': instance.portalPingRulesInterval,
  'portalPingRulesAsInSubscription': instance.portalPingRulesAsInSubscription,
  'portalPingXrayEnabled': instance.portalPingXrayEnabled,
  'portalXrayAutoSelectEnabled': instance.portalXrayAutoSelectEnabled,
  'portalPingXrayInterval': instance.portalPingXrayInterval,
  'portalAutoPingPolicyVersion': instance.portalAutoPingPolicyVersion,
  'portalXrayPicks': instance.portalXrayPicks,
  'portalXrayManualPicks': instance.portalXrayManualPicks,
  'portalRulesPicks': instance.portalRulesPicks,
  'portalRuleFallbacks': instance.portalRuleFallbacks,
  'portalSelectionRules': instance.portalSelectionRules,
  'portalSelectionXray': instance.portalSelectionXray,
  'tabAnimation': _$TabAnimationEnumMap[instance.tabAnimation]!,
  'autoCheckUpdate': instance.autoCheckUpdate,
  'portalCheckIp': instance.portalCheckIp,
  'portalTelemetryEnabled': instance.portalTelemetryEnabled,
  'hiddenUpdate': instance.hiddenUpdate,
  'delayExplained': instance.delayExplained,
  'tutorialSeen': instance.tutorialSeen,
  'tutorialVersion': instance.tutorialVersion,
  'tutorialStep': instance.tutorialStep,
  'portalSimpleIntroSeen': instance.portalSimpleIntroSeen,
  'sidebarExpanded': instance.sidebarExpanded,
  'acceptedDisclaimerVersion': instance.acceptedDisclaimerVersion,
  'minimizeOnExit': instance.minimizeOnExit,
  'menuBarMode': instance.menuBarMode,
  'hidden': instance.hidden,
  'developerMode': instance.developerMode,
  'agentAccessEnabled': instance.agentAccessEnabled,
  'restoreStrategy': _$RestoreStrategyEnumMap[instance.restoreStrategy]!,
  'showTrayTitle': instance.showTrayTitle,
  'monochromeTrayIcon': instance.monochromeTrayIcon,
  'filters': instance.filters,
  'hideIp': instance.hideIp,
  'vibration': instance.vibration,
  'editorLineWrap': instance.editorLineWrap,
  'editorFontSize': _$EditorFontSizeEnumMap[instance.editorFontSize]!,
  'serviceOrder': instance.serviceOrder,
  'disabledServices': instance.disabledServices,
  'tableColumnWidths': instance.tableColumnWidths,
  'subscriptionNotices': instance.subscriptionNotices,
  'ownedSettings': instance.ownedSettings.toList(),
  'panelSetSettings': instance.panelSetSettings.toList(),
  'appliedHeadersUpdate': instance.appliedHeadersUpdate,
};

const _$RequestFeedEnumMap = {
  RequestFeed.recent: 'recent',
  RequestFeed.live: 'live',
};

const _$PingAlgorithmEnumMap = {
  PingAlgorithm.beautiful: 'beautiful',
  PingAlgorithm.normal: 'normal',
  PingAlgorithm.native: 'native',
};

const _$TabAnimationEnumMap = {
  TabAnimation.slide: 'slide',
  TabAnimation.fade: 'fade',
};

const _$RestoreStrategyEnumMap = {
  RestoreStrategy.compatible: 'compatible',
  RestoreStrategy.override: 'override',
};

const _$EditorFontSizeEnumMap = {
  EditorFontSize.standard: 'standard',
  EditorFontSize.large: 'large',
  EditorFontSize.extraLarge: 'extraLarge',
};

const _$DashboardWidgetEnumMap = {
  DashboardWidget.currentOutbound: 'currentOutbound',
  DashboardWidget.announcement: 'announcement',
  DashboardWidget.networkSpeed: 'networkSpeed',
  DashboardWidget.outboundMode: 'outboundMode',
  DashboardWidget.vpnButton: 'vpnButton',
  DashboardWidget.networkTakeover: 'networkTakeover',
  DashboardWidget.serviceStatus: 'serviceStatus',
  DashboardWidget.profiles: 'profiles',
  DashboardWidget.proxyGroups: 'proxyGroups',
  DashboardWidget.connectionStats: 'connectionStats',
  DashboardWidget.intranetIp: 'intranetIp',
  DashboardWidget.memoryInfo: 'memoryInfo',
};

_AccessControlProps _$AccessControlPropsFromJson(Map<String, dynamic> json) =>
    _AccessControlProps(
      enable: json['enable'] as bool? ?? false,
      mode:
          $enumDecodeNullable(_$AccessControlModeEnumMap, json['mode']) ??
          AccessControlMode.rejectSelected,
      acceptList:
          (json['acceptList'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const [],
      rejectList:
          (json['rejectList'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const [],
      importedAcceptNames: (json['importedAcceptNames'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toSet(),
      importedRejectNames: (json['importedRejectNames'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toSet(),
      sort:
          $enumDecodeNullable(_$AccessSortTypeEnumMap, json['sort']) ??
          AccessSortType.none,
      isFilterSystemApp: json['isFilterSystemApp'] as bool? ?? true,
      isFilterNonInternetApp: json['isFilterNonInternetApp'] as bool? ?? true,
    );

Map<String, dynamic> _$AccessControlPropsToJson(_AccessControlProps instance) =>
    <String, dynamic>{
      'enable': instance.enable,
      'mode': _$AccessControlModeEnumMap[instance.mode]!,
      'acceptList': instance.acceptList,
      'rejectList': instance.rejectList,
      'importedAcceptNames': ?instance.importedAcceptNames?.toList(),
      'importedRejectNames': ?instance.importedRejectNames?.toList(),
      'sort': _$AccessSortTypeEnumMap[instance.sort]!,
      'isFilterSystemApp': instance.isFilterSystemApp,
      'isFilterNonInternetApp': instance.isFilterNonInternetApp,
    };

const _$AccessControlModeEnumMap = {
  AccessControlMode.acceptSelected: 'acceptSelected',
  AccessControlMode.rejectSelected: 'rejectSelected',
};

const _$AccessSortTypeEnumMap = {
  AccessSortType.none: 'none',
  AccessSortType.name: 'name',
  AccessSortType.time: 'time',
};

_WindowProps _$WindowPropsFromJson(Map<String, dynamic> json) => _WindowProps(
  width: (json['width'] as num?)?.toDouble() ?? 0,
  height: (json['height'] as num?)?.toDouble() ?? 0,
  top: (json['top'] as num?)?.toDouble(),
  left: (json['left'] as num?)?.toDouble(),
  scale: (json['scale'] as num?)?.toDouble(),
);

Map<String, dynamic> _$WindowPropsToJson(_WindowProps instance) =>
    <String, dynamic>{
      'width': instance.width,
      'height': instance.height,
      'top': instance.top,
      'left': instance.left,
      'scale': instance.scale,
    };

_VpnProps _$VpnPropsFromJson(Map<String, dynamic> json) => _VpnProps(
  enable: json['enable'] as bool? ?? true,
  systemProxy: json['systemProxy'] as bool? ?? false,
  ipv6: json['ipv6'] as bool? ?? true,
  allowBypass: json['allowBypass'] as bool? ?? false,
  dnsHijacking: json['dnsHijacking'] as bool? ?? false,
  accessControlProps: json['accessControlProps'] == null
      ? defaultAccessControlProps
      : AccessControlProps.fromJson(
          json['accessControlProps'] as Map<String, dynamic>,
        ),
);

Map<String, dynamic> _$VpnPropsToJson(_VpnProps instance) => <String, dynamic>{
  'enable': instance.enable,
  'systemProxy': instance.systemProxy,
  'ipv6': instance.ipv6,
  'allowBypass': instance.allowBypass,
  'dnsHijacking': instance.dnsHijacking,
  'accessControlProps': instance.accessControlProps,
};

_AuthenticationProps _$AuthenticationPropsFromJson(Map<String, dynamic> json) =>
    _AuthenticationProps(
      enable: json['enable'] as bool? ?? false,
      username: json['username'] as String? ?? '',
      password: json['password'] as String? ?? '',
    );

Map<String, dynamic> _$AuthenticationPropsToJson(
  _AuthenticationProps instance,
) => <String, dynamic>{
  'enable': instance.enable,
  'username': instance.username,
  'password': instance.password,
};

_NetworkProps _$NetworkPropsFromJson(Map<String, dynamic> json) =>
    _NetworkProps(
      systemProxy: json['systemProxy'] as bool? ?? false,
      bypassDomain:
          (json['bypassDomain'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          defaultBypassDomain,
      bypassPrivateRoute: json['bypassPrivateRoute'] as bool? ?? true,
      autoSetSystemDns: json['autoSetSystemDns'] as bool? ?? true,
      appendSystemDns: json['appendSystemDns'] as bool? ?? false,
      authentication: json['authentication'] == null
          ? defaultAuthenticationProps
          : AuthenticationProps.fromJson(
              json['authentication'] as Map<String, dynamic>?,
            ),
    );

Map<String, dynamic> _$NetworkPropsToJson(_NetworkProps instance) =>
    <String, dynamic>{
      'systemProxy': instance.systemProxy,
      'bypassDomain': instance.bypassDomain,
      'bypassPrivateRoute': instance.bypassPrivateRoute,
      'autoSetSystemDns': instance.autoSetSystemDns,
      'appendSystemDns': instance.appendSystemDns,
      'authentication': instance.authentication,
    };

_ProxiesStyleProps _$ProxiesStylePropsFromJson(Map<String, dynamic> json) =>
    _ProxiesStyleProps(
      type:
          $enumDecodeNullable(_$ProxiesTypeEnumMap, json['type']) ??
          ProxiesType.list,
      sortType:
          $enumDecodeNullable(_$ProxiesSortTypeEnumMap, json['sortType']) ??
          ProxiesSortType.none,
      layout:
          $enumDecodeNullable(_$ProxiesLayoutEnumMap, json['layout']) ??
          ProxiesLayout.standard,
      iconStyle: json['iconStyle'] == null
          ? ProxiesIconStyle.filled
          : proxiesIconStyleSafeFromJson(json['iconStyle']),
      cardType: json['cardType'] == null
          ? ProxyCardType.standard
          : proxyCardTypeSafeFromJson(json['cardType']),
      hideTimeoutProxies: json['hideTimeoutProxies'] as bool? ?? false,
    );

Map<String, dynamic> _$ProxiesStylePropsToJson(_ProxiesStyleProps instance) =>
    <String, dynamic>{
      'type': _$ProxiesTypeEnumMap[instance.type]!,
      'sortType': _$ProxiesSortTypeEnumMap[instance.sortType]!,
      'layout': _$ProxiesLayoutEnumMap[instance.layout]!,
      'iconStyle': _$ProxiesIconStyleEnumMap[instance.iconStyle]!,
      'cardType': _$ProxyCardTypeEnumMap[instance.cardType]!,
      'hideTimeoutProxies': instance.hideTimeoutProxies,
    };

const _$ProxiesTypeEnumMap = {ProxiesType.tab: 'tab', ProxiesType.list: 'list'};

const _$ProxiesSortTypeEnumMap = {
  ProxiesSortType.none: 'none',
  ProxiesSortType.delay: 'delay',
  ProxiesSortType.name: 'name',
};

const _$ProxiesLayoutEnumMap = {
  ProxiesLayout.loose: 'loose',
  ProxiesLayout.standard: 'standard',
  ProxiesLayout.tight: 'tight',
};

const _$ProxiesIconStyleEnumMap = {
  ProxiesIconStyle.filled: 'filled',
  ProxiesIconStyle.plain: 'plain',
  ProxiesIconStyle.hidden: 'hidden',
};

const _$ProxyCardTypeEnumMap = {
  ProxyCardType.loose: 'loose',
  ProxyCardType.standard: 'standard',
  ProxyCardType.compact: 'compact',
  ProxyCardType.oneline: 'oneline',
};

_TextScale _$TextScaleFromJson(Map<String, dynamic> json) => _TextScale(
  enable: json['enable'] as bool? ?? false,
  scale: (json['scale'] as num?)?.toDouble() ?? 1.0,
);

Map<String, dynamic> _$TextScaleToJson(_TextScale instance) =>
    <String, dynamic>{'enable': instance.enable, 'scale': instance.scale};

_ThemeProps _$ThemePropsFromJson(Map<String, dynamic> json) => _ThemeProps(
  primaryColor: (json['primaryColor'] as num?)?.toInt(),
  primaryColors:
      (json['primaryColors'] as List<dynamic>?)
          ?.map((e) => (e as num).toInt())
          .toList() ??
      defaultPrimaryColors,
  themeMode:
      $enumDecodeNullable(_$ThemeModeEnumMap, json['themeMode']) ??
      ThemeMode.system,
  style:
      $enumDecodeNullable(_$ThemeStyleEnumMap, json['style']) ??
      ThemeStyle.space,
  colorStyle:
      $enumDecodeNullable(
        _$ColorStyleEnumMap,
        _readColorStyle(json, 'colorStyle'),
      ) ??
      ColorStyle.vivid,
  pureBlack: json['pureBlack'] as bool? ?? false,
  sidebarBlur: json['sidebarBlur'] as bool? ?? false,
  liquidGlass:
      $enumDecodeNullable(
        _$LiquidGlassModeEnumMap,
        _readLiquidGlass(json, 'liquidGlass'),
      ) ??
      LiquidGlassMode.none,
  textScale: json['textScale'] == null
      ? const TextScale()
      : TextScale.fromJson(json['textScale'] as Map<String, dynamic>),
  fontFamily: json['systemFontFamily'] as String?,
);

Map<String, dynamic> _$ThemePropsToJson(_ThemeProps instance) =>
    <String, dynamic>{
      'primaryColor': instance.primaryColor,
      'primaryColors': instance.primaryColors,
      'themeMode': _$ThemeModeEnumMap[instance.themeMode]!,
      'style': _$ThemeStyleEnumMap[instance.style]!,
      'colorStyle': _$ColorStyleEnumMap[instance.colorStyle]!,
      'pureBlack': instance.pureBlack,
      'sidebarBlur': instance.sidebarBlur,
      'liquidGlass': _$LiquidGlassModeEnumMap[instance.liquidGlass]!,
      'textScale': instance.textScale,
      'systemFontFamily': instance.fontFamily,
    };

const _$ThemeModeEnumMap = {
  ThemeMode.system: 'system',
  ThemeMode.light: 'light',
  ThemeMode.dark: 'dark',
};

const _$ThemeStyleEnumMap = {
  ThemeStyle.original: 'original',
  ThemeStyle.enhanced: 'enhanced',
  ThemeStyle.space: 'space',
};

const _$ColorStyleEnumMap = {
  ColorStyle.vivid: 'vivid',
  ColorStyle.tinted: 'tinted',
  ColorStyle.soft: 'soft',
  ColorStyle.monochrome: 'monochrome',
};

const _$LiquidGlassModeEnumMap = {
  LiquidGlassMode.none: 'none',
  LiquidGlassMode.standard: 'standard',
  LiquidGlassMode.ultra: 'ultra',
};

_Config _$ConfigFromJson(Map<String, dynamic> json) => _Config(
  currentProfileId: (json['currentProfileId'] as num?)?.toInt(),
  networkProfileId: (json['networkProfileId'] as num?)?.toInt(),
  simpleProfileId: (json['simpleProfileId'] as num?)?.toInt(),
  simpleProfileFormat: $enumDecodeNullable(
    _$SimplePortalFormatEnumMap,
    json['simpleProfileFormat'],
  ),
  simpleProfileVariantId: json['simpleProfileVariantId'] as String?,
  hotKeyActions:
      (json['hotKeyActions'] as List<dynamic>?)
          ?.map((e) => HotKeyAction.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const [],
  appSettingProps: _readAppSettingProps(json, 'appSettingProps') == null
      ? defaultAppSettingProps
      : AppSettingProps.safeFromJson(
          _readAppSettingProps(json, 'appSettingProps')
              as Map<String, Object?>?,
        ),
  davProps: json['davProps'] == null
      ? null
      : DAVProps.fromJson(json['davProps'] as Map<String, dynamic>),
  networkProps: json['networkProps'] == null
      ? defaultNetworkProps
      : NetworkProps.fromJson(json['networkProps'] as Map<String, dynamic>?),
  vpnProps: json['vpnProps'] == null
      ? defaultVpnProps
      : VpnProps.fromJson(json['vpnProps'] as Map<String, dynamic>?),
  themeProps: ThemeProps.safeFromJson(
    json['themeProps'] as Map<String, Object?>?,
  ),
  proxiesStyleProps: json['proxiesStyleProps'] == null
      ? defaultProxiesStyleProps
      : ProxiesStyleProps.fromJson(
          json['proxiesStyleProps'] as Map<String, dynamic>?,
        ),
  windowProps: json['windowGeometry'] == null
      ? defaultWindowProps
      : WindowProps.fromJson(json['windowGeometry'] as Map<String, dynamic>?),
  patchClashConfig: json['patchClashConfig'] == null
      ? defaultClashConfig
      : PatchClashConfig.fromJson(
          json['patchClashConfig'] as Map<String, dynamic>,
        ),
  excludeSSIDs:
      (json['excludeSSIDs'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      const [],
);

Map<String, dynamic> _$ConfigToJson(_Config instance) => <String, dynamic>{
  'currentProfileId': instance.currentProfileId,
  'networkProfileId': instance.networkProfileId,
  'simpleProfileId': instance.simpleProfileId,
  'simpleProfileFormat':
      _$SimplePortalFormatEnumMap[instance.simpleProfileFormat],
  'simpleProfileVariantId': instance.simpleProfileVariantId,
  'hotKeyActions': instance.hotKeyActions,
  'appSettingProps': instance.appSettingProps,
  'davProps': instance.davProps,
  'networkProps': instance.networkProps,
  'vpnProps': instance.vpnProps,
  'themeProps': instance.themeProps,
  'proxiesStyleProps': instance.proxiesStyleProps,
  'windowGeometry': instance.windowProps,
  'patchClashConfig': instance.patchClashConfig,
  'excludeSSIDs': instance.excludeSSIDs,
};

const _$SimplePortalFormatEnumMap = {
  SimplePortalFormat.xray: 'xray',
  SimplePortalFormat.wireguard: 'wireguard',
  SimplePortalFormat.amneziawg: 'amneziawg',
};
