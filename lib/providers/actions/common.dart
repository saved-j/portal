part of '../action.dart';

@Riverpod(keepAlive: true)
class CommonAction extends _$CommonAction {
  CoreController get _core => ref.read(coreHandlerProvider);
  bool _isUpdatingTraffic = false;
  XrayTrafficSnapshot? _lastXrayTraffic;
  final Stopwatch _xrayClock = Stopwatch();

  @override
  void build() {}

  void toggleRunning() {
    final running = !ref.read(isStartProvider);
    unawaited(
      globalState.safeRun(
        () => ref
            .read(setupActionProvider.notifier)
            .setRunning(
              running,
              initialize: running && !ref.read(initProvider),
            ),
      ),
    );
  }

  void updateSpeedStatistics() {
    ref
        .read(appSettingProvider.notifier)
        .update((state) => state.copyWith(showTrayTitle: !state.showTrayTitle));
  }

  void updateMonochromeTrayIcon() {
    ref
        .read(appSettingProvider.notifier)
        .update(
          (state) =>
              state.copyWith(monochromeTrayIcon: !state.monochromeTrayIcon),
        );
  }

  /// The cycling hotkey, which has nowhere to ask before taking the mode
  /// over from the subscription.
  void updateMode() {
    ref
        .read(managedSettingsActionProvider.notifier)
        .takeOverIfLocked('clash.mode');
    final modes = ref.read(availableModesProvider);
    ref.read(patchClashConfigProvider.notifier).update((state) {
      final index = modes.indexWhere((item) => item == state.mode);
      final nextIndex = index + 1 > modes.length - 1 ? 0 : index + 1;
      return state.copyWith(mode: modes[nextIndex]);
    });
  }

  final _trafficAge = Stopwatch();

  Future<void> updateTraffic() async {
    if (system.isDesktop && !ref.read(appSettingProvider).showTrayTitle &&
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.hidden &&
        _trafficAge.isRunning && _trafficAge.elapsed < const Duration(seconds: 5)) {
      return;
    }
    if (_isUpdatingTraffic) {
      return;
    }
    _trafficAge
      ..reset()
      ..start();
    _isUpdatingTraffic = true;
    try {
      if (system.isAndroid) {
        final status = ref.read(portalStatusProvider);
        if (status.active && status.owner == PortalOwner.xray) {
          final sample = await portalRuntime.readTraffic();
          final current = ref.read(portalStatusProvider);
          if (sample != null &&
              current.active &&
              current.owner == PortalOwner.xray &&
              sample.generation == status.generation &&
              sample.fdEpoch == status.fdEpoch &&
              current.generation == status.generation &&
              current.fdEpoch == status.fdEpoch) {
            _recordXrayTraffic(sample);
          }
          return;
        }
        // A core switch is not a Mihomo traffic sample. In particular, do not
        // replace the Xray total with the idle engine's counters during start.
        if (!status.active || status.owner != PortalOwner.mihomo) return;
      }
      if (system.isDesktop &&
          !system.isAndroid &&
          ref.read(patchClashConfigProvider).mode == Mode.global) {
        final incarnation = DesktopXrayChild.incarnation;
        final traffic = await DesktopXrayChild.readTraffic();
        if (!ref.mounted ||
            incarnation != DesktopXrayChild.incarnation ||
            !DesktopXrayChild.running ||
            ref.read(patchClashConfigProvider).mode != Mode.global) {
          return;
        }
        if (traffic != null) {
          ref.read(trafficsProvider.notifier).addTraffic(traffic);
        }
        ref.read(totalTrafficProvider.notifier).value =
            DesktopXrayChild.totalTraffic();
        return;
      }
      final onlyStatisticsProxy = ref.read(
        appSettingProvider.select((state) => state.onlyStatisticsProxy),
      );
      final [traffic, totalTraffic] = await Future.wait([
        _readTraffic(() => _core.getTraffic(onlyStatisticsProxy)),
        _readTraffic(() => _core.getTotalTraffic(onlyStatisticsProxy)),
      ]);
      if (traffic != null) {
        ref.read(trafficsProvider.notifier).addTraffic(traffic);
      }
      if (totalTraffic != null) {
        ref.read(totalTrafficProvider.notifier).value = totalTraffic;
      }
    } finally {
      _isUpdatingTraffic = false;
    }
  }

  void _recordXrayTraffic(XrayTrafficSnapshot sample) {
    final previous = _lastXrayTraffic;
    final baseline =
        previous == null ||
        previous.fdEpoch != sample.fdEpoch ||
        previous.generation != sample.generation ||
        sample.up < previous.up ||
        sample.down < previous.down;
    final seconds = _xrayClock.elapsedMicroseconds / 1000000.0;
    _xrayClock
      ..reset()
      ..start();
    final rate = baseline || seconds <= 0
        ? const Traffic()
        : Traffic(
            up: ((sample.up - previous.up) / seconds).round(),
            down: ((sample.down - previous.down) / seconds).round(),
          );
    _lastXrayTraffic = sample;
    ref.read(trafficsProvider.notifier).addTraffic(rate);
    ref.read(totalTrafficProvider.notifier).value = Traffic(
      up: sample.up,
      down: sample.down,
    );
  }

  Future<Traffic?> _readTraffic(Future<Traffic> Function() request) async {
    try {
      return await request();
    } catch (error) {
      commonPrint.log(
        'updateTraffic error: $error',
        logLevel: coreFailureLogLevel(error),
      );
      return null;
    }
  }

  /// The provider's update manifest for this channel, when its header names
  /// one; it then stands in for GitHub as the update source.
  Future<Map<String, dynamic>?> checkForUpdate() async {
    final headers = ref.read(currentProfileProvider)?.headers;
    final manifestUrl = globalState.isPre
        ? headers?.preUpdateManifestUrl
        : headers?.updateManifestUrl;
    if (manifestUrl == null) {
      return request.checkForUpdate();
    }
    try {
      return await fetchManifestUpdate(
        request.dio,
        Uri.parse(manifestUrl),
        currentVersion: globalState.packageInfo.displayVersion,
        pre: globalState.isPre,
      );
    } catch (error) {
      commonPrint.log(
        'update manifest failed: ${compactError(error)}',
        logLevel: LogLevel.warning,
      );
      return null;
    }
  }

  Future<bool> autoCheckUpdate() async {
    if (!ref.read(appSettingProvider).autoCheckUpdate) return false;
    final Map<String, dynamic>? res;
    try {
      res = await checkForUpdate();
    } catch (error) {
      commonPrint.log(
        'checkForUpdate failed: ${compactError(error)}',
        logLevel: LogLevel.warning,
      );
      return false;
    }
    if (res == null ||
        res['tag_name'] == ref.read(appSettingProvider).hiddenUpdate) {
      return false;
    }
    await checkUpdateResultHandle(data: res);
    return true;
  }

  TextSpan _releaseSpan(BuildContext context, String? body) {
    final version = parseReleaseChangelog(body);
    return TextSpan(
      children: version == null
          ? [
              TextSpan(text: '\n', style: AppTextStyle.subheadline.of(context)),
              for (final submit in parseReleaseBody(body))
                TextSpan(
                  text: '- $submit \n',
                  style: AppTextStyle.subheadline.of(context),
                ),
            ]
          : _changelogSpans(context, version),
    );
  }

  List<TextSpan> _changelogSpans(
    BuildContext context,
    ChangelogVersion version,
  ) {
    return [
      for (final group in version.visibleGroups) ...[
        TextSpan(
          text:
              '\n${changelogGroupTitle(currentAppLocalizations, group.type)}\n',
          style: AppTextStyle.subheadline
              .of(context, emphasized: true)
              .copyWith(
                color: group.type == ChangelogType.breaking
                    ? context.colorScheme.error
                    : context.colorScheme.primary,
              ),
        ),
        for (final entry in group.entries)
          TextSpan(
            text: '• ${entry.text}\n',
            style: AppTextStyle.subheadline.of(context),
          ),
      ],
    ];
  }

  Future<UpdatePlatform> _updatePlatform() async {
    try {
      return await resolveUpdatePlatform(
        exitApp: () => ref.read(systemActionProvider.notifier).handleExit(),
      );
    } catch (error) {
      commonPrint.log(
        'Update platform unresolved: ${compactError(error)}',
        logLevel: LogLevel.warning,
      );
      return const ManualUpdatePlatform();
    }
  }

  UpdateErrorKind? _updateInstallBlocker() {
    if (ref.read(safeModeProvider)) {
      return UpdateErrorKind.safeMode;
    }
    if (ref.read(setupActionProvider.notifier).isChangingRun) {
      return UpdateErrorKind.busy;
    }
    return null;
  }

  Future<void> checkUpdateResultHandle({
    Map<String, dynamic>? data,
    bool isUser = false,
  }) async {
    if (data != null) {
      final context = globalState.navigatorKey.currentContext!;
      final notes = _releaseSpan(context, data['body'] as String?);
      final platform = await _updatePlatform();
      final downloader = UpdateDownloader(
        root: () async =>
            Directory(join((await appPath.cacheDir.future).path, 'update')),
      );
      await dialogs.showCommonDialog<void>(
        child: UpdateDialog(
          version: data['tag_name'] as String,
          notes: notes,
          onOpenReleasePage: () =>
              unawaited(launchUrl(releasePageOf(data, repository: repository))),
          onHide: isUser
              ? null
              : () => ref
                    .read(appSettingProvider.notifier)
                    .update(
                      (state) => state.copyWith(
                        hiddenUpdate: data['tag_name'] as String,
                      ),
                    ),
          createController: () {
            final controller = UpdateController(
              release: data,
              platform: platform,
              downloader: downloader,
              repository: repository,
              pre: globalState.isPre,
              manifest: data['_isManifest'] == true,
              installBlocker: _updateInstallBlocker,
            );
            app?.onPackageInstallStatus = controller.onInstallStatus;
            return controller;
          },
        ),
      );
    } else if (isUser) {
      unawaited(
        dialogs.showAlert(
          title: currentAppLocalizations.checkUpdate,
          message: TextSpan(text: currentAppLocalizations.checkUpdateError),
        ),
      );
    }
  }
}
