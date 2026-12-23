import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'generated/config.g.dart';

@riverpod
class AppSetting extends _$AppSetting with AutoDisposeNotifierMixin {
  @override
  AppSettingProps build() {
    return defaultPlatformAppSettingProps();
  }
}

@Riverpod(keepAlive: true)
class WindowSetting extends _$WindowSetting with AutoDisposeNotifierMixin {
  @override
  WindowProps build() {
    return const WindowProps();
  }
}

@riverpod
class VpnSetting extends _$VpnSetting with AutoDisposeNotifierMixin {
  @override
  VpnProps build() {
    return const VpnProps();
  }
}

@riverpod
class NetworkSetting extends _$NetworkSetting with AutoDisposeNotifierMixin {
  @override
  NetworkProps build() {
    return const NetworkProps();
  }
}

@riverpod
class ThemeSetting extends _$ThemeSetting with AutoDisposeNotifierMixin {
  @override
  ThemeProps build() {
    return const ThemeProps();
  }
}

@riverpod
class CurrentProfileId extends _$CurrentProfileId
    with AutoDisposeNotifierMixin {
  @override
  int? build() {
    return null;
  }
}

typedef PortalProfileSlots = ({
  int? networkProfileId,
  int? simpleProfileId,
  SimplePortalFormat? simpleProfileFormat,
  String? simpleProfileVariantId,
});

class PortalProfileSlotsNotifier extends Notifier<PortalProfileSlots> {
  PortalProfileSlotsNotifier([this._initial]);

  final PortalProfileSlots? _initial;

  @override
  PortalProfileSlots build() =>
      _initial ??
      (networkProfileId: null, simpleProfileId: null, simpleProfileFormat: null, simpleProfileVariantId: null);

  void restore(PortalProfileSlots slots) => state = slots;

  void selectSimple(
    int profileId,
    SimplePortalFormat format, {
    String? variantId,
  }) {
    state = (
      networkProfileId: state.networkProfileId,
      simpleProfileId: profileId,
      simpleProfileFormat: format,
      simpleProfileVariantId: variantId,
    );
  }

  void selectNetwork(int profileId) {
    state = (
      networkProfileId: profileId,
      simpleProfileId: state.simpleProfileId,
      simpleProfileFormat: state.simpleProfileFormat,
      simpleProfileVariantId: state.simpleProfileVariantId,
    );
  }

  /// Clearing one mode must not change the other mode's assignment.
  void clearNetwork(int profileId) {
    if (state.networkProfileId != profileId) return;
    state = (
      networkProfileId: null,
      simpleProfileId: state.simpleProfileId,
      simpleProfileFormat: state.simpleProfileFormat,
      simpleProfileVariantId: state.simpleProfileVariantId,
    );
  }

  void clearSimple(int profileId, SimplePortalFormat format) {
    if (state.simpleProfileId != profileId ||
        state.simpleProfileFormat != format) {
      return;
    }
    state = (
      networkProfileId: state.networkProfileId,
      simpleProfileId: null,
      simpleProfileFormat: null,
      simpleProfileVariantId: null,
    );
  }

  void forgetProfile(int profileId) {
    if (state.networkProfileId != profileId &&
        state.simpleProfileId != profileId) {
      return;
    }
    state = (
      networkProfileId: state.networkProfileId == profileId
          ? null
          : state.networkProfileId,
      simpleProfileId: state.simpleProfileId == profileId
          ? null
          : state.simpleProfileId,
      simpleProfileFormat: state.simpleProfileId == profileId
          ? null
          : state.simpleProfileFormat,
      simpleProfileVariantId: state.simpleProfileId == profileId
          ? null
          : state.simpleProfileVariantId,
    );
  }
}

final portalProfileSlotsProvider =
    NotifierProvider<PortalProfileSlotsNotifier, PortalProfileSlots>(
      PortalProfileSlotsNotifier.new,
    );

@riverpod
class DavSetting extends _$DavSetting with AutoDisposeNotifierMixin {
  @override
  DAVProps? build() {
    return null;
  }
}

@riverpod
class HotKeyActions extends _$HotKeyActions with AutoDisposeNotifierMixin {
  @override
  List<HotKeyAction> build() {
    return [];
  }
}

@riverpod
class ProxiesStyleSetting extends _$ProxiesStyleSetting
    with AutoDisposeNotifierMixin {
  @override
  ProxiesStyleProps build() {
    return const ProxiesStyleProps();
  }
}

@Riverpod(name: 'patchClashConfigProvider')
class _PatchClashConfig extends _$PatchClashConfig
    with AutoDisposeNotifierMixin {
  @override
  PatchClashConfig build() {
    return const PatchClashConfig();
  }
}

@riverpod
class ExcludeSSIDs extends _$ExcludeSSIDs with AutoDisposeNotifierMixin {
  @override
  List<String> build() {
    return [];
  }
}

@Riverpod(name: 'configProvider')
Config _config(Ref ref) {
  final appSettingProps = ref.watch(appSettingProvider);
  final windowProps = ref.watch(windowSettingProvider);
  final vpnProps = ref.watch(vpnSettingProvider);
  final networkProps = ref.watch(networkSettingProvider);
  final themeProps = ref.watch(themeSettingProvider);
  final currentProfileId = ref.watch(currentProfileIdProvider);
  final portalSlots = ref.watch(portalProfileSlotsProvider);
  final davProps = ref.watch(davSettingProvider);
  final hotKeyActions = ref.watch(hotKeyActionsProvider);
  final proxiesStyleProps = ref.watch(proxiesStyleSettingProvider);
  final patchClashConfig = ref.watch(patchClashConfigProvider);
  final excludeSSIDs = ref.watch(excludeSSIDsProvider);
  return Config(
    appSettingProps: appSettingProps,
    windowProps: windowProps,
    vpnProps: vpnProps,
    networkProps: networkProps,
    themeProps: themeProps,
    currentProfileId: currentProfileId,
    networkProfileId: portalSlots.networkProfileId,
    simpleProfileId: portalSlots.simpleProfileId,
    simpleProfileFormat: portalSlots.simpleProfileFormat,
    simpleProfileVariantId: portalSlots.simpleProfileVariantId,
    davProps: davProps,
    hotKeyActions: hotKeyActions,
    proxiesStyleProps: proxiesStyleProps,
    patchClashConfig: patchClashConfig,
    excludeSSIDs: excludeSSIDs,
  );
}

void writeConfig(Ref ref, Config config) {
  ref.read(appSettingProvider.notifier).value = config.appSettingProps;
  ref.read(windowSettingProvider.notifier).value = config.windowProps;
  ref.read(vpnSettingProvider.notifier).value = config.vpnProps;
  ref.read(networkSettingProvider.notifier).value = config.networkProps;
  ref.read(themeSettingProvider.notifier).value = config.themeProps;
  ref.read(currentProfileIdProvider.notifier).value = config.currentProfileId;
  ref.read(portalProfileSlotsProvider.notifier).restore((
    networkProfileId: config.networkProfileId,
    simpleProfileId: config.simpleProfileId,
    simpleProfileFormat: config.simpleProfileFormat,
    simpleProfileVariantId: config.simpleProfileVariantId,
  ));
  ref.read(davSettingProvider.notifier).value = config.davProps;
  ref.read(hotKeyActionsProvider.notifier).value = config.hotKeyActions;
  ref.read(proxiesStyleSettingProvider.notifier).value =
      config.proxiesStyleProps;
  ref.read(patchClashConfigProvider.notifier).value = config.patchClashConfig;
  ref.read(excludeSSIDsProvider.notifier).value = config.excludeSSIDs;
}

typedef PortalLegacyFormats = ({
  bool network,
  SimplePortalFormat? simple,
});

/// One-time migration for installations that predate independent mode slots.
/// A saved document must prove its format before it is chosen; the old checkmark
/// only determines which subscription is inspected first, not which core to use.
Future<bool> migrateLegacyPortalSlots(
  ProviderContainer container,
  List<Profile> profiles,
  Future<PortalLegacyFormats> Function(Profile) inspect,
) async {
  final slots = container.read(portalProfileSlotsProvider);
  if (slots.networkProfileId != null || slots.simpleProfileId != null) {
    return false;
  }
  final legacyId = container.read(currentProfileIdProvider);
  final ordered = <Profile>[
    ?profiles.where((p) => p.id == legacyId).firstOrNull,
    ...profiles.where((p) => p.id != legacyId),
  ];
  var changed = false;
  for (final profile in ordered) {
    PortalLegacyFormats formats;
    try {
      formats = await inspect(profile);
    } catch (_) {
      continue;
    }
    final current = container.read(portalProfileSlotsProvider);
    if (current.networkProfileId == null && formats.network) {
      container.read(portalProfileSlotsProvider.notifier).selectNetwork(profile.id);
      changed = true;
    }
    if (current.simpleProfileId == null && formats.simple != null) {
      container.read(portalProfileSlotsProvider.notifier).selectSimple(
        profile.id,
        formats.simple!,
      );
      changed = true;
    }
    final next = container.read(portalProfileSlotsProvider);
    if (next.networkProfileId != null && next.simpleProfileId != null) break;
  }
  return changed;
}

/// Reconcile the saved mode only after profile rows have loaded from the database.
/// Never replace a missing slot with the first unrelated subscription.
void reconcilePortalMode(ProviderContainer container, Iterable<int> profileIds) {
  final ids = profileIds.toSet();
  final slots = container.read(portalProfileSlotsProvider);
  final network = slots.networkProfileId;
  final simple = slots.simpleProfileId;
  final networkReady = network != null && ids.contains(network);
  final simpleReady = simple != null &&
      slots.simpleProfileFormat != null &&
      ids.contains(simple);
  final configured = container.read(patchClashConfigProvider).mode;
  final mode = switch (configured) {
    Mode.rule when !networkReady && simpleReady => Mode.global,
    Mode.global when !simpleReady && networkReady => Mode.rule,
    _ => configured,
  };
  final selected = mode == Mode.global
      ? (simpleReady ? simple : null)
      : (networkReady ? network : null);
  if (mode != configured) {
    container.read(patchClashConfigProvider.notifier).update(
      (config) => config.copyWith(mode: mode),
    );
  }
  if (selected != null && container.read(currentProfileIdProvider) != selected) {
    container.read(currentProfileIdProvider.notifier).value = selected;
  }
}

List<Override> buildConfigOverrides(Config config) {
  return [
    appSettingProvider.overrideWithBuild((_, _) => config.appSettingProps),
    windowSettingProvider.overrideWithBuild((_, _) => config.windowProps),
    vpnSettingProvider.overrideWithBuild((_, _) => config.vpnProps),
    networkSettingProvider.overrideWithBuild((_, _) => config.networkProps),
    themeSettingProvider.overrideWithBuild((_, _) => config.themeProps),
    currentProfileIdProvider.overrideWithBuild(
      (_, _) => config.currentProfileId,
    ),
    portalProfileSlotsProvider.overrideWith(
      () => PortalProfileSlotsNotifier((
        networkProfileId: config.networkProfileId,
        simpleProfileId: config.simpleProfileId,
        simpleProfileFormat: config.simpleProfileFormat,
        simpleProfileVariantId: config.simpleProfileVariantId,
      )),
    ),
    davSettingProvider.overrideWithBuild((_, _) => config.davProps),
    hotKeyActionsProvider.overrideWithBuild((_, _) => config.hotKeyActions),
    proxiesStyleSettingProvider.overrideWithBuild(
      (_, _) => config.proxiesStyleProps,
    ),
    patchClashConfigProvider.overrideWithBuild(
      (_, _) => config.patchClashConfig,
    ),
    excludeSSIDsProvider.overrideWithBuild((_, _) => config.excludeSSIDs),
  ];
}
