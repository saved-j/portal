import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';

import 'russian_packages.dart';

/// The platform an access-control name belongs to, so one table serves every
/// target: Android package names, Windows executable names (`.exe`), macOS
/// process (executable) names, and process names for Linux.
enum AccessPlatform { android, windows, macOS, linux }

/// Who a preset entry exists for: Chinese services are applied silently by
/// default, while the Russian services are offered to the user first.
enum AccessPresetRegion { china, russia, eu, us }

AccessPlatform accessPlatformFromFlags({
  required bool isAndroid,
  required bool isWindows,
  required bool isMacOS,
}) {
  if (isAndroid) return AccessPlatform.android;
  if (isWindows) return AccessPlatform.windows;
  if (isMacOS) return AccessPlatform.macOS;
  return AccessPlatform.linux;
}

/// The default exception lists per platform: services that break or refuse to
/// work through a VPN (banks, government, marketplaces), so they bypass it.
///
/// Values are exactly what the engine matches — PROCESS-NAME on desktops,
/// package names on Android — and what the picker stores. Names are
/// case-insensitive on desktop (the engine folds case) and sensitive on
/// Android.
///
/// macOS entries are process names (`filepath.Base` of the executable), so a
/// single app may need more than one candidate when the executable differs
/// from the app name (e.g. Yandex Browser runs as `Yandex`).
const accessPresetTable = <AccessPlatform, Map<AccessPresetRegion, Set<String>>>{
  AccessPlatform.android: {
    // China: the big messengers, pay, travel and media apps.
    AccessPresetRegion.china: {
      'com.alibaba.android.rimet',
      'com.autonavi.minimap',
      'com.baidu.BaiduMap',
      'com.baidu.netdisk',
      'com.baidu.searchbox',
      'com.eg.android.AlipayGphone',
      'com.netease.cloudmusic',
      'com.qiyi.video',
      'com.smile.gifmaker',
      'com.ss.android.ugc.aweme',
      'com.taobao.taobao',
      'com.tencent.mm',
      'com.tencent.mobileqq',
      'com.tencent.mtt',
      'com.tencent.qqlive',
      'com.tencent.qqmusic',
      'com.tencent.wework',
      'com.tmall.wireless',
      'com.xunlei.downloadprovider',
      'com.youku.phone',
    },
    // Russia: the curated package-name table already in the repo.
    AccessPresetRegion.russia: russianPackageNames,
    // EU: banks, brokers and the eID app that refuse a VPN exit.
    AccessPresetRegion.eu: {
      'com.revolut.revolut',
      'de.number26.android',
      'com.transferwise.android',
      'de.traderepublic.app',
      'com.governikus.ausweisapp2',
    },
    // US: banks, payment apps and brokerages.
    AccessPresetRegion.us: {
      'com.chase.sig.android',
      'com.infonow.bofa',
      'com.wf.wellsfargomobile',
      'com.squareup.cash',
      'com.venmo',
      'com.paypal.android.p2pmobile',
      'com.robinhood.android',
    },
  },
  AccessPlatform.windows: {
    // China, by executable name.
    AccessPresetRegion.china: {
      '360se.exe',
      'alipay.exe',
      'BaiduNetdisk.exe',
      'cloudmusic.exe',
      'DingtalkLauncher.exe',
      'douyin.exe',
      'kwai.exe',
      'QQ.exe',
      'QQMusic.exe',
      'QyClient.exe',
      'SogouExplorer.exe',
      'taobao.exe',
      'Thunder.exe',
      'TIM.exe',
      'WeChat.exe',
      'wegame.exe',
      'Weixin.exe',
      'wemeetapp.exe',
      'YoukuClient.exe',
    },
    // Russia: messengers, banks and marketplaces with desktop clients.
    // Yandex Browser's real executable is the generic browser.exe.
    AccessPresetRegion.russia: {
      '2gis.exe',
      'Avito.exe',
      'browser.exe',
      'Kinopoisk.exe',
      'ok.exe',
      'Ozon.exe',
      'Sberbank.exe',
      'SberBank.exe',
      'T-Bank.exe',
      'TBank.exe',
      'VK.exe',
      'Wildberries.exe',
      'YandexMusic.exe',
    },
    AccessPresetRegion.eu: {'Revolut.exe', 'N26.exe', 'Wise.exe', 'TradeRepublic.exe', 'AusweisApp2.exe'},
    AccessPresetRegion.us: {'Chase.exe', 'PayPal.exe', 'Venmo.exe', 'CashApp.exe', 'Robinhood.exe'},
  },
  AccessPlatform.macOS: {
    // China, by process name.
    AccessPresetRegion.china: {
      'Alipay',
      'BaiduNetdisk',
      'Bilibili',
      'DingTalk',
      'douyin',
      'iQIYI',
      'Kuaishou',
      'NeteaseMusic',
      'QQ',
      'QQMusic',
      'Taobao',
      'Thunder',
      'WeChat',
      'WeCom',
      'Weibo',
      'wemeet',
      'Ximalaya',
      'Youku',
    },
    // Russia: banks, government-adjacent and marketplace apps. Yandex
    // Browser's process is plain `Yandex`, and the Music app ships as both
    // `Yandex Music` and `YandexMusic` depending on the release.
    AccessPresetRegion.russia: {
      '2GIS',
      'Avito',
      'Kinopoisk',
      'Ok',
      'Ozon',
      'Samokat',
      'Sber',
      'SberBank',
      'SberMarket',
      'TBank',
      'VK',
      'Wildberries',
      'Yandex',
      'Yandex Music',
      'YandexMusic',
    },
    AccessPresetRegion.eu: {'Revolut', 'N26', 'Wise', 'TradeRepublic', 'AusweisApp2'},
    AccessPresetRegion.us: {'Chase', 'PayPal', 'Venmo', 'Cash App', 'Robinhood'},
  },
  AccessPlatform.linux: {
    // China, by process name (same client binaries as the desktop builds).
    AccessPresetRegion.china: {
      'com.tencent.mm',
      'alipay',
      'baidunetdisk',
      'cloudmusic',
      'dingtalk',
      'douyin',
      'QQ',
      'QQMusic',
      'sogouexplorer',
      'Thunder',
      'tim',
      'wechat',
      'weixin',
      'wemeet',
      'youku',
    },
    // Russia, by process name.
    AccessPresetRegion.russia: {
      '2gis',
      'avito',
      'kinopoisk',
      'ok',
      'ozon',
      'Sber',
      'tbank',
      'vk',
      'wildberries',
      'yandex',
      'yandexmusic',
    },
    AccessPresetRegion.eu: {'revolut', 'n26', 'wise', 'traderepublic', 'ausweisapp2'},
    AccessPresetRegion.us: {'chase', 'paypal', 'venmo', 'cashapp', 'robinhood'},
  },
};

/// One region's preset of a platform, sorted.
List<String> presetNamesFor(
  AccessPlatform platform,
  AccessPresetRegion region,
) {
  final names = accessPresetTable[platform]?[region] ?? const <String>{};
  return names.toList()..sort();
}

/// The Chinese-services preset: applied silently by default so those apps
/// bypass the tunnel for everyone, in and out of China alike.
List<String> chinaPresetNames(AccessPlatform platform) =>
    presetNamesFor(platform, AccessPresetRegion.china);

/// The Russian-services preset: offered once in the tutorial and merged
/// into the exclusion list only when the user accepts.
List<String> russiaPresetNames(AccessPlatform platform) =>
    presetNamesFor(platform, AccessPresetRegion.russia);

/// The whole default exception list of a platform, sorted.
List<String> presetExcludedNames(AccessPlatform platform) {
  final sorted = [
    ...chinaPresetNames(platform),
    ...russiaPresetNames(platform),
  ]..sort();
  return sorted;
}

/// Whether [name] is in the platform's default bypass list. Desktop matching
/// folds case like the engine's PROCESS-NAME rules do.
bool isPresetBypass(AccessPlatform platform, String name) {
  final names = accessPresetTable[platform];
  if (names == null || names.isEmpty) return false;
  final flat = {
    for (final set in names.values) ...set,
  };
  if (flat.contains(name)) return true;
  if (platform == AccessPlatform.android) return false;
  return flat.any((item) => item.toLowerCase() == name.toLowerCase());
}

/// True when nothing of the access control was ever touched: it is exactly
/// what a fresh install stores, so a preset may still be seeded.
bool accessControlUntouched(AccessControlProps props) =>
    !props.enable && props.acceptList.isEmpty && props.rejectList.isEmpty;

/// Every preset name of the given regions on a platform.
Set<String> presetNamesForRegions(
  AccessPlatform platform,
  Iterable<AccessPresetRegion> regions,
) => {
  for (final region in regions) ...presetNamesFor(platform, region),
};

/// Whether every service of [region] is already in the exclusion list.
bool regionPresetSelected(
  AccessControlProps props,
  AccessPlatform platform,
  AccessPresetRegion region,
) {
  final names = presetNamesFor(platform, region);
  return names.isNotEmpty && names.every(props.rejectList.contains);
}

/// Toggles one region in a preset-based list: adds its services when absent,
/// removes them when all of them are already excluded.
AccessControlProps togglePresetRegion(
  AccessControlProps current,
  AccessPlatform platform,
  AccessPresetRegion region,
) {
  final names = presetNamesFor(platform, region).toSet();
  final selected = names.isNotEmpty && names.every(current.rejectList.contains);
  final reject = {...current.rejectList};
  final accept = {...current.acceptList};
  if (selected) {
    reject.removeAll(names);
  } else {
    reject.addAll(names);
    accept.removeAll(names);
  }
  return current.copyWith(
    acceptList: accept.toList()..sort(),
    rejectList: reject.toList()..sort(),
  );
}

/// Accepts the chosen preset regions: access control on, deny mode, the region
/// services in the exclusion list and out of the allow list.
AccessControlProps withPresetRegionsAccepted(
  AccessControlProps current,
  AccessPlatform platform,
  Iterable<AccessPresetRegion> regions,
) {
  final names = presetNamesForRegions(platform, regions);
  final reject = {...current.rejectList, ...names}.toList()..sort();
  final accept = current.acceptList
      .where((name) => !names.contains(name))
      .toList()..sort();
  return AccessControlProps(
    enable: true,
    mode: AccessControlMode.rejectSelected,
    acceptList: accept,
    rejectList: reject,
  );
}

/// The out-of-the-box access control: enabled with the Chinese-services
/// preset, so those apps bypass the tunnel by default. The Russian preset is
/// not seeded — it is offered to the user instead.
AccessControlProps seededAccessControlProps(AccessPlatform platform) {
  final china = chinaPresetNames(platform);
  if (china.isEmpty) return const AccessControlProps();
  return AccessControlProps(
    enable: true,
    mode: AccessControlMode.rejectSelected,
    rejectList: china,
  );
}

/// The Russian-preset offer accepted: access control on, blacklist mode, the
/// preset merged into the current exclusion list.
AccessControlProps withRussiaPresetAccepted(
  AccessControlProps current,
  AccessPlatform platform,
) {
  final rejectList = {
    ...current.rejectList,
    ...russiaPresetNames(platform),
  }.toList()..sort();
  return AccessControlProps(
    enable: true,
    mode: AccessControlMode.rejectSelected,
    acceptList: current.acceptList,
    rejectList: rejectList,
  );
}
