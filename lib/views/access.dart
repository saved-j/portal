import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/plugins/app.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/navigation.dart';
import 'package:fl_clash/views/tutorial/tutorial_bus.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class AccessView extends ConsumerStatefulWidget {
  const AccessView({super.key});

  @override
  ConsumerState<AccessView> createState() => _AccessViewState();
}

class _AccessViewState extends ConsumerState<AccessView>
    with RouteSettledMixin<AccessView> {
  late ScrollController _controller;
  List<String>? _pinedList;
  bool _isInit = false;
  bool _installedAppsPermissionGranted = true;

  final _completer = Completer();

  @override
  void initState() {
    super.initState();
    _controller = sheetScrollController(context);
    final accessControl = ref
        .read(vpnSettingProvider.select((state) => state.accessControlProps))
        .copyWith();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      ref.read(accessControlStateProvider.notifier).value = accessControl;
      _isInit = true;
      _pinList();
    });
    ref.listenManual(
      accessControlStateProvider.select((state) => state.mode),
      (_, _) => _pinList(),
    );
    _completer.complete(_loadPackages());
  }

  @override
  void didSettleRoute() => setState(() {});

  Future<void> _loadPackages() async {
    final action = ref.read(systemActionProvider.notifier);
    final packages = await action.getPackages();
    final granted =
        packages.isNotEmpty || await action.isInstalledAppsPermissionGranted();
    if (!mounted || granted == _installedAppsPermissionGranted) {
      return;
    }
    setState(() {
      _installedAppsPermissionGranted = granted;
    });
  }

  Future<void> _handleGrantInstalledAppsPermission() async {
    final appLocalizations = context.appLocalizations;
    final granted = await ref
        .read(systemActionProvider.notifier)
        .requestInstalledAppsPermission();
    if (!mounted) {
      return;
    }
    if (!granted) {
      final res = await dialogs.showMessage(
        message: TextSpan(
          text: appLocalizations.installedAppsPermissionDeniedMessage,
        ),
        confirmText: appLocalizations.settings,
      );
      if (res == true) {
        await app?.openAppSettings();
      }
      return;
    }
    await globalState.loadingRun(_loadPackages, tag: LoadingTag.access);
  }

  void _pinList() {
    if (!_isInit || !mounted) {
      return;
    }
    setState(() {
      _pinedList = ref.read(accessControlStateProvider).currentList;
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  IconButtonData _buildSelectAllAction({
    required bool isSelectedAll,
    required List<String> allValueList,
  }) {
    void onPressed() {
      ref.read(accessControlStateProvider.notifier).update((state) {
        final newSet = Set<String>.from(state.currentList);
        final isSelectedAll = newSet.containsAll(allValueList);
        if (isSelectedAll) {
          newSet.removeAll(allValueList);
        } else {
          newSet.addAll(allValueList);
        }
        return state.copyWithNewList(newSet.toList());
      });
    }

    final appLocalizations = context.appLocalizations;
    return isSelectedAll
        ? IconButtonData(
            glyph: AppGlyphs.deselect,
            tooltip: appLocalizations.cancelSelectAll,
            onPressed: onPressed,
          )
        : IconButtonData(
            glyph: AppGlyphs.selectAll,
            tooltip: appLocalizations.selectAll,
            onPressed: onPressed,
          );
  }

  Future<void> _handleToSetting() async {
    await showSheet<int>(
      context: context,
      builder: (context) {
        final appLocalizations = context.appLocalizations;
        return CommonScaffold(
          body: const AccessControlPanel(),
          title: appLocalizations.accessControlSettings,
        );
      },
    );
  }

  void _handleSelected(String packageName) {
    ref.read(accessControlStateProvider.notifier).update((state) {
      final newSet = Set<String>.from(state.currentList)
        ..addOrRemove(packageName);
      return state.copyWithNewList(newSet.toList());
    });
  }

  void _handleEnable(bool enable) {
    ref.read(accessControlStateProvider.notifier).update((state) {
      return state.copyWith(enable: enable);
    });
  }

  void _handleModeChanged(AccessControlMode mode) {
    ref.read(accessControlStateProvider.notifier).update((state) {
      return state.copyWith(mode: mode);
    });
  }

  Future<void> _handleBack(bool hasChanges) async {
    if (hasChanges) {
      final res = await dialogs.showSaveChanges();
      if (res == null) {
        return;
      }
      if (res) {
        _handleSave();
      }
    }
    if (!mounted) {
      return;
    }
    // The page can be the window's own destination with nothing above it in the
    // navigator: a bare pop would take the root route down to a black window, so
    // leave the way the destination was entered — back to the dashboard.
    closeRootDestination(context, ref, PageLabel.access)();
  }

  AccessControlProps _getRealAccessControlProps(
    AccessControlProps accessControl,
  ) {
    final packages = ref.read(packagesProvider);
    if (packages.isEmpty) {
      return accessControl;
    }
    final retainedNames = {
      for (final package in packages) package.packageName,
      if (system.isDesktop && !system.isAndroid) ...accessControl.currentImports,
    };
    final keepPresets =
        !system.isAndroid &&
        accessControl.mode == AccessControlMode.rejectSelected;
    return accessControl.copyWithNewList(
      accessControl.currentList
          .where(
            (item) =>
                retainedNames.contains(item) ||
                (keepPresets && isPresetBypass(_accessPlatform, item)),
          )
          .toList()
        ..sort(),
    );
  }

  void _handleSave() {
    final accessControl = ref.read(accessControlStateProvider);
    ref
        .read(vpnSettingProvider.notifier)
        .update(
          (state) => state.copyWith(
            accessControlProps: _getRealAccessControlProps(accessControl),
          ),
        );
    // Network's desktop PROCESS rules live in the applied profile, unlike the
    // Simple portal's bridge rules (which already reapply on settings changes).
    if (system.isDesktop &&
        !system.isAndroid &&
        ref.read(patchClashConfigProvider).mode == Mode.rule) {
      ref
          .read(setupActionProvider.notifier)
          .applyProfileDebounce(silence: true);
    }
  }

  Future<void> _exportToClipboard() async {
    await globalState.safeRun(() {
      final currentList = ref.read(
        accessControlStateProvider.select((state) => state.currentList),
      );
      Clipboard.setData(ClipboardData(text: currentList.join('\n')));
    });
  }

  Future<void> _importFormClipboard() async {
    await globalState.safeRun(() async {
      final data = await Clipboard.getData('text/plain');
      final text = data?.text;
      if (text == null || !mounted) return;
      final desktop = system.isDesktop && !system.isAndroid;
      final names = desktop
          ? parseDesktopAccessNames(
              text,
              windows: system.isWindows,
              packages: ref.read(packagesProvider),
            )
          : text.split('\n').toSet().toList();
      if (names.isEmpty) return;
      ref
          .read(accessControlStateProvider.notifier)
          .update((state) => state.copyWithNewList(names, imported: desktop));
    });
  }

  AccessPlatform get _accessPlatform => accessPlatformFromFlags(
    isAndroid: system.isAndroid,
    isWindows: system.isWindows,
    isMacOS: system.isMacOS,
  );

  /// Toggles one region of the smart selection: its services go into the
  /// exclusion list (bypass the tunnel) or come back out of it.
  void _toggleSmartRegion(AccessPresetRegion region) {
    ref
        .read(accessControlStateProvider.notifier)
        .update((state) => togglePresetRegion(state, _accessPlatform, region));
  }

  String _regionLabel(BuildContext context, AccessPresetRegion region) {
    final l = context.appLocalizations;
    return switch (region) {
      AccessPresetRegion.russia => l.presetRegionRussia,
      AccessPresetRegion.china => l.presetRegionChina,
      AccessPresetRegion.eu => l.presetRegionEu,
      AccessPresetRegion.us => l.presetRegionUs,
    };
  }

  List<CommonPopupMenuItem> _buildMenuItems(
    BuildContext context, {
    required AccessControlProps accessControl,
  }) {
    final appLocalizations = context.appLocalizations;
    final platform = _accessPlatform;
    return [
      CommonPopupMenuItem(
        glyph: AppGlyphs.toggle,
        label: appLocalizations.accessControl,
        subItems: [
          CommonPopupMenuItem(
            label: appLocalizations.turnOn,
            checked: accessControl.enable,
            onPressed: () => _handleEnable(true),
          ),
          CommonPopupMenuItem(
            label: appLocalizations.turnOff,
            checked: !accessControl.enable,
            onPressed: () => _handleEnable(false),
          ),
        ],
      ),
      CommonPopupMenuItem(
        glyph: AppGlyphs.sliders,
        label: appLocalizations.settings,
        onPressed: _handleToSetting,
      ),
      CommonPopupMenuItem(
        glyph: AppGlyphs.sparkle,
        label: appLocalizations.intelligentSelected,
        subItems: [
          for (final region in const [
            AccessPresetRegion.russia,
            AccessPresetRegion.china,
            AccessPresetRegion.eu,
            AccessPresetRegion.us,
          ])
            CommonPopupMenuItem(
              label: _regionLabel(context, region),
              checked: regionPresetSelected(accessControl, platform, region),
              onPressed: () => _toggleSmartRegion(region),
            ),
        ],
      ),
      CommonPopupMenuItem(
        glyph: AppGlyphs.copy,
        label: appLocalizations.clipboardExport,
        onPressed: _exportToClipboard,
      ),
      CommonPopupMenuItem(
        glyph: AppGlyphs.paste,
        label: appLocalizations.clipboardImport,
        onPressed: _importFormClipboard,
      ),
    ];
  }

  Widget _buildContent({
    required List<Package> packages,
    required Set<String> selected,
    required bool isSearching,
    required bool enabled,
    required AccessControlMode mode,
  }) {
    return FutureBuilder(
      future: _completer.future,
      builder: (context, snapshot) {
        final appLocalizations = context.appLocalizations;
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CommonCircleLoading.page());
        }
        return NullStatusSwitcher(
          isEmpty: packages.isEmpty,
          isSearching: isSearching,
          nullStatus: NullStatus(
            label: appLocalizations.noData,
            illustration: NullStatusIllustration.apps,
          ),
          child: CommonScrollBar(
            controller: _controller,
            child: ListView.builder(
              controller: _controller,
              padding: EdgeInsets.only(
                top: context.contentTopPadding,
                bottom: context.bottomInset,
              ),
              scrollCacheExtent: arrivalScrollCacheExtent(routeSettled),
              itemCount: packages.length,
              itemExtent: 72,
              itemBuilder: (_, index) {
                final package = packages[index];
                final isSelected = selected.contains(package.packageName);
                // In whitelist the selected apps are the live ones; in blacklist the
                // unselected ones are. With access control off there is no filtering, so
                // nothing is dimmed.
                final active =
                    !enabled ||
                    (mode == AccessControlMode.acceptSelected
                        ? isSelected
                        : !isSelected);
                return PackageListItem(
                  key: Key(package.packageName),
                  package: package,
                  value: isSelected,
                  dimmed: !active,
                  onChanged: (value) {
                    _handleSelected(package.packageName);
                  },
                );
              },
            ),
          ),
        );
      },
    );
  }

  Widget _buildInstalledAppsPermissionStatus() {
    final appLocalizations = context.appLocalizations;
    return NullStatus(
      label: appLocalizations.installedAppsPermissionRequired,
      description: appLocalizations.installedAppsPermissionDesc,
      illustration: NullStatusIllustration.permission,
      action: TonalButton(
        size: TonalButtonSize.bar,
        glyph: AppGlyphs.lockOpen,
        label: appLocalizations.authorize,
        onPressed: _handleGrantInstalledAppsPermission,
      ),
    );
  }

  // An imported process can be absent until it runs. Keep it searchable and
  // removable without adding synthetic entries to system-wide discovery.
  List<Package> _withImportedProcesses(
    List<Package> packages,
    AccessControlProps accessControl,
  ) {
    final imports = accessControl.currentImports;
    if (!system.isDesktop || system.isAndroid || imports.isEmpty) {
      return packages;
    }
    final installed = packages.map((package) => package.packageName).toSet();
    return [
      ...packages,
      for (final name in accessControl.currentList)
        if (imports.contains(name) && !installed.contains(name))
          Package(
            packageName: name,
            label: name.length > 4 && name.toLowerCase().endsWith('.exe')
                ? name.substring(0, name.length - 4)
                : name,
            system: false,
            internet: true,
            lastUpdateTime: 0,
          ),
    ];
  }

  void _onSearch(String value) {
    ref.read(queryProvider(QueryTag.access).notifier).value = value;
    _pinList();
  }

  @override
  Widget build(BuildContext context) {
    final isLoading = ref.watch(loadingProvider(LoadingTag.access));
    final query = SearchQuery(ref.watch(queryProvider(QueryTag.access)));
    final packages = ref.watch(packagesProvider);
    final accessControl = ref.watch(accessControlStateProvider);
    String? notice;
    if (system.isDesktop &&
        !system.isAndroid &&
        ref.watch(patchClashConfigProvider.select((s) => s.mode)) ==
            Mode.global) {
      if (system.isLinux) {
        notice = context.appLocalizations.accessControlNetworkOnly;
      } else if (accessControl.enable &&
          !ref.watch(patchClashConfigProvider.select((s) => s.tun.enable))) {
        notice = context.appLocalizations.accessControlProxyOnly;
      }
    }
    final viewPackages = _withImportedProcesses(packages, accessControl)
        .getViewList(
          pinedList: _pinedList ?? [],
          sortType: accessControl.sort,
          isFilterNonInternetApp: accessControl.isFilterNonInternetApp,
          isFilterSystemApp: accessControl.isFilterSystemApp,
        )
        .whereMatches(query, (package) => [package.label, package.packageName])
        .toList();
    final currentList = accessControl.currentList;
    final viewPackageNameList = viewPackages.map((e) => e.packageName).toList();
    final valueList = currentList.intersection(viewPackageNameList);
    final needsInstalledAppsPermission =
        packages.isEmpty && !_installedAppsPermissionGranted;
    final selectAllAction =
        accessControl.enable &&
            !needsInstalledAppsPermission &&
            viewPackageNameList.isNotEmpty
        ? _buildSelectAllAction(
            isSelectedAll: valueList.length == viewPackageNameList.length,
            allValueList: viewPackageNameList,
          )
        : null;
    final hasChanges = ref.watch(
      vpnSettingProvider.select(
        (state) =>
            _getRealAccessControlProps(state.accessControlProps) !=
            _getRealAccessControlProps(accessControl),
      ),
    );
    final rootDestination = isRootDestination(ref, PageLabel.access);
    return CommonPopScope(
      onPop: hasChanges || rootDestination
          ? (_) {
              _handleBack(hasChanges);
              return false;
            }
          : null,
      child: CommonScaffold(
        isLoading: isLoading,
        searchState: AppBarSearchState(onSearch: _onSearch),
        searchActions: [?selectAllAction],
        searchInBar: true,
        title: context.appLocalizations.appAccessControl,
        confirmationAction: hasChanges
            ? IconButtonData(
                glyph: AppGlyphs.check,
                onPressed: _handleSave,
                tooltip: context.appLocalizations.save,
              )
            : null,
        iconActions: [?selectAllAction],
        menuItems: _buildMenuItems(context, accessControl: accessControl),
        body: AppBarClearance(
          child: Column(
            children: [
              // The tour's exceptions lesson is taught on this real page: a
              // non-dimming banner explains the bottom Allow selector and offers
              // the country presets through the same draft this page saves.
              ValueListenableBuilder<bool>(
                valueListenable: tutorialAccessLessonActive,
                builder: (context, lessonActive, _) {
                  if (!lessonActive) return const SizedBox.shrink();
                  return _AccessTutorialGuidance(
                    accessControl: accessControl,
                    platform: _accessPlatform,
                    onToggleRegion: _toggleSmartRegion,
                    onDone: () => unawaited(_handleBack(hasChanges)),
                  );
                },
              ),
              Expanded(
                child: needsInstalledAppsPermission
                    ? _buildInstalledAppsPermissionStatus()
                    : FloatingFootBar(
                        bar: _AccessStatus(
                          accessControl: accessControl,
                          onEnable: () => _handleEnable(true),
                          onModeChanged: _handleModeChanged,
                        ),
                        body: Column(
                          children: [
                            if (notice != null) _AccessNotice(notice),
                            Expanded(
                              child: DisabledMask(
                                status: !accessControl.enable,
                                child: _buildContent(
                                  packages: viewPackages,
                                  selected: valueList.toSet(),
                                  isSearching: query.isNotEmpty,
                                  enabled: accessControl.enable,
                                  mode: accessControl.mode,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AccessStatus extends StatelessWidget {
  const _AccessStatus({
    required this.accessControl,
    required this.onEnable,
    required this.onModeChanged,
  });

  final AccessControlProps accessControl;
  final VoidCallback onEnable;
  final ValueChanged<AccessControlMode> onModeChanged;

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final enabled = accessControl.enable;
    if (!enabled) {
      return Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 6, 8, 6),
        child: Row(
          spacing: 12,
          children: [
            GlyphIcon(
              AppGlyphs.info,
              size: 20,
              color: colorScheme.onSurfaceVariant,
            ),
            Expanded(
              child: Text(
                appLocalizations.accessControlDisabledDesc,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyle.footnote
                    .of(context)
                    .copyWith(color: colorScheme.onSurface),
              ),
            ),
            TonalButton(
              size: TonalButtonSize.compact,
              label: appLocalizations.turnOn,
              onPressed: onEnable,
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 6, 16, 6),
      child: SegmentedControl<AccessControlMode>(
        segments: [
          (
            AccessControlMode.rejectSelected,
            '${appLocalizations.accessControlDeny} ${accessControl.rejectList.length}',
          ),
          (
            AccessControlMode.acceptSelected,
            '${appLocalizations.accessControlAllow} ${accessControl.acceptList.length}',
          ),
        ],
        value: accessControl.mode,
        onChanged: onModeChanged,
      ),
    );
  }
}

/// The tour's exceptions lesson, shown on the real apps screen without a mask.
///
/// It offers the Chinese and Russian services through the same smart-selection
/// draft toggle the page menu uses; nothing is persisted until the owner saves.
class _AccessTutorialGuidance extends StatelessWidget {
  const _AccessTutorialGuidance({
    required this.accessControl,
    required this.platform,
    required this.onToggleRegion,
    required this.onDone,
  });

  final AccessControlProps accessControl;
  final AccessPlatform platform;
  final ValueChanged<AccessPresetRegion> onToggleRegion;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final colorScheme = context.colorScheme;
    return Container(
      key: const Key('tutorial-access-guidance'),
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      decoration: ShapeDecoration(
        color: colorScheme.surfaceContainerHigh,
        shape: AppShape.md.copyWith(
          side: BorderSide(color: colorScheme.primary.withValues(alpha: 0.35)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            l.tutorialTitle10,
            style: AppTextStyle.subheadline.of(context, emphasized: true).copyWith(color: colorScheme.onSurface),
          ),
          const SizedBox(height: 4),
          Text(
            l.tutorialAccessHint,
            style: AppTextStyle.footnote
                .of(context)
                .copyWith(color: colorScheme.onSurfaceVariant, height: 1.3),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 16,
            runSpacing: 4,
            children: [
              for (final region in const [
                AccessPresetRegion.china,
                AccessPresetRegion.russia,
              ])
                _AccessTutorialRegionRow(
                  label: switch (region) {
                    AccessPresetRegion.china => l.presetRegionChina,
                    AccessPresetRegion.russia => l.presetRegionRussia,
                    AccessPresetRegion.eu => l.presetRegionEu,
                    AccessPresetRegion.us => l.presetRegionUs,
                  },
                  checked: regionPresetSelected(
                    accessControl,
                    platform,
                    region,
                  ),
                  onTap: () => onToggleRegion(region),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(onPressed: onDone, child: Text(l.tutorialOk)),
          ),
        ],
      ),
    );
  }
}

class _AccessTutorialRegionRow extends StatelessWidget {
  const _AccessTutorialRegionRow({
    required this.label,
    required this.checked,
    required this.onTap,
  });

  final String label;
  final bool checked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      mouseCursor: clickableCursor,
      customBorder: AppShape.all(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            GlyphIcon(
              checked ? AppGlyphs.checkBox : AppGlyphs.emptyBox,
              size: 22,
              fill: checked ? 1 : 0,
              color: checked
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 6),
            Text(label, style: AppTextStyle.subheadline.of(context)),
          ],
        ),
      ),
    );
  }
}

class _AccessNotice extends StatelessWidget {
  const _AccessNotice(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 0),
      child: Row(
        spacing: 12,
        children: [
          GlyphIcon(
            AppGlyphs.info,
            size: 20,
            color: colorScheme.onSurfaceVariant,
          ),
          Expanded(
            child: Text(
              message,
              style: AppTextStyle.footnote
                  .of(context)
                  .copyWith(color: colorScheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}

class PackageListItem extends StatelessWidget {
  final Package package;
  final bool value;
  final bool dimmed;
  final void Function(bool?) onChanged;

  const PackageListItem({
    super.key,
    required this.package,
    required this.value,
    required this.dimmed,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final icon = system.isDesktop && !system.isAndroid
        ? DesktopPackageIcon(package: package, size: 48)
        : PackageIcon(packageName: package.packageName, size: 48);
    final textColor = dimmed ? colorScheme.onSurfaceVariant : null;
    return ListItem.checkbox(
      leading: dimmed
          ? ColorFiltered(
              colorFilter: const ColorFilter.matrix(_dimmedIconMatrix),
              child: icon,
            )
          : icon,
      title: Text(
        package.label,
        style: TextStyle(overflow: TextOverflow.ellipsis, color: textColor),
        maxLines: 1,
      ),
      subtitle: Text(
        package.packageName,
        style: TextStyle(overflow: TextOverflow.ellipsis, color: textColor),
        maxLines: 1,
      ),
      value: value,
      onChanged: onChanged,
    );
  }
}

/// Turns an app icon to greyscale for a filter that is not routed: the coloured icon is
/// the "live" signal, and the grey one is "not going through the portal".
const _dimmedIconMatrix = <double>[
  0.2126, 0.7152, 0.0722, 0, 0, //
  0.2126, 0.7152, 0.0722, 0, 0, //
  0.2126, 0.7152, 0.0722, 0, 0, //
  0, 0, 0, 1, 0, //
];

class AccessControlPanel extends StatelessWidget {
  const AccessControlPanel({super.key});

  static ConfigWriter<T> _writer<T>(
    AccessControlProps Function(AccessControlProps state, T value) update,
  ) {
    return (ref, value) => ref
        .read(accessControlStateProvider.notifier)
        .update((state) => update(state, value));
  }

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16).copyWith(
        top: context.contentTopPadding,
        bottom: 32 + context.bottomInset,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          generateSection(
            items: [
              ConfigOptionsItem<AccessSortType>(
                title: (l) => l.sort,
                options: AccessSortType.values,
                textBuilder: (type) => switch (type) {
                  AccessSortType.none => appLocalizations.defaultText,
                  AccessSortType.name => appLocalizations.name,
                  AccessSortType.time => appLocalizations.time,
                },
                selector: accessControlStateProvider.select(
                  (state) => state.sort,
                ),
                onChanged: _writer(
                  (state, value) => state.copyWith(sort: value),
                ),
              ),
            ],
          ),
          generateSection(
            title: appLocalizations.source,
            items: [
              ConfigToggleItem(
                title: (l) => l.systemApp,
                selector: accessControlStateProvider.select(
                  (state) => !state.isFilterSystemApp,
                ),
                onChanged: _writer(
                  (state, value) => state.copyWith(isFilterSystemApp: !value),
                ),
              ),
              ConfigToggleItem(
                title: (l) => l.noNetworkApp,
                selector: accessControlStateProvider.select(
                  (state) => !state.isFilterNonInternetApp,
                ),
                onChanged: _writer(
                  (state, value) =>
                      state.copyWith(isFilterNonInternetApp: !value),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
