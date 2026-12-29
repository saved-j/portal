import 'dart:async';

import 'package:url_launcher/url_launcher.dart';

import 'package:collection/collection.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/service_probe.dart' show routedOutbound;
import 'package:fl_clash/enum/enum.dart'
    show MessageLevel, Mode, PageLabel, SimplePortalFormat;
import 'package:fl_clash/manager/theme_manager.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/outbound_ip.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/add.dart';
import 'package:fl_clash/views/access.dart';
import 'package:fl_clash/views/tutorial/portal_tutorial.dart';
import 'package:fl_clash/views/tutorial/tutorial_bus.dart';
import 'package:fl_clash/views/profiles/profiles.dart';
import 'package:fl_clash/views/profiles/subscription_share.dart';
import 'package:fl_clash/views/tools.dart';
import 'package:fl_clash/views/navigation.dart';
import 'package:fl_clash/views/connection/connection_feeds.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'portal_controls.dart';
import 'portal_direct_bus.dart';
import 'portal_filter_circuit.dart';
import 'portal_filter_flow.dart';
import 'portal_gateway.dart';
import 'portal_stage.dart';
import 'portal_route_country.dart' show selectedRouteCountryCode;
import 'package:fl_clash/core/auto_country_filter.dart' show serverCountryCode;
import 'portal_visual_focus.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:fl_clash/common/outbound.dart';
import 'package:fl_clash/ui/haptics.dart';

/// Test-only counters for the hidden-window energy contract on the two header
/// controls: a blurred or minimized dashboard must not rebuild the DIRECT hub
/// or the portal connect button on provider traffic. The increments live
/// inside asserts, so release builds compile them out.
@visibleForTesting
class PortalHeroProbe {
  int hubBuilds = 0;
  int connectBuilds = 0;

  void reset() {
    hubBuilds = 0;
    connectBuilds = 0;
  }
}

/// The process-wide [PortalHeroProbe] the widget test reads.
@visibleForTesting
final portalHeroProbe = PortalHeroProbe();

const heroMaxWidth = 520.0;

const _gap = 12.0;
const _scrollToggleHeight = 48.0;
const _gatewaySide = PortalCircuitLayout.portalRadius * 2;

/// Horizontal inset of the dashboard body. The header is exempt: its corner
/// buttons sit flush at the screen's own edges.
const _heroSide = 16.0;

// The pinned header and the floating power control share this breakpoint.
bool _wideHero(double viewportWidth) =>
    getProfilesColumns(viewportWidth - 2 * _heroSide,
        spacing: 16, minItemWidth: 320) > 1;

RadialGradient _spaceWallGradient(Color haze, Color sky) => RadialGradient(
  center: const Alignment(0, -.68),
  radius: 1.15,
  colors: [haze, sky],
);

/// True while the tour is up: the working screen does not scroll under it.
///
/// The tour measures its target every frame, so a frame cannot lag behind a scroll — but a page the
/// owner scrolls by accident still moves the control out from under the card he is reading. With
/// the list frozen, nothing moves unless the tour moves it.
final tourScrollLocked = ValueNotifier<bool>(false);

class HeroDashboard extends ConsumerStatefulWidget {
  const HeroDashboard({super.key, this.space = false});

  final bool space;

  @override
  ConsumerState<HeroDashboard> createState() => _HeroDashboardState();
}

class _HeroDashboardState extends ConsumerState<HeroDashboard>
    with PortalVisualGateAware<HeroDashboard> {
  late final OutboundIpProbe _probe;
  late final ScrollController _scrollController;

  /// Header buttons remain independent of the screen-edge wires.
  final _settingsKey = GlobalKey();
  final _appsKey = GlobalKey();
  final _connectionsKey = GlobalKey();
  final _subscriptionsKey = GlobalKey();
  final _circuitKey = GlobalKey();
  final _heroAreaKey = GlobalKey();
  final _filterStripKey = GlobalKey(debugLabel: 'hero-filter-strip');
  final _gatewayFocusNode = FocusNode(debugLabel: 'Portal gateway');
  bool _showScrollToggle = false;

  /// Guards against the tour being pushed twice when the profile list and the first frame
  /// both qualify in the same launch.
  bool _tourRequested = false;

  /// Profiles whose broken-subscription recovery already ran this session.
  final Set<int> _recoveredBroken = {};

  @override
  void initState() {
    super.initState();
    _scrollController = sheetScrollController(context);
    heroScroll = _scrollController;
    _probe = ref.read(outboundIpProbeProvider.notifier)..watch(routedOutbound);
    // The lock changes what the list does, so the page has to be built again when the tour opens
    // or closes: a physics argument is read at build time and nowhere else.
    tourScrollLocked.addListener(_onLockChanged);
    _scrollController.addListener(_onHeroScroll);
    // The tour runs once, on the first screen a person can act on: a subscription is loaded
    // and there is something to point at. It is drawn after the frame, because it measures
    // the widgets underneath and they have to be laid out first.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _maybeShowTutorial();
    });
  }

  /// Shows the tour once a profile exists to point at, but only on the first
  /// launch before the owner has completed it, and only in the network mode:
  /// the simple portal's first run belongs to its own intro. Called on the
  /// first frame, whenever the profile list changes — a subscription imported
  /// after launch (the normal first run: install, then import) still starts the
  /// tour instead of being missed by a one-shot check that ran before the list
  /// was populated — and whenever the mode changes, so a first run that began
  /// in the simple portal still starts the walk the moment the owner switches
  /// to the network himself.
  ///
  /// A completed tour is never auto-started again, neither on later startups
  /// nor after an upgrade; the Settings item remains the manual replay entry.
  void _maybeShowTutorial() {
    if (!mounted || _tourRequested) return;
    final setting = ref.read(appSettingProvider);
    if (setting.tutorialSeen) return;
    // Desktop users who have not seen the tour get the same one-time offer as
    // mobile users; completion or dismissal persists tutorialSeen for upgrades.
    if (ref.read(profilesProvider).isEmpty) return;
    // Each mode teaches itself: the simple portal's intro owns the simple mode's first run,
    // and the walk owns the network mode's. In the simple mode the walk is not opened — it
    // would force the simple portal back just to teach the switch.
    if (ref.read(patchClashConfigProvider).mode != Mode.rule) return;
    // There is nothing to teach without a network subscription: the tour is about the mode
    // switch, the filter strip and the tile layout, and those are the engine's. A user who only
    // has an xray subscription keeps `tutorialSeen` false, so if a network subscription arrives
    // later the tour starts then — exactly when the mode becomes teachable.
    final engineReady = ref.watch(
      portalAvailabilityProvider.select((state) => state.engine.available),
    );
    if (!engineReady) return;
    // A fresh tour starts from the beginning; an interrupted first-run tour of
    // the current version resumes where it stopped.
    final visibleSteps = tutorialStepsFor(
      isAndroid: system.isAndroid,
      engineAvailable: engineReady,
    );
    final resume = tutorialStartStep(
      seen: setting.tutorialSeen,
      version: setting.tutorialVersion,
      step: setting.tutorialStep,
      visibleSteps: visibleSteps.length,
    );
    // The simple-mode simulation itself lives in `showPortalTutorial`, the one shared entry
    // point, so it holds for the settings item too.
    _tourRequested = true;
    showPortalTutorial(context, fromStep: resume);
  }

  /// A read failure is not evidence that the user wants to unsubscribe.
  void _recoverBrokenProfile() {
    final profile = ref.read(currentProfileProvider);
    if (profile == null || !_recoveredBroken.add(profile.id)) return;
    unawaited(() async {
      final recovered = await ref.read(profilesActionProvider.notifier)
          .recoverInvalidDocument(profile);
      if (!mounted) return;
      if (recovered) {
        ref.invalidate(engineFormatStatusProvider);
        if (ref.read(currentProfileIdProvider) == profile.id) {
          dialogs.showNotifier(Localizations.localeOf(context).languageCode == 'ru'
              ? 'Восстановлена последняя рабочая конфигурация'
              : 'Restored last working configuration');
        }
        return;
      }
      if (ref.read(currentProfileProvider) != profile) return;
      try {
        await ref.read(profilesActionProvider.notifier).updateProfile(profile);
      } catch (_) {
        if (!mounted || ref.read(currentProfileProvider) != profile) return;
        await ref.read(subscriptionRefreshFailuresProvider.notifier)
            .markFailed(profile.id);
        if (!mounted || ref.read(currentProfileProvider) != profile) return;
        dialogs.showNotifier(currentAppLocalizations.subscriptionUpdateFailed,
            level: MessageLevel.error);
      }
    }());
  }

  void _onHeroScroll() {
    if (!mounted || !_scrollController.hasClients) return;
    final box = _heroAreaKey.currentContext?.findRenderObject();
    final gate = tutorialKeys[TutorialTarget.start]?.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize ||
        gate is! RenderBox || !gate.hasSize || !gate.attached) {
      return;
    }
    final bottom = gate.localToGlobal(Offset(0, gate.size.height), ancestor: box).dy;
    final show = _scrollController.offset >= bottom;
    if (_showScrollToggle != show) setState(() => _showScrollToggle = show);
  }

  void _onLockChanged() {
    // The overlay clears the lock while it is unmounting. Defer the rebuild:
    // its listeners run while Flutter has the widget tree locked.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // The tour holds an overlay pause lease, so portalGateOpen is false
      // precisely when the scroll lock changes. Unlike live visual data,
      // physics must rebuild even behind that overlay; this is a one-shot
      // gesture-state update, not a background timer.
      if (mounted) setState(() {});
    });
  }

  /// The listeners below are registered with `ref.listen`, which Riverpod
  /// does not pause under `TickerMode(false)`. They are UI-only: while the
  /// gate is closed they do nothing, and on return the latest state is
  /// re-read once instead of replaying hidden-time events.
  @override
  void onPortalVisualPaused() {}

  @override
  void onPortalVisualResumed() {
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _maybeShowTutorial();
    });
    if (ref.read(engineFormatStatusProvider).value?.status ==
        EngineFormatStatus.parseFailed) {
      _recoverBrokenProfile();
    }
  }

  @override
  void dispose() {
    _gatewayFocusNode.dispose();
    _scrollController.removeListener(_onHeroScroll);
    _scrollController.dispose();
    tourScrollLocked.removeListener(_onLockChanged);
    _probe.unwatch(routedOutbound);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The profile list can arrive after the first frame (import after install): listen for it
    // so the tour still starts when the first profile lands.
    ref.listen(profilesProvider, (_, _) {
      if (!portalGateOpen) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _maybeShowTutorial();
      });
    });
    // The engine's document is parsed after the profile lands: on the very first frame it is not
    // ready yet and the tour would be turned away. When it becomes available, try again.
    ref.listen(
      portalAvailabilityProvider.select((state) => state.engine.available),
      (_, _) {
        if (!portalGateOpen) return;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _maybeShowTutorial();
        });
      },
    );
    // The walk belongs to the network mode: a first run that began in the simple portal starts
    // it the moment the owner switches to the network, instead of having been turned away once
    // and never offered again.
    ref.listen(patchClashConfigProvider.select((config) => config.mode), (
      _,
      _,
    ) {
      if (!portalGateOpen) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _maybeShowTutorial();
      });
    });
    ref.listen(engineFormatStatusProvider, (previous, next) {
      if (!portalGateOpen) return;
      if (next.value?.status != EngineFormatStatus.parseFailed) return;
      _recoverBrokenProfile();
    });
    final body = _buildBody(context);
    if (!widget.space) return body;
    return PortalSpaceScope(
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        // Cover the status bar above the dashboard's SafeArea as well.
        sized: false,
        value: const SystemUiOverlayStyle(
          statusBarBrightness: Brightness.dark,
          statusBarIconBrightness: Brightness.light,
          systemNavigationBarIconBrightness: Brightness.light,
        ),
        child: Theme(
          data: watchAppTheme(ref, Brightness.dark, spaceDashboard: true),
          child: Material(
            color: Color(PortalPalette.wall.sky),
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: _spaceWallGradient(
                  Color(PortalPalette.wall.haze),
                  Color(PortalPalette.wall.sky),
                ),
              ),
              child: body,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, Mode mode, Profile profile) {
    final space = widget.space;
    final settings = IconButton(
      key: _settingsKey,
      tooltip: context.appLocalizations.tools,
      // Desktop shortcuts reuse their tab; phones keep route history.
      onPressed: () => openRootDestination(
        context,
        ref,
        PageLabel.tools,
        (_) => const ToolsView(),
      ),
      icon: GlyphIcon(
        AppGlyphs.settings,
        size: 22,
        color: space ? Colors.white : null,
      ),
    );
    final apps = KeyedSubtree(
      key: _appsKey,
      child: IconButton(
        // Shortcut to the per-app bypass list: the one setting a
        // user reaches for while looking at the server list.
        tooltip: context.appLocalizations.accessControl,
        key: tutorialKeys[TutorialTarget.accessControl],
        onPressed: () {
          // The tour hides while the apps list is up and advances only
          // when the owner closes that screen.
          tutorialScreenPushed(
            closeRootDestination(context, ref, PageLabel.access),
          );
          unawaited(
            openRootDestination(
              context,
              ref,
              PageLabel.access,
              (_) => const AccessView(),
            ).whenComplete(tutorialScreenPopped),
          );
        },
        icon: GlyphIcon(
          AppGlyphs.appsList,
          size: 22,
          color: space ? Colors.white : null,
        ),
      ),
    );
    final connections = _DirectHubButton(
      connectionsKey: _connectionsKey,
      onPressed: () => openRootDestination(
        context,
        ref,
        PageLabel.connections,
        (_) => const ConnectionFeedsView(),
      ),
      onDoubleTap: () =>
          ref.read(portalConnectionsBadgeProvider.notifier).toggle(),
    );
    final profiles = GestureDetector(
      onDoubleTap: () =>
          ref.read(portalProfilesBadgeProvider.notifier).toggle(),
      child: IconButton(
        key: _subscriptionsKey,
        tooltip: context.appLocalizations.profiles,
        onPressed: () => openRootDestination(
          context,
          ref,
          PageLabel.profiles,
          (_) => const ProfilesView(),
        ),
        icon: Badge(
          backgroundColor: space
              ? PortalPalette.dashboard.primary
              : const Color(0xFF00F5A0),
          textColor: space ? PortalPalette.page : const Color(0xFF07110C),
          isLabelVisible: ref.watch(portalProfilesBadgeProvider),
          label: Text('${ref.watch(profilesProvider).length}'),
          child: GlyphIcon(
            AppGlyphs.profiles,
            size: 22,
            color: space ? Colors.white : null,
          ),
        ),
      ),
    );
    return Stack(
      alignment: Alignment.center,
      children: [
        Row(
          children: [
            SizedBox(
              width: 96,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [settings, apps],
              ),
            ),
            const Spacer(),
            if (mode != Mode.global) connections,
            profiles,
          ],
        ),
      ],
    );
  }

  Widget _buildBody(BuildContext context) {
    // The header can show a remaining subscription without choosing it for the core.
    // Mode entry still requires the matching slot and a usable document.
    final profiles = ref.watch(profilesProvider);
    final slots = ref.watch(portalProfileSlotsProvider);
    final mode = ref.watch(
      patchClashConfigProvider.select((config) => config.mode),
    );
    final selectedId = mode == Mode.global
        ? slots.simpleProfileId
        : slots.networkProfileId;
    final profile = profiles.getProfile(selectedId) ?? profiles.firstOrNull;
    final padding = EdgeInsets.fromLTRB(
      _heroSide,
      MediaQuery.paddingOf(context).top + 8,
      _heroSide,
      16 + context.bottomInset,
    );
    if (profile == null) {
      return LayoutBuilder(
        builder: (context, viewport) => SingleChildScrollView(
          padding: padding,
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: heroMaxWidth,
                minHeight: viewport.hasBoundedHeight
                    ? viewport.deflate(padding).maxHeight
                    : 0,
              ),
              child: const _EmptyHero(),
            ),
          ),
        ),
      );
    }
    final header = _buildHeader(context, mode, profile);
    final running =
        (widget.space || mode == Mode.rule) && ref.watch(isStartProvider);
    final suspended = widget.space && running && ref.watch(suspendProvider);
    final networkOn = mode == Mode.rule && running;
    final engineGroups = networkOn
        ? ref.watch(groupsProvider)
        : const <Group>[];
    final subscriptionGroups = engineGroups.isNotEmpty
        ? engineGroups
        : (networkOn
              ? ref.watch(profilePortalGroupsProvider).value ?? const <Group>[]
              : const <Group>[]);
    final subscriptionNames = [
      for (final group in portalGroups(subscriptionGroups)) group.name,
    ];
    final clock = ref.read(portalFilterClockProvider);
    Widget gateway(double gateWidth) {
      final connect = _ConnectButton(
        key: tutorialKeys[TutorialTarget.start],
        focusNode: _gatewayFocusNode,
        gateWidth: gateWidth,
      );
      if (!networkOn) return connect;
      return PortalFilterCircuit(
        key: _circuitKey,
        subscriptionFilters: subscriptionNames,
        // One clock for every corner-row consumer: the circuit, the
        // header hub and the bus overlay all age against it.
        clock: clock,
        // The one on-demand seam: each card resolves its own
        // detail facts through the filter ledger's tooltip
        // contract. Connection hosts inside are display-only
        // private URLs and must never be logged anywhere.
        detailsLoader: (flow) async {
          final tooltip = await ref
              .read(portalFlowProvider.notifier)
              .tooltipFor(flow.name, subscriptionNames, target: flow.target);
          if (tooltip == null) return null;
          return PortalFilterDetails(
            name: tooltip.name,
            uploadBytesPerSecond: tooltip.uploadBytesPerSecond,
            downloadBytesPerSecond: tooltip.downloadBytesPerSecond,
            openConnections: tooltip.openConnections,
            fromSnapshot: tooltip.fromSnapshot,
            connections: [
              for (final connection in tooltip.connections)
                PortalConnectionDetails(
                  uploadBytesPerSecond: connection.uploadBytesPerSecond,
                  downloadBytesPerSecond: connection.downloadBytesPerSecond,
                  active: connection.active,
                  host: connection.host,
                ),
            ],
          );
        },
        child: connect,
      );
    }

    Widget buildControls(double gateWidth, {required bool withMode}) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        gateway(gateWidth),
        const SizedBox(height: _gap),
        PortalPlanCard(key: portalPlanCardKey),
        SizedBox(height: withMode || system.isTV ? _gap : _gap / 2),
        if (withMode)
          if (system.isTV)
            Focus(
              canRequestFocus: false,
              skipTraversal: true,
              onKeyEvent: (_, event) {
                if (event is! KeyDownEvent ||
                    event.logicalKey != LogicalKeyboardKey.arrowUp) {
                  return KeyEventResult.ignored;
                }
                _gatewayFocusNode.requestFocus();
                return KeyEventResult.handled;
              },
              child: const PortalModeSwitch(),
            )
          else
            const PortalModeSwitch(),
      ],
    );
    final physics = tourScrollLocked.value
        ? const NeverScrollableScrollPhysics()
        : const AlwaysScrollableScrollPhysics();
    // One shared gate for the whole dashboard motion: the gateway, the
    // circuit and the header bus overlay follow the exact same condition,
    // mounted by the page shell above DashboardView.
    // The overlay spans the body; each card connects to the nearest screen
    // border, never to the header controls.
    final page = PortalDirectBusOverlay(
      settingsKey: _settingsKey,
      appsKey: _appsKey,
      connectionsKey: _connectionsKey,
      subscriptionsKey: _subscriptionsKey,
      circuitKey: _circuitKey,
      subscriptionFilters: subscriptionNames,
      clock: clock,
      // Tapping anywhere blank clears only the visual filter focus; the
      // underlying group/server-list selection never moves. A tap that
      // lands on a corner card is not blank space and keeps the focus, so
      // the selected filter's icon never reappears in the portal centre.
      onBlankTapUp: (details) {
        if (!mounted || !portalGateOpen) return;
        final circuitBox =
            _circuitKey.currentContext?.findRenderObject() as RenderBox?;
        if (circuitBox != null && circuitBox.attached && circuitBox.hasSize) {
          final local = circuitBox.globalToLocal(details.globalPosition);
          final flows = ref
              .read(portalFlowProvider.notifier)
              .visible(subscriptionNames, clock());
          final layout = PortalCircuitLayout(
            width: circuitBox.size.width,
            flows: flows,
          );
          if (layout.slots.any((slot) => slot.rect.contains(local))) {
            return;
          }
        }
        ref.read(portalFilterFocusProvider.notifier).clear();
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth - padding.horizontal;
          final wide = _wideHero(constraints.maxWidth);
          final servers = PortalServerList(
            key: tutorialKeys[TutorialTarget.autoPingColumn],
            showFilterStrip: false,
            sliver: true,
          );
          final gateWidth = widget.space && networkOn
              ? PortalCircuitLayout.doorwayWidth(width)
              : _gatewaySide;
          final controls = buildControls(gateWidth, withMode: wide);
          final panel = widget.space
              ? Consumer(
                  child: controls,
                  builder: (context, scope, child) {
                    final live =
                        running &&
                        !suspended &&
                        (wide || !_showScrollToggle) &&
                        PortalVisualFocusScope.dataVisibleOf(context);
                    final rate = live && mode == Mode.rule
                        ? scope.watch(
                            portalLiveProvider.select((v) => v.down + v.up),
                          )
                        : 0;
                    String? region;
                    if (live &&
                        mode == Mode.global &&
                        slots.simpleProfileFormat == SimplePortalFormat.xray) {
                      final pick = scope.watch(
                        portalSelectionProvider.select((s) => s.xray),
                      );
                      final server = scope
                          .watch(xrayServersProvider)
                          .value
                          ?.firstWhereOrNull((v) => v.name == pick);
                      if (server != null) {
                        region =
                            serverCountryCode(server) ??
                            portalDisplayCountry(
                              server.name,
                              flag: server.flag,
                            );
                      }
                    } else if (live && mode == Mode.global) {
                      final groups = scope.watch(groupsProvider);
                      final current = scope.watch(
                        currentProfileProvider.select(
                          (p) => p?.currentGroupName,
                        ),
                      );
                      final selected =
                          groups.firstWhereOrNull((g) => g.name == current) ??
                          groups.firstWhereOrNull(
                            (g) => !isBuiltinOutboundName(g.name),
                          );
                      if (selected != null) {
                        region = selectedRouteCountryCode(
                          selected.name,
                          groups,
                        );
                      }
                    }
                    return PortalStage(
                      country: mode == Mode.global ? (region ?? '') : null,
                      bytesPerSecond: rate,
                      gateSize: Size(gateWidth, _gatewaySide),
                      wallInset: _heroSide,
                      flight: mode == Mode.rule,
                      powered: running,
                      suspended: suspended || (!wide && _showScrollToggle),
                      child: child!,
                    );
                  },
                )
              : controls;
          if (wide) {
            // The connection, plan, mode and horizontal filter tiles remain fixed.
            // Only server rows have a vertical scroll position.
            // The header remains full-bleed; the card wires terminate at
            // the screen border below it.
            return Padding(
              padding: EdgeInsets.only(top: padding.top),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  header,
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(bottom: padding.bottom),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SizedBox(height: 8),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: _heroSide),
                            child: Stack(
                              children: [
                                panel,
                                if (widget.space)
                                  const Positioned(
                                    right: 12,
                                    top: 0,
                                    bottom: 0,
                                    child: Center(
                                      child: _SpaceFpsOnDashboard(),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 4),
                          // Match the narrow strip's full-bleed width. Reparenting
                          // retains its keyed scrollable and tile state.
                          if (mode == Mode.rule)
                            ClipRect(child: PortalFilterStrip(key: _filterStripKey)),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: _heroSide),
                              child: CustomScrollView(
                                controller: _scrollController,
                                physics: physics,
                                slivers: [servers],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          }
          final inset = system.isTV ? 0.0 : MediaQuery.paddingOf(context).top;
          final pinFilters = mode == Mode.rule && !system.isTV &&
              (networkOn
                  ? subscriptionGroups.isNotEmpty
                  : ref.watch(groupsProvider).isNotEmpty ||
                      (ref.watch(profilePortalGroupsProvider).value?.isNotEmpty ?? false));
          Widget toolbar(Widget child, {bool strip = false}) {
            final bar = Padding(
              padding: EdgeInsets.symmetric(horizontal: strip ? 0 : _heroSide, vertical: _gap / 2),
              child: child,
            );
            return SliverLayoutBuilder(builder: (context, geometry) {
              // While scrolling in flow the actual wall is already behind us.
              // At the pin point occlude servers with the same slice of wall.
              final pinned = geometry.scrollOffset > 0;
              return PinnedHeaderSliver(
                child: Stack(children: [
                  if (pinned)
                    Positioned.fill(
                      child: widget.space
                          ? ClipRect(
                              child: OverflowBox(
                                alignment: Alignment.topCenter,
                                minHeight: constraints.maxHeight,
                                maxHeight: constraints.maxHeight,
                                child: Transform.translate(
                                  offset: Offset(0, -inset),
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: _spaceWallGradient(
                                        Color(PortalPalette.wall.haze),
                                        Color(PortalPalette.wall.sky),
                                      ),
                                    ),
                                    child: const SizedBox.expand(),
                                  ),
                                ),
                              ),
                            )
                          : ColoredBox(color: Theme.of(context).scaffoldBackgroundColor),
                    ),
                  SizedBox(width: double.infinity, child: bar),
                ]),
              );
            });
          }

          return Stack(
            children: [
              Padding(
                padding: EdgeInsets.only(top: inset),
                child: CustomScrollView(
                  controller: _scrollController,
                  physics: physics,
                  slivers: [
                    SliverToBoxAdapter(
                      child: Padding(
                        key: _heroAreaKey,
                        padding: EdgeInsets.only(top: padding.top - inset),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            header,
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: _heroSide,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const SizedBox(height: 8),
                                  Stack(
                                    children: [
                                      panel,
                                      if (widget.space)
                                        const Positioned(
                                          right: 4,
                                          top: 0,
                                          bottom: 0,
                                          child: Center(
                                            child: _SpaceFpsOnDashboard(),
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (!system.isTV && !pinFilters)
                      toolbar(const PortalModeSwitch())
                    else
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(_heroSide, _gap / 2, _heroSide, _gap / 2),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (system.isTV)
                                Focus(
                                  canRequestFocus: false,
                                  skipTraversal: true,
                                  onKeyEvent: (_, event) {
                                    if (event is! KeyDownEvent ||
                                        event.logicalKey != LogicalKeyboardKey.arrowUp) {
                                      return KeyEventResult.ignored;
                                    }
                                    _gatewayFocusNode.requestFocus();
                                    return KeyEventResult.handled;
                                  },
                                  child: const PortalModeSwitch(),
                                )
                              else
                                const PortalModeSwitch(),
                              if (system.isTV && mode == Mode.rule) ...[
                                const SizedBox(height: 4),
                                ConstrainedBox(
                                    constraints: const BoxConstraints(maxHeight: 96),
                                    child: const SingleChildScrollView(
                                      child: PortalFilterStrip(),
                                    ),
                                  ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    if (pinFilters) toolbar(PortalFilterStrip(key: _filterStripKey), strip: true),
                    SliverPadding(
                        padding: EdgeInsets.fromLTRB(
                          _heroSide,
                          _gap / 2,
                          _heroSide,
                          // Keep the final server reachable above the floating control.
                          _gap + padding.bottom + _scrollToggleHeight,
                        ),
                        sliver: servers,
                    ),
                  ],
                ),
              ),
              if (!tourScrollLocked.value)
                Positioned(
                  right: _heroSide,
                  bottom: 16 + MediaQuery.paddingOf(context).bottom,
                  child: _PortalToggleReveal(visible: _showScrollToggle),
                ),
            ],
          );
        },
      ),
    );
    return page;
  }
}

/// Keep a single control through a scroll reversal. When dismissed, unmount
/// the consumer as well as the symbol so the clock and counters go quiet.
class _PortalToggleReveal extends ConsumerStatefulWidget {
  const _PortalToggleReveal({required this.visible});

  final bool visible;

  @override
  ConsumerState<_PortalToggleReveal> createState() =>
      _PortalToggleRevealState();
}

class _PortalToggleRevealState extends ConsumerState<_PortalToggleReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final _progress = _controller.drive(CurveTween(curve: Curves.easeInOut));
  bool _animate = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
      reverseDuration: const Duration(milliseconds: 160),
      value: widget.visible ? 1 : 0,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _animate = PortalVisualFocusScope.isActiveOf(context);
    if (!_animate) _controller.value = widget.visible ? 1 : 0;
  }

  @override
  void didUpdateWidget(_PortalToggleReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible == oldWidget.visible) return;
    if (!_animate) {
      _controller.value = widget.visible ? 1 : 0;
    } else if (widget.visible) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  // Reuse the reveal for a short dip on a new portal or connection phase.
  // Reversing a scroll cancels this future; data updates never trigger it.
  void _pulse() {
    if (!_animate || !widget.visible || _controller.isAnimating) return;
    _controller.animateTo(.55, duration: const Duration(milliseconds: 90)).then(
      (_) {
        if (mounted && widget.visible && _animate) _controller.forward();
      },
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!PortalVisualFocusScope.dataVisibleOf(context)) {
      return const SizedBox.shrink();
    }
    if (widget.visible && _animate) {
      ref.listen(portalPowerPhaseProvider, (_, _) => _pulse());
      ref.listen(
        patchClashConfigProvider.select((s) => s.mode),
        (_, _) => _pulse(),
      );
    }
    return AnimatedBuilder(
      animation: _controller,
      builder: (_, child) => !widget.visible && _controller.isDismissed
          ? const SizedBox.shrink()
          : child!,
      child: IgnorePointer(
        ignoring: !widget.visible,
        child: ExcludeFocus(
          excluding: !widget.visible,
          child: ExcludeSemantics(
            excluding: !widget.visible,
            child: _FloatingPortalToggle(progress: _progress),
          ),
        ),
      ),
    );
  }
}

class _FloatingPortalToggle extends ConsumerWidget {
  const _FloatingPortalToggle({required this.progress});

  final Animation<double> progress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = context.appLocalizations;
    final running = ref.watch(isStartProvider);
    final phase = ref.watch(portalPowerPhaseProvider);
    String? clock;
    final String status;
    if (phase == PortalPowerPhase.connected) {
      // Leave both counters and full precision available to screen readers.
      final time = getTimeText(ref.watch(runTimeProvider));
      // Never truncate seconds: HH:MM would look frozen for the first minute.
      clock = time.startsWith('00:')
          ? time.substring(3)
          : time.startsWith('0')
          ? time.substring(1)
          : time;
      final total = ref.watch(totalTrafficProvider);
      status =
          '${strings.inPortal}, $time, '
          '${strings.download} ${total.down.traffic.show}, '
          '${strings.upload} ${total.up.traffic.show}';
    } else {
      status = switch (phase) {
        PortalPowerPhase.starting => strings.connecting,
        PortalPowerPhase.stopping => strings.portalDisconnecting,
        PortalPowerPhase.failed => strings.portalNotResponding,
        PortalPowerPhase.suspended => strings.suspended,
        _ => strings.portalOff,
      };
    }
    return TextButton(
      key: const ValueKey('portal-scroll-toggle'),
      onPressed: () => _togglePortal(ref),
      style: TextButton.styleFrom(
        padding: EdgeInsets.zero,
        shape: AppShape.circle,
        minimumSize: const Size.square(_scrollToggleHeight),
        fixedSize: const Size.square(_scrollToggleHeight),
        visualDensity: VisualDensity.standard,
        backgroundColor: Colors.transparent,
      ),
      child: Semantics(
        label: running ? strings.closePortal : strings.openPortal,
        value: status,
        excludeSemantics: true,
        child: LiquidGlassFade(
          opacity: progress,
          child: ScaleTransition(
            scale: progress.drive(Tween(begin: .8, end: 1.0)),
            child: RepaintBoundary(
              key: const ValueKey('portal-scroll-symbol'),
              child: _MiniPortal(phase: phase, clock: clock),
            ),
          ),
        ),
      ),
    );
  }
}

/// The hit target is square, but only the gateway itself has a surface.
class _MiniPortal extends StatelessWidget {
  const _MiniPortal({required this.phase, required this.clock});

  final PortalPowerPhase phase;
  final String? clock;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final accent = switch (phase) {
      PortalPowerPhase.off => const Color(0xFFFF7889),
      PortalPowerPhase.failed => colors.error,
      PortalPowerPhase.connected => colors.primary,
      PortalPowerPhase.starting || PortalPowerPhase.stopping => colors.tertiary,
      _ => colors.onSurfaceVariant,
    };
    final transition = (phase == PortalPowerPhase.starting ||
        phase == PortalPowerPhase.stopping) && PortalVisualFocusScope.isActiveOf(context);
    // A floating control follows the dock tier, even while the portal is off.
    final glass = LiquidGlassScope.dockOf(context);
    final shadows = [
      const BoxShadow(color: Colors.black38, blurRadius: 8, offset: Offset(0, 3)),
      if (clock != null)
        BoxShadow(color: accent.withValues(alpha: .32), blurRadius: 12),
    ];
    final disc = DecoratedBox(
      key: const ValueKey('portal-power-disc'),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: glass
            ? Colors.transparent
            : phase == PortalPowerPhase.off
                ? const Color(0xFF171329)
                : colors.surfaceContainerHigh,
        border: Border.all(color: accent.withValues(alpha: .65), width: 1.5),
        boxShadow: glass ? null : shadows,
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (transition)
            Positioned.fill(
              child: CommonCircleLoading(
                key: ValueKey(phase),
                size: _scrollToggleHeight,
                color: accent,
              ),
            ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              GlyphIcon(
                switch (phase) {
                  PortalPowerPhase.failed => AppGlyphs.warning,
                  PortalPowerPhase.suspended => AppGlyphs.wifiOff,
                  _ => AppGlyphs.power,
                },
                size: clock == null ? 24 : 18,
                color: accent,
              ),
              if (clock case final time?)
                SizedBox(
                  width: 34,
                  height: 12,
                  child: FittedBox(
                    child: Text(time, style: AppTextStyle.footnote
                        .of(context, emphasized: true)
                        .copyWith(color: colors.onSurface,
                            fontFeatures: const [FontFeature.tabularFigures()])),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
    return SizedBox.square(
      dimension: _scrollToggleHeight,
      child: glass
          ? LiquidGlass(
              style: LiquidGlassStyle.regular(colors),
              shadows: shadows,
              child: disc,
            )
          : disc,
    );
  }
}

class _EmptyHero extends StatefulWidget {
  const _EmptyHero();

  @override
  State<_EmptyHero> createState() => _EmptyHeroState();
}

class _EmptyHeroState extends State<_EmptyHero> {
  bool _expanded = false;
  double? _restingHeight;

  @override
  Widget build(BuildContext context) {
    // Pin the centred form while the panel unfolds below it. Recentring
    // the whole stack each frame would move the button under the finger.
    return LayoutBuilder(builder: (context, viewport) {
      final height = _restingHeight;
      final inset = height == null
          ? 0.0
          : ((viewport.minHeight - height) / 2).clamp(0.0, viewport.minHeight);
      return Align(
        alignment: height == null ? Alignment.center : Alignment.topCenter,
        child: Padding(
          padding: EdgeInsets.only(top: inset),
          child: Builder(builder: _content),
        ),
      );
    });
  }

  Widget _content(BuildContext context) {
    // Keep the original centred welcome stack. On a TV the open invitation
    // is the input method; elsewhere QR is an opt-in beside paste and file.
    final strings = context.appLocalizations;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final side = (constraints.maxWidth * 0.62).clamp(150.0, 300.0);
            final space = PortalSpaceScope.of(context);
            return Center(
              child: PortalGatewayCore(
                isStart: false,
                suspended: false,
                runTime: null,
                size: side,
                wallInset: (MediaQuery.sizeOf(context).width - side) / 2,
                spaceHeight: space ? side : null,
              ),
            );
          },
        ),
        const SizedBox(height: 18),
        Text(
          appName,
          textAlign: TextAlign.center,
          style: AppTextStyle.title2.of(context, emphasized: true),
        ),
        const SizedBox(height: 24),
        AddProfileForm(
          qrButton: system.isTV
              ? null
              : Semantics(
                  expanded: _expanded,
                  child: IconButton.filledTonal(
                    key: const Key('receive-qr-toggle'),
                    tooltip: strings.qrcode,
                    isSelected: _expanded,
                    onPressed: () {
                      final reduced = MediaQuery.disableAnimationsOf(context);
                      setState(() {
                        _restingHeight ??= context.size?.height;
                        _expanded = !_expanded;
                        if (!_expanded && reduced) _restingHeight = null;
                      });
                    },
                    icon: const GlyphIcon(AppGlyphs.qrCode, fill: 1),
                  ),
                ),
        ),
        SubscriptionReceiver(
          expanded: system.isTV || _expanded,
          qrSize: 144,
          onEnd: () {
            if (!_expanded && _restingHeight != null) {
              setState(() => _restingHeight = null);
            }
          },
        ),
        const SizedBox(height: 40),
        const _GetSubscriptionLink(),
      ],
    );
  }
}

/// The quiet way to get a subscription, under the form.
///
/// It is deliberately small and low-contrast: the screen's job is to take the link a person
/// already has, and only to mention where one comes from.
class _GetSubscriptionLink extends StatelessWidget {
  const _GetSubscriptionLink();

  static const _siteUrl = 'https://web.portal-connect.io';
  static const _botUrl = 'https://t.me/portalconnect_bot';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: TextButton(
              onPressed: () => unawaited(
                launchUrl(Uri.parse(_siteUrl), mode: LaunchMode.externalApplication),
              ),
              style: TextButton.styleFrom(
                foregroundColor: theme.colorScheme.onSurfaceVariant,
                minimumSize: Size.zero,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                context.appLocalizations.getSubscriptionHere,
                textAlign: TextAlign.center,
                style: AppTextStyle.footnote.of(context).copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  decoration: TextDecoration.underline,
                  decorationColor: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: context.appLocalizations.aboutSubscribe,
            onPressed: () => unawaited(
              launchUrl(Uri.parse(_botUrl), mode: LaunchMode.externalApplication),
            ),
            icon: const GlyphIcon(AppGlyphs.send),
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ],
      ),
    );
  }
}

/// When the portal was switched off, in wall-clock milliseconds. Top-level because the
/// closing iris outlives the widget that started it.
final ValueNotifier<int?> portalClosedAtMs = ValueNotifier<int?>(null);

/// When the portal was switched on. The ignition runs from the press, not from the
/// moment the engine reports a tunnel — the picture leads, the task follows.
final ValueNotifier<int?> portalOpenedAtMs = ValueNotifier<int?>(null);

/// The active working screen's scroll, also used to reveal controls during the tour.
/// Until that screen mounts (a tour can be opened from Settings), this has no
/// clients. The screen replaces it with a sheet-aware, route-local controller.
ScrollController heroScroll = detachedScrollController();

void _togglePortal(WidgetRef ref, {bool held = false}) {
  final running = ref.read(isStartProvider);
  final now = DateTime.now().millisecondsSinceEpoch;
  if (running) {
    unawaited(AppHaptics.closed());
    portalClosedAtMs.value = now;
  } else {
    unawaited(AppHaptics.opened());
    portalOpenedAtMs.value = now;
    if (!held) TutorialBus.fire(TutorialEvent.started);
  }
  ref.read(commonActionProvider.notifier).toggleRunning();
}

class _ConnectButton extends ConsumerStatefulWidget {
  const _ConnectButton({
    super.key,
    required this.focusNode,
    required this.gateWidth,
  });

  final FocusNode focusNode;
  final double gateWidth;

  @override
  ConsumerState<_ConnectButton> createState() => _ConnectButtonState();
}

class _ConnectButtonState extends ConsumerState<_ConnectButton> {
  bool _hasSnapshot = false;
  bool _isStart = false;
  bool _suspended = false;
  int? _runTime;
  PortalLive _live = (connections: 0, down: 0, up: 0);
  Traffic _sessionTraffic = const Traffic();
  Widget? _mark;

  /// Only Simple mode shows its connected group's real icon. In Network
  /// mode the centre stays visually empty, while retaining the gateway's
  /// session and live-rate counters (its centre branch owns both).
  Widget? _connectedMark({required bool watch}) {
    final mode = watch
        ? ref.watch(patchClashConfigProvider.select((config) => config.mode))
        : ref.read(patchClashConfigProvider).mode;
    if (mode != Mode.global) return const SizedBox.shrink();
    final groups = watch ? ref.watch(groupsProvider) : ref.read(groupsProvider);
    if (groups.isEmpty) return null;
    final current = watch
        ? ref.watch(
            currentProfileProvider.select(
              (profile) => profile?.currentGroupName,
            ),
          )
        : ref.read(currentProfileProvider)?.currentGroupName;
    final group =
        groups.where((g) => g.name == current).firstOrNull ??
        groups.firstWhere(
          (g) => !isBuiltinOutboundName(g.name),
          orElse: () => groups.first,
        );
    // Only a real icon from the panel: a monogram letter inside the portal reads as a
    // stray glyph, not as a server.
    if (group.icon.isEmpty) return null;
    return SizedBox.square(
      dimension: 56,
      child: CommonTargetIcon(
        src: group.icon,
        fallback: const SizedBox.shrink(),
      ),
    );
  }

  /// Captures everything the button paints. While the gate is open the
  /// providers are watched; while it is closed the last active snapshot is
  /// reused, so hidden traffic cannot rebuild the button. A widget mounted
  /// already hidden takes one read-only snapshot so its first paint matches
  /// the current data.
  void _captureSnapshot({required bool watch}) {
    final isStart = watch
        ? ref.watch(isStartProvider)
        : ref.read(isStartProvider);
    final suspend = watch
        ? ref.watch(suspendProvider)
        : ref.read(suspendProvider);
    _isStart = isStart;
    _suspended = isStart && suspend;
    _runTime = watch ? ref.watch(runTimeProvider) : ref.read(runTimeProvider);
    _live = watch
        ? ref.watch(portalLiveProvider)
        : ref.read(portalLiveProvider);
    _sessionTraffic = watch
        ? ref.watch(totalTrafficProvider)
        : ref.read(totalTrafficProvider);
    _mark = _connectedMark(watch: watch);
    _hasSnapshot = true;
  }

  @override
  Widget build(BuildContext context) {
    assert(() {
      portalHeroProbe.connectBuilds++;
      return true;
    }());
    // Keep the animation-eligibility dependency registered; data visibility
    // is separate so reduced motion still follows fresh rates/session bytes.
    PortalVisualFocusScope.isActiveOf(context);
    final active = PortalVisualFocusScope.dataVisibleOf(context);
    if (active) {
      _captureSnapshot(watch: true);
    } else if (!_hasSnapshot) {
      _captureSnapshot(watch: false);
    }
    final appLocalizations = context.appLocalizations;
    final isStart = _isStart;
    final suspended = _suspended;
    final runTime = _runTime;
    final live = _live;
    final rate = (live.up + live.down).toDouble();
    // The session's transferred bytes, straight from the core's own total
    // counters: they reset with every stop and every new session, and the
    // existing one-second runtime ticker refreshes them — no new timer.
    final sessionTraffic = _sessionTraffic;
    final sessionText =
        '↓ ${sessionTraffic.down.traffic.show}'
        ' · ↑ ${sessionTraffic.up.traffic.show}';
    final label = suspended
        ? appLocalizations.suspended
        : isStart
        ? appLocalizations.closePortal
        : appLocalizations.openPortal;
    final space = PortalSpaceScope.of(context);
    final shape = !space
        ? const CircleBorder()
        : AppShape.all(3);
    final gateway = PortalGatewayCore(
      size: widget.gateWidth,
      spaceHeight: space ? _gatewaySide : null,
      isStart: isStart,
      closedAtMs: portalClosedAtMs.value,
      openedAtMs: portalOpenedAtMs.value,
      suspended: suspended,
      runTime: runTime,
      topText: sessionText,
      center: space && PortalStage.hasLandmark(context)
          ? const SizedBox(height: 56)
          : _mark,
      connections: live.connections,
      rateText: live.connections == 0
          ? null
          : context.appLocalizations.speedKilobytes(
              (rate / 1024).toStringAsFixed(0),
            ),
    );
    final button = Tooltip(
      message: label,
      child: Semantics(
        button: true,
        label: label,
        child: RisingHold(
          enabled: system.isAndroid,
          onHeld: () => _togglePortal(ref, held: true),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              mouseCursor: clickableCursor,
              focusNode: widget.focusNode,
              customBorder: shape,
              onTap: () => _togglePortal(ref),
              child: space
                  ? SizedBox.square(
                      dimension: _gatewaySide,
                      child: Center(child: RepaintBoundary(child: gateway)),
                    )
                  : gateway,
            ),
          ),
        ),
      ),
    );
    final timer = Text(
      getTimeText(runTime),
      style: AppTextStyle.headline
          .of(context, emphasized: true)
          .copyWith(
            color: isStart ? Colors.white : const Color(0xFFADB4BD),
            shadows: space ? PortalPalette.readoutShadows : null,
          ),
    );
    return FocusRing(
      shape: shape,
      standsOff: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          button,
          const SizedBox(height: 10),
          // Fit oversized type within the fixed circuit without moving
          // the subscription card below it.
          if (space)
            Flexible(
              child: FittedBox(fit: BoxFit.scaleDown, child: timer),
            )
          else
            timer,
        ],
      ),
    );
  }
}

/// The connections shortcut and its double-tap badge are independent of DIRECT.
class _DirectHubButton extends ConsumerStatefulWidget {
  const _DirectHubButton({
    required this.connectionsKey,
    required this.onPressed,
    required this.onDoubleTap,
  });

  final GlobalKey connectionsKey;
  final VoidCallback onPressed;
  final VoidCallback onDoubleTap;

  @override
  ConsumerState<_DirectHubButton> createState() => _DirectHubButtonState();
}

class _DirectHubButtonState extends ConsumerState<_DirectHubButton> {
  bool _hasSnapshot = false;
  bool _badgeVisible = false;
  int _requestCount = 0;

  /// Badge state freezes with the dashboard's visual gate.
  void _captureSnapshot({required bool watch}) {
    if (watch) {
      _badgeVisible = ref.watch(portalConnectionsBadgeProvider);
      _requestCount = ref.watch(requestsProvider).list.length;
    } else {
      _badgeVisible = ref.read(portalConnectionsBadgeProvider);
      _requestCount = ref.read(requestsProvider).list.length;
    }
    _hasSnapshot = true;
  }

  @override
  Widget build(BuildContext context) {
    assert(() {
      portalHeroProbe.hubBuilds++;
      return true;
    }());
    PortalVisualFocusScope.isActiveOf(context);
    final active = PortalVisualFocusScope.dataVisibleOf(context);
    if (active) {
      _captureSnapshot(watch: true);
    } else if (!_hasSnapshot) {
      _captureSnapshot(watch: false);
    }
    final appLocalizations = context.appLocalizations;
    final space = PortalSpaceScope.of(context);
    return GestureDetector(
      onDoubleTap: widget.onDoubleTap,
      child: IconButton(
        key: widget.connectionsKey,
        tooltip: appLocalizations.connections,
        onPressed: widget.onPressed,
        icon: Badge(
          backgroundColor: space
              ? PortalPalette.dashboard.primary
              : const Color(0xFF00F5A0),
          textColor: space ? PortalPalette.page : const Color(0xFF07110C),
          isLabelVisible: _badgeVisible,
          label: Text('$_requestCount'),
          child: GlyphIcon(
            AppGlyphs.connections,
            size: 22,
            color: space ? Colors.white : null,
          ),
        ),
      ),
    );
  }
}

/// Temporary on-dashboard frame-rate switch for the Space scene (60/48/30/24).
class _SpaceFpsOnDashboard extends StatelessWidget {
  const _SpaceFpsOnDashboard();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int?>(
      valueListenable: portalSpaceFpsOverride,
      builder: (context, value, child) => FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            for (final fps in const <int?>[null, 60, 48, 30, 24])
              ChoiceChip(
                label: Text(fps == null ? 'Auto' : '$fps'),
                selected: value == fps,
                showCheckmark: false,
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                onSelected: (_) => portalSpaceFpsOverride.value = fps,
              ),
          ],
        ),
      ),
    );
  }
}
