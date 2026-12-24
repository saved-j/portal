import 'dart:async';

import 'package:url_launcher/url_launcher.dart';

import 'package:collection/collection.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/service_probe.dart' show routedOutbound;
import 'package:fl_clash/enum/enum.dart' show Mode, PageLabel;
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/outbound_ip.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/add.dart';
import 'package:fl_clash/views/access.dart';
import 'package:fl_clash/views/tutorial/portal_tutorial.dart';
import 'package:fl_clash/views/tutorial/tutorial_bus.dart';
import 'package:fl_clash/views/profiles/profiles.dart';
import 'package:fl_clash/views/tools.dart';
import 'package:fl_clash/views/navigation.dart';
import 'package:fl_clash/views/connection/connection_feeds.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'portal_controls.dart';
import 'portal_gateway.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:fl_clash/common/outbound.dart';
import 'package:fl_clash/ui/haptics.dart';

const heroMaxWidth = 520.0;

const _gap = 12.0;

/// The hero home page: the service's logo and name over the plan, the
/// server and one connect button, the way the fork drew it.
/// True while the tour is up: the working screen does not scroll under it.
///
/// The tour measures its target every frame, so a frame cannot lag behind a scroll — but a page the
/// owner scrolls by accident still moves the control out from under the card he is reading. With
/// the list frozen, nothing moves unless the tour moves it.
final tourScrollLocked = ValueNotifier<bool>(false);

class HeroDashboard extends ConsumerStatefulWidget {
  const HeroDashboard({super.key});

  @override
  ConsumerState<HeroDashboard> createState() => _HeroDashboardState();
}

class _HeroDashboardState extends ConsumerState<HeroDashboard> {
  late final OutboundIpProbe _probe;

  /// Guards against the tour being pushed twice when the profile list and the first frame
  /// both qualify in the same launch.
  bool _tourRequested = false;

  /// Profiles whose broken-subscription recovery already ran this session.
  final Set<int> _recoveredBroken = {};

  @override
  void initState() {
    super.initState();
    _probe = ref.read(outboundIpProbeProvider.notifier)..watch(routedOutbound);
    // The lock changes what the list does, so the page has to be built again when the tour opens
    // or closes: a physics argument is read at build time and nowhere else.
    tourScrollLocked.addListener(_onLockChanged);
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
    // A desktop never opens the first-run tour on its own; it stays manual in Settings.
    if (!system.isMobile) return;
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

  /// A subscription whose engine file reads as corrupt is updated once; a failed update
  /// removes the profile, which drops the owner on the add-subscription screen.
  void _recoverBrokenProfile() {
    final profile = ref.read(currentProfileProvider);
    if (profile == null || !_recoveredBroken.add(profile.id)) return;
    unawaited(() async {
      try {
        await ref.read(profilesActionProvider.notifier).updateProfile(profile);
      } catch (_) {
        await ref
            .read(profilesActionProvider.notifier)
            .deleteProfile(profile.id);
      }
    }());
  }

  void _onLockChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    tourScrollLocked.removeListener(_onLockChanged);
    _probe.unwatch(routedOutbound);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The profile list can arrive after the first frame (import after install): listen for it
    // so the tour still starts when the first profile lands.
    ref.listen(profilesProvider, (_, _) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _maybeShowTutorial();
      });
    });
    // The engine's document is parsed after the profile lands: on the very first frame it is not
    // ready yet and the tour would be turned away. When it becomes available, try again.
    ref.listen(
      portalAvailabilityProvider.select((state) => state.engine.available),
      (_, _) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _maybeShowTutorial();
        });
      },
    );
    // The walk belongs to the network mode: a first run that began in the simple portal starts
    // it the moment the owner switches to the network, instead of having been turned away once
    // and never offered again.
    ref.listen(
      patchClashConfigProvider.select((config) => config.mode),
      (_, _) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _maybeShowTutorial();
        });
      },
    );
    // A subscription whose engine file reads as corrupt (a half-written download, or a panel
    // that answered an error page) is not shown a dead switch: it is updated once, and if the
    // update fails the profile is removed — which drops the owner on the add-subscription screen.
    ref.listen(engineFormatStatusProvider, (previous, next) {
      if (next.value?.status != EngineFormatStatus.parseFailed) return;
      _recoverBrokenProfile();
    });
    return _buildBody(context);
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
      16,
      MediaQuery.paddingOf(context).top + 8,
      16,
      16 + context.bottomInset,
    );
    if (profile == null) {
      return Padding(
        padding: padding,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: heroMaxWidth),
            child: const _EmptyHero(),
          ),
        ),
      );
    }
    final headers = profile.headers;
    final header = Stack(
      alignment: Alignment.center,
      children: [
        // The name is centred on the screen itself, not on the space the
        // buttons leave: two entry points on the left and up to two on the
        // right made it drift every time one of them appeared or went away.
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 112),
          child: Consumer(
            // The working screen says the same two facts the list does:
            // name, then traffic, then expiry, in one column.
            builder: (context, ref, _) {
              // Only the name lives in the header. Traffic, expiry and the
              // state mark belong to the subscription card, which is where a
              // person looks for them.
              return EmojiText(
                headers.displayName ?? headers.serviceName ?? 'portal-connect',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyle.title3.of(context, emphasized: true),
              );
            },
          ),
        ),
        Row(
          children: [
            SizedBox(
              width: 96,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: context.appLocalizations.tools,
                    // Desktop shortcuts reuse their tab; phones keep route history.

                    onPressed: () => openRootDestination(
                      context,
                      ref,
                      PageLabel.tools,
                      (_) => const ToolsView(),
                    ),
                    icon: const GlyphIcon(AppGlyphs.settings, size: 22),
                  ),
                  IconButton(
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
                    icon: const GlyphIcon(AppGlyphs.appsList, size: 22),
                  ),
                ],
              ),
            ),
            const Spacer(),
            // The connections list is the engine's answer, and in the simple
            // portal no engine runs: the page could only ever be empty. The
            // button exists exactly where its data exists — in the network.
            if (ref.watch(patchClashConfigProvider.select((s) => s.mode)) !=
                Mode.global)
              GestureDetector(
                onDoubleTap: () =>
                    ref.read(portalConnectionsBadgeProvider.notifier).toggle(),
                child: IconButton(
                  tooltip: context.appLocalizations.connections,
                  // The connections page is not in the phone navigation any
                  // more, so switching the page index did nothing: push it.
                  onPressed: () => openRootDestination(
                    context,
                    ref,
                    PageLabel.connections,
                    (_) => const ConnectionFeedsView(),
                  ),
                  icon: Badge(
                    // Fixed colours: the hero is dark in both themes, so a
                    // theme-derived label turned black-on-black on white.
                    backgroundColor: const Color(0xFF00F5A0),
                    textColor: const Color(0xFF07110C),
                    isLabelVisible: ref.watch(portalConnectionsBadgeProvider),
                    label: Text('${ref.watch(requestsProvider).list.length}'),
                    child: const GlyphIcon(AppGlyphs.connections, size: 22),
                  ),
                ),
              ),
            GestureDetector(
              onDoubleTap: () =>
                  ref.read(portalProfilesBadgeProvider.notifier).toggle(),
              child: IconButton(
                tooltip: context.appLocalizations.profiles,
                onPressed: () => openRootDestination(
                  context,
                  ref,
                  PageLabel.profiles,
                  (_) => const ProfilesView(),
                ),
                icon: Badge(
                  backgroundColor: const Color(0xFF00F5A0),
                  textColor: const Color(0xFF07110C),
                  isLabelVisible: ref.watch(portalProfilesBadgeProvider),
                  label: Text('${ref.watch(profilesProvider).length}'),
                  child: const GlyphIcon(AppGlyphs.profiles, size: 22),
                ),
              ),
            ),
          ],
        ),
      ],
    );
    final controls = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ConnectButton(key: tutorialKeys[TutorialTarget.start]),
        const SizedBox(height: 12),
        PortalPlanCard(key: portalPlanCardKey),
        const SizedBox(height: _gap),
        const PortalModeSwitch(),
      ],
    );
    final physics = tourScrollLocked.value
        ? const NeverScrollableScrollPhysics()
        : const AlwaysScrollableScrollPhysics();
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide =
            getProfilesColumns(
              constraints.maxWidth - padding.horizontal,
              spacing: 16,
              minItemWidth: 320,
            ) >
            1;
        final servers = PortalServerList(
          key: tutorialKeys[TutorialTarget.autoPingColumn],
          showFilterStrip: !wide,
        );
        if (wide) {
          // The connection, plan, mode and horizontal filter tiles remain fixed.
          // Only server rows have a vertical scroll position.
          return Padding(
            padding: padding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                header,
                const SizedBox(height: 8),
                controls,
                const SizedBox(height: 4),
                const PortalFilterStrip(),
                Expanded(
                  child: SingleChildScrollView(
                    controller: heroScroll,
                    physics: physics,
                    child: servers,
                  ),
                ),
              ],
            ),
          );
        }
        // The narrow layout still scrolls as one page, but it must fill the window
        // instead of sticking to the phone-sized 520 px cap until the wide breakpoint.
        return SingleChildScrollView(
          controller: heroScroll,
          physics: physics,
          padding: padding.copyWith(bottom: _gap),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              header,
              const SizedBox(height: 8),
              controls,
              const SizedBox(height: 4),
              servers,
            ],
          ),
        );
      },
    );
  }
}

class _EmptyHero extends StatelessWidget {
  const _EmptyHero();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The same portal the working screen draws, in its closed state: the start screen
        // is the product's face, not a stretched logo strip.
        LayoutBuilder(
          builder: (context, constraints) {
            final side = (constraints.maxWidth * 0.62).clamp(150.0, 300.0);
            return Center(
              child: PortalGatewayCore(
                isStart: false,
                suspended: false,
                runTime: null,
                size: side,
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
        // No "Add profile" gate: the field, the paste key, the file picker, the scanner and
        // its Add button are on the screen from the first launch.
        const AddProfileForm(),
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

  static const _botUrl = 'https://t.me/portalconnect_bot';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: TextButton(
        onPressed: () => unawaited(
          launchUrl(Uri.parse(_botUrl), mode: LaunchMode.externalApplication),
        ),
        style: TextButton.styleFrom(
          foregroundColor: theme.colorScheme.onSurfaceVariant,
          minimumSize: Size.zero,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        child: Text(
          context.appLocalizations.getSubscriptionHere,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            decoration: TextDecoration.underline,
            decorationColor: theme.colorScheme.onSurfaceVariant,
          ),
        ),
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

/// The working screen's own scroll, so the tour can show the owner what is further down.
final heroScroll = ScrollController();

class _ConnectButton extends ConsumerWidget {
  const _ConnectButton({super.key});

  /// The press answers with its own rhythm: opening is a heavier double beat, closing a
  /// softer pair — the hand should feel which way the portal is going.
  void _portalHaptics({required bool starting}) {
    // One rhythm per direction: opening swells like a door giving way, closing is the three short
    // knocks of a latch — the hand knows which way the portal went before the screen says it.
    if (starting) {
      unawaited(AppHaptics.opened());
    } else {
      unawaited(AppHaptics.closed());
    }
  }

  /// The mark of whatever is carrying traffic right now: the group's own icon when
  /// the panel ships one, its monogram otherwise.
  Widget? _connectedMark(WidgetRef ref) {
    final groups = ref.watch(groupsProvider);
    if (groups.isEmpty) return null;
    final current = ref.watch(
      currentProfileProvider.select((profile) => profile?.currentGroupName),
    );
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final isStart = ref.watch(isStartProvider);
    final suspended = isStart && ref.watch(suspendProvider);
    final runTime = ref.watch(runTimeProvider);
    // Live traffic sets how busy the portal looks: 2 MB/s and above is a full flow.
    final live = ref.watch(portalLiveProvider);
    final rate = (live.up + live.down).toDouble();
    // No connections, no motion: the animation is the wire, not a loop.
    final intensity = live.connections == 0
        ? 0.0
        : (rate / (2 * 1024 * 1024)).clamp(0.08, 1.0);
    final label = suspended
        ? appLocalizations.suspended
        : isStart
        ? appLocalizations.closePortal
        : appLocalizations.openPortal;
    void toggle() => ref.read(commonActionProvider.notifier).toggleRunning();
    // The portal is the one control a remote must never lose: it wears a ring while focused.
    return FocusRing(
      shape: const CircleBorder(),
      standsOff: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Tooltip(
            message: label,
            child: Semantics(
              button: true,
              label: label,
              child: RisingHold(
                enabled: system.isAndroid,
                onHeld: () {
                  _portalHaptics(starting: !isStart);
                  if (isStart) {
                    portalClosedAtMs.value =
                        DateTime.now().millisecondsSinceEpoch;
                  } else {
                    portalOpenedAtMs.value =
                        DateTime.now().millisecondsSinceEpoch;
                  }
                  toggle();
                },
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () {
                      _portalHaptics(starting: !isStart);
                      if (isStart) {
                        portalClosedAtMs.value =
                            DateTime.now().millisecondsSinceEpoch;
                      } else {
                        portalOpenedAtMs.value =
                            DateTime.now().millisecondsSinceEpoch;
                        TutorialBus.fire(TutorialEvent.started);
                      }
                      toggle();
                    },
                    child: PortalGatewayCore(
                      isStart: isStart,
                      closedAtMs: portalClosedAtMs.value,
                      openedAtMs: portalOpenedAtMs.value,
                      suspended: suspended,
                      runTime: runTime,
                      center: _connectedMark(ref),
                      intensity: intensity,
                      connections: live.connections,
                      rateText: live.connections == 0
                          ? null
                          : context.appLocalizations.speedKilobytes(
                              (rate / 1024).toStringAsFixed(0),
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            label,
            style: AppTextStyle.headline.of(context, emphasized: true),
          ),
        ],
      ),
    );
  }
}
