import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/core.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/plugins/app.dart';
import 'package:fl_clash/plugins/portal_runtime.dart';
import 'package:fl_clash/plugins/service.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/views/dashboard/portal_controls.dart'
    show
        xrayBestAfterPingProvider,
        testDelayWithEngine,
        delayRunMessageProvider;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A consent refused without asking is undone only in the system VPN settings,
/// where another app's always-on VPN is turned off.
Future<void> explainVpnRefusal(
  VpnRefusal refusal, {
  Future<void> Function()? openVpnSettings,
}) async {
  final appLocalizations = currentAppLocalizations;
  switch (refusal) {
    case VpnRefusal.cancelled:
      dialogs.showNotifier(
        appLocalizations.vpnPermissionNotGranted(appName),
        level: MessageLevel.warning,
      );
    case VpnRefusal.restricted:
      dialogs.showNotifier(
        appLocalizations.vpnRestrictedByAdministrator,
        level: MessageLevel.warning,
      );
    case VpnRefusal.otherAlwaysOn:
      final open = await dialogs.showMessage(
        title: appLocalizations.vpnBlockedByAnotherApp,
        message: TextSpan(text: appLocalizations.vpnBlockedByAnotherAppTip),
        confirmText: appLocalizations.openVpnSettings,
      );
      if (open == true) {
        await (openVpnSettings ?? () async => app?.openVpnSettings())();
      }
  }
}

class AndroidManager extends ConsumerStatefulWidget {
  final Widget child;

  const AndroidManager({super.key, required this.child});

  @override
  ConsumerState<AndroidManager> createState() => _AndroidContainerState();
}

class _AndroidContainerState extends ConsumerState<AndroidManager>
    with ServiceListener {
  @override
  void initState() {
    super.initState();
    ref.listenManual(appSettingProvider.select((state) => state.hidden), (
      prev,
      next,
    ) {
      app?.updateExcludeFromRecents(next);
    }, fireImmediately: true);
    ref.listenManual(
      appSettingProvider.select((state) => state.vibration),
      (_, next) => app?.setVibration(next),
      fireImmediately: true,
    );
    ref.listenManual(loadedLocaleProvider, (prev, next) {
      if (prev != null && prev != next && !safeModeBuild) {
        app?.initShortcuts();
      }
    });
    ref.listenManual(sharedStateProvider, (prev, next) {
      if (prev != next) {
        debouncer.call(FunctionTag.saveSharedFile, () async {
          await preferences.saveShareState(next);
        }, duration: const Duration(seconds: 1));
        if (prev?.needSyncSharedState != next.needSyncSharedState) {
          final synced = next.needSyncSharedState;
          SharedStateSyncTracker.record(
            synced,
            profileId: ref.read(currentProfileIdProvider),
          );
          service?.syncState(synced);
        }
      }
    });
    ref.listenManual(portalStatusProvider, (_, _) => _restoreNativeXrayPick());
    ref.listenManual(
      currentProfileIdProvider,
      (_, _) => _restoreNativeXrayPick(),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _restoreNativeXrayPick();
    });
    service?.addListener(this);
    app?.onPackagesChanged = _reloadPackages;
    app?.onVpnPermissionDenied = explainVpnRefusal;
  }

  /// A reload reads every installed app's label, and a round of store updates
  /// reports each app on its own.
  void _reloadPackages() {
    if (ref.read(packagesProvider).isEmpty) {
      return;
    }
    debouncer.call(FunctionTag.reloadPackages, () async {
      if (mounted) {
        await ref.read(systemActionProvider.notifier).getPackages();
      }
    }, duration: const Duration(seconds: 2));
  }

  @override
  void dispose() {
    debouncer.cancel(FunctionTag.reloadPackages);
    if (app?.onPackagesChanged == _reloadPackages) {
      app?.onPackagesChanged = null;
    }
    if (app?.onVpnPermissionDenied == explainVpnRefusal) {
      app?.onVpnPermissionDenied = null;
    }
    service?.removeListener(this);
    super.dispose();
  }

  @override
  void onServiceEvent(CoreEvent event) {
    coreEventManager.sendEvent(event);
    super.onServiceEvent(event);
  }

  @override
  void onServiceStopped() {
    unawaited(ref.read(setupActionProvider.notifier).setRunning(false));
    super.onServiceStopped();
  }

  /// The shade's bolt selects Xray's best measured node or tests Mihomo's route.
  @override
  void onPingRequested() {
    unawaited(_runShadePing());
  }

  AutoPingCore? _autoPingCoreOf(String owner) => switch (owner) {
    'Xray' => AutoPingCore.xray,
    'Mihomo' => AutoPingCore.mihomo,
    _ => null,
  };

  @override
  void onPingStarted(String owner) {
    final core = _autoPingCoreOf(owner);
    if (core == null) return;
    ref.read(autoPingManualProvider.notifier).started(core);
  }

  @override
  void onPingCompleted(String owner) {
    final core = _autoPingCoreOf(owner);
    if (core == null) return;
    ref.read(autoPingManualProvider.notifier).completed(core);
  }

  void _restoreNativeXrayPick() {
    if (!mounted) return;
    final native = ref.read(portalStatusProvider);
    if (!native.active ||
        native.owner != PortalOwner.xray ||
        native.selectedServer.isEmpty ||
        native.selectedProfileId != ref.read(currentProfileIdProvider)) {
      return;
    }
    final settings = ref.read(appSettingProvider);
    final profileId = native.selectedProfileId;
    if (portalXrayPickFor(settings, profileId) == native.selectedServer) return;
    ref
        .read(appSettingProvider.notifier)
        .update(
          (state) =>
              withPortalXrayPick(state, profileId, native.selectedServer),
        );
  }

  Future<void> _runShadePing() async {
    final simple = ref.read(patchClashConfigProvider).mode == Mode.global;
    if (simple) {
      await ref.read(xrayBestAfterPingProvider)();
      return;
    }
    // The shade's Test re-picks the selected filter's URLTest group, when its
    // route is one; otherwise it measures the resolved leaf. The Flutter-dead
    // path in PortalRuntimeCoordinator.ping() reads the same pingGroup and
    // makes the same call, so the two agree.
    final shared = ref.read(sharedStateProvider);
    final urlTestGroup = shared.pingGroup;
    if (urlTestGroup.isNotEmpty) {
      try {
        final result = await ref
            .read(coreHandlerProvider)
            .forceNativeUrlTestGroup(urlTestGroup);
        if (!result.measured) {
          // A re-pick without a fresh reading is a false success: surface it
          // the same way the dead path does, never as a logged no-op.
          ref
              .read(delayRunMessageProvider.notifier)
              .set(currentAppLocalizations.delayFailed);
          return;
        }
        commonPrint.log(
          'shade URLTest re-pick: $urlTestGroup '
          '${result.from} -> ${result.to} (repicked=${result.repicked})',
        );
      } catch (error) {
        commonPrint.log(
          'shade URLTest re-pick failed: $error',
          logLevel: LogLevel.warning,
        );
        ref
            .read(delayRunMessageProvider.notifier)
            .set(currentAppLocalizations.delayFailed);
      }
      return;
    }
    final target = shared.pingServers.firstOrNull;
    if (target == null) return;
    await testDelayWithEngine(ref.read, [
      Proxy(name: target, type: ''),
    ], force: true);
  }

  /// The legacy callback carries the node committed by the native shade ping.
  @override
  void onNextServerDone(String selectedName) {
    commonPrint.log('portal shade selected: $selectedName');
    if (selectedName.isEmpty) return;
    final profileId = ref.read(currentProfileIdProvider);
    ref
        .read(appSettingProvider.notifier)
        .update((state) => withPortalXrayPick(state, profileId, selectedName));
  }

  /// An excluded SSID keeps the run while the service is down.
  @override
  void onServiceStopRequested() {
    if (ref.read(isStartProvider)) {
      unawaited(ref.read(setupActionProvider.notifier).setRunning(false));
    }
    super.onServiceStopRequested();
  }

  @override
  Widget build(BuildContext context) {
    return widget.child;
  }
}
