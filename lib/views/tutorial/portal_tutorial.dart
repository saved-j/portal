import 'dart:async';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport, RenderSliver, MatrixUtils;

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/outbound.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/portal_selection.dart' show portalFallbackFor;
import 'package:fl_clash/enum/enum.dart' show Mode, GroupName, PageLabel;
import 'package:fl_clash/views/dashboard/hero.dart';
import 'package:fl_clash/views/dashboard/portal_controls.dart'
    show
        portalAvailabilityProvider,
        portalBypassProvider,
        portalPendingProvider;
import 'package:fl_clash/views/access.dart';
import 'package:fl_clash/views/navigation.dart';
import 'package:fl_clash/providers/portal_window_visual.dart';

import 'tutorial_bus.dart';
import 'quick_settings_guide.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/haptics.dart';
import 'package:fl_clash/ui/metrics.dart' show pageToolbarHeight;
import 'package:fl_clash/ui/segmented_control.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/ui/typography.dart';
import 'package:fl_clash/ui/shape.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What the first-run tour can point at.
///
/// The keys live here, not in the dashboard: a widget attaches its own key, so the tour can
/// find it wherever the layout put it — one column on a phone, two on a wide window — without
/// the dashboard knowing that a tour exists.
enum TutorialTarget { modeSwitch, globe, chip, chipStrip, start, autoPing, autoPingColumn, accessControl }

final tutorialKeys = {
  TutorialTarget.modeSwitch: GlobalKey(debugLabel: 'tutorial-mode-switch'),
  TutorialTarget.globe: GlobalKey(debugLabel: 'tutorial-globe'),
  TutorialTarget.chip: GlobalKey(debugLabel: 'tutorial-chip'),
  TutorialTarget.chipStrip: GlobalKey(debugLabel: 'tutorial-chip-strip'),
  TutorialTarget.start: GlobalKey(debugLabel: 'tutorial-start'),
  TutorialTarget.autoPing: GlobalKey(debugLabel: 'tutorial-autoping'),
  TutorialTarget.autoPingColumn: GlobalKey(debugLabel: 'tutorial-autoping-column'),
  TutorialTarget.accessControl: GlobalKey(debugLabel: 'tutorial-access-control'),
};

/// Safe live RenderBox lookup for a tutorial target key.
///
/// During a rebuild/reparent the key's currentContext can point at an inactive
/// element for a frame; asking it for a render object throws in debug mode.
/// Treating that frame as "not measured yet" keeps the tour from crashing and
/// lets the next bounded check measure the active widget.
RenderBox? _tutorialRenderBox(GlobalKey? key) {
  final context = key?.currentContext;
  if (context == null) return null;
  RenderObject? box;
  try {
    box = context.findRenderObject();
  } catch (_) {
    return null;
  }
  if (box is! RenderBox || !box.hasSize || !box.attached) return null;
  return box;
}

/// True while the tap/hold page is up.
///
/// The tile reads this so its first tap on that page only selects the filter; the card then
/// names the gesture that changes the filter the owner just picked. Outside this page, and
/// outside the tour, a tap is the enable it has always been.
final tutorialTileLesson = ValueNotifier<bool>(false);

/// Key on the spotlight mask so tests can find the dim/cutout layer.
const tutorialSpotlightKey = Key('tutorial-spotlight');
const tutorialCloseKey = Key('tutorial-close');
const tutorialScreenHintKey = Key('tutorial-screen-hint');

/// The tile selected on the tap/hold page, and whether its filter was on when it was picked.
///
/// The card follows this: a filter that was already on is taught the hold, one that was off
/// the tap. The value is cleared when the page opens or closes, so a later tour starts from zero.
final tutorialTilePicked = ValueNotifier<({String name, bool on})?>(null);

/// One page of the tour.
///
/// The words are not here: a step is a number, and the number is looked up in the app's own
/// translations. A tour written in one language on a phone set to another is a bug the owner
/// has to notice; there is nothing to notice when the strings live where every other string
/// lives.
class TutorialStep {
  const TutorialStep({
    required this.target,
    required this.number,
    this.pictures = const [],
    this.androidOnly = false,
    this.wait = Duration.zero,
    this.done,
    this.opensScreen = false,
    this.needsMode = true,
  });

  final TutorialTarget? target;

  /// 1-based, and the name of the translation pair: `tutorialTitle$number`/`tutorialBody$number`.
  final int number;

  /// Screenshots that show this step where words are not enough.
  final List<String> pictures;

  /// A step that exists on the phone only: a desktop has no notification shade.
  final bool androidOnly;

  /// How long the screen waits before this page appears: the sentence about the numbers is
  /// about numbers that take a few seconds to arrive.
  final Duration wait;

  /// This page opens a screen of its own. The tour steps aside for it instead of drawing a card
  /// the owner cannot act on, and comes back when that screen is closed.
  final bool opensScreen;

  /// This page only makes sense when the engine can run the subscription: the mode switch, the
  /// filter strip and the tile layout are the engine's. A portal-only subscription keeps the
  /// first and the last pages and nothing in between.
  final bool needsMode;

  /// The action that closes this page. The owner performs it on the real control; the page
  /// then says what happened and moves on.
  final TutorialEvent? done;

  String title(AppLocalizations l) => switch (number) {
    1 => l.tutorialTitle1,
    2 => l.tutorialTitle2,
    3 => l.tutorialTitle3,
    4 => l.tutorialTitle4,
    5 => l.tutorialTitle5,
    6 => l.tutorialTitle6,
    7 => l.tutorialTitle7,
    // The shade page teaches the Quick-Settings shade, not another ping lesson:
    // its words are the «tile in the shade» pair, kept under number 9.
    8 => l.tutorialTitle9,
    tutorialExceptionsStep => l.tutorialTitle10,
    _ => l.tutorialTitle8,
  };

  String body(AppLocalizations l) => switch (number) {
    1 => l.tutorialBody1,
    2 => l.tutorialBody2,
    3 => l.tutorialBody3,
    4 => l.tutorialBody4,
    5 => l.tutorialBody5,
    6 => tutorialStage6IsMobile() ? l.tutorialBody6 : l.tutorialBody6Desktop,
    7 => l.tutorialBody7,
    8 => l.tutorialBody9,
    tutorialExceptionsStep => l.tutorialBody10,
    _ => l.tutorialBody8,
  };
}

/// The tour, in the order the owner walks it.
///
/// The same on every platform: one list, one set of words, one order. The one step that cannot
/// happen on a desktop — the quick-settings tile — is marked as such instead of being dropped
/// from the list, so the numbering stays honest.
/// The version of the tour below. Bump it with the steps: `AppSettingProps.tutorialVersion`
/// is compared against it when the app starts.
const tutorialVersion = 69;

/// The page that teaches exceptions on the real Access screen. It sits just
/// before the Android-only Quick Settings page, so a desktop walks it last and
/// an Android owner can still finish on the final tile page without adding it.
const tutorialExceptionsStep = 10;

/// Which stage-6 body a platform reads. Stage 6 is the only step whose words differ
/// between a phone and a desktop: the phone's extra paragraph explains the nearby-devices
/// permission, which a desktop never asks for. Tests swap this to exercise both variants
/// on any host without touching `Platform`.
@visibleForTesting
bool Function() tutorialStage6IsMobile = () => system.isMobile;

const tutorialSteps = <TutorialStep>[
  // Page one is the switch lesson in every fresh walk. The app enters the
  // simulated Simple portal; the owner's own press turns the network on. The
  // card then steps aside so the arriving chips can be explored on that page.
  TutorialStep(
    target: TutorialTarget.modeSwitch,
    number: 1,
    done: TutorialEvent.modeChanged,
  ),
  // A tap brings a filter into the portal; holding it takes it out again: the lesson of
  // tunnelling per service.
  TutorialStep(
    target: TutorialTarget.chip,
    number: 3,
    done: TutorialEvent.chipActivated,
  ),
  // Three double taps cycle the tile layout; the third one moves the page on.
  TutorialStep(
    target: TutorialTarget.chip,
    number: 4,
    done: TutorialEvent.chipDoubleTapped,
  ),
  // Both lessons use the same globe and destination. Hold for tile visibility,
  // tap for routing. Advance only when the user leaves Portals.
  TutorialStep(
    target: TutorialTarget.globe,
    number: 2,
    opensScreen: true,
  ),
  TutorialStep(
    target: TutorialTarget.globe,
    number: 5,
    opensScreen: true,
  ),
  // The page asks for the measurement the button performs, and the list it leaves behind is the
  // lesson: numbers appearing where dashes were.
  TutorialStep(
    target: TutorialTarget.start,
    number: 6,
    done: TutorialEvent.started,
  ),
  // Tap the bolt, practise two row holds, then hold the bolt to see its period menu.
  TutorialStep(
    target: TutorialTarget.autoPing,
    number: 7,
  ),
  // Some apps refuse to work through a tunnel. The arrow points at the Access
  // control button: the card explains Deny and Allow and offers the Russian
  // and Chinese smart-selection regions.
  TutorialStep(
    target: TutorialTarget.accessControl,
    number: tutorialExceptionsStep,
    opensScreen: true,
    needsMode: false,
  ),
  // Adding the portal tile to the quick settings through the pencil on Android.
  // Always last so the walk ends on a finishable page even when the owner does
  // not add the tile.
  TutorialStep(
    target: null,
    number: 8,
    androidOnly: true,
    needsMode: false,
  ),
];

/// The tour pages a platform/subscription can actually teach, in walk order.
List<TutorialStep> tutorialStepsFor({
  required bool isAndroid,
  required bool engineAvailable,
}) => [
  for (final step in tutorialSteps)
    if (!step.androidOnly || isAndroid)
      if (engineAvailable || !step.needsMode) step,
];

/// The index the tour opens on for a stored tutorial state.
///
/// A first run starts at the beginning; an unfinished current-version first
/// run resumes where it stopped. A completed tour has no automatic upgrade
/// page and starts from page one when opened manually.
int tutorialStartStep({
  required bool seen,
  required int version,
  required int step,
  required int visibleSteps,
}) {
  if (visibleSteps <= 0) return 0;
  if (seen) return 0;
  // Through version 65, _next saved the destination's zero-based index. Keep
  // those existing checkpoints on the same page. New checkpoints store the
  // displayed page number (index + 1), including after an interrupted walk.
  if (version == 65) return step.clamp(0, visibleSteps - 1);
  if (version < 66) return 0;
  return (step - 1).clamp(0, visibleSteps - 1);
}

/// Counts the actions that unlock the two practice pages.
class TutorialInteractionGate {
  int _portalInteractions = 0;
  int _serverDelayHolds = 0;
  bool _allServerPingRequested = false;

  bool get stage5Ok => _portalInteractions >= 1;
  bool get stage5AutoAdvance => _portalInteractions >= 7;
  bool get stage7BoltOk => _allServerPingRequested;
  bool get stage7Ok => _serverDelayHolds >= 2;

  void portalInteraction() => _portalInteractions++;
  void serverDelayHeld() => _serverDelayHolds++;
  void allServerPingRequested() => _allServerPingRequested = true;
  void reset() {
    _portalInteractions = 0;
    _serverDelayHolds = 0;
    _allServerPingRequested = false;
  }
}



/// The tour itself: a dimmed screen, a hole over the thing it is talking about, and a card.
///
/// It is drawn over the dashboard rather than inside it, so the layout underneath is the real
/// one — a hole that does not match the button would be worse than no tour.
class PortalTutorial extends ConsumerStatefulWidget {
  const PortalTutorial({
    super.key,
    required this.onDone,
    this.fromStep = 0,
  });

  final VoidCallback onDone;
  final int fromStep;

  @override
  ConsumerState<PortalTutorial> createState() => _PortalTutorialState();
}

class _PortalTutorialState extends ConsumerState<PortalTutorial>
    with WidgetsBindingObserver {
  late int _index;
  final _interactionGate = TutorialInteractionGate();

  /// The page that asked for a gesture has seen it, and now says what happened.
  bool _confirmed = false;

  /// A page that wants the screen to settle first: the sentence about the numbers is about
  /// numbers the core has not produced yet when the previous page closes.
  bool _waiting = false;

  /// How many times the owner has toggled a filter on the tap/hold page. Three toggles, or
  /// the OK, move the page on.
  int _chipToggles = 0;

  /// How many real double taps the owner has given the tile on the appearance page. Three
  /// double taps, and not one, move the page on; a single tap never counts as one.
  int _chipDoubleTaps = 0;

  /// Whether the tile the owner last touched on the tap/hold page is on (tapped) or off
  /// (held). The page's hint follows this: an on tile is "hold to switch off", an off tile
  /// "tap to switch on".
  bool _tileEnabled = false;

  /// How many filters the owner has toggled on the list page. One toggle shows the OK that
  /// closes the page.
  int _filterToggles = 0;

  /// The floating hint drawn over the filter list once it opens.
  OverlayEntry? _filterHint;

  /// The card is out of the way for a moment on purpose: the page wants the screen itself to be
  /// watched — the list arriving, a sheet closing — not the words about it.
  bool _cardHidden = false;

  /// The mask is lifted entirely while the chips arrive: the page is about the list appearing,
  /// and a hole over the switch would leave the arriving strip under the dim.
  bool _noMask = false;

  /// The bolt page has moved its focus onto the server list and freed the scroll, so the owner
  /// can sweep the pings before the last page.
  bool _showingPings = false;
  bool _holdingBolt = false;
  bool _boltMenuOpen = false;
  bool _stepStarted = false;
  bool _sawStepTarget = false;
  bool _stage5Prepared = false;

  /// The switch page has moved its focus onto the chip strip, asking the owner to sweep the
  /// chips left and right.
  bool _showingChips = false;

  /// How many times the owner has swept the chip strip on the first page. Three or four sweeps,
  /// or the OK button, are the two ways past it.
  int _chipScrolls = 0;

  /// The page that asked for a screen has been served: it is not drawn again, not even for the
  /// moment the closing sheet takes to slide away.
  bool _served = false;

  // Depth before this step opened its screen; nested screens must close first.
  int? _screenBase;
  bool _closingScreen = false;

  Timer? _waitTimer;

  /// Closes the sheet this page opened when the owner has done enough inside it.
  NavigatorState? _nav;

  /// The screen this page opened is closed by the owner, not by the tour; the page advances on
  /// the close.

  /// The pages this subscription can teach.
  ///
  /// A subscription that the engine cannot run has no mode switch to teach, no filter strip, no
  /// tile layout — the whole first part of the tour would point at controls that answer with
  /// "unavailable". What is left is what is true either way: where the portal is started, and how
  /// to put its tile in the shade.
  List<TutorialStep> get _steps {
    final mode = ref.watch(
      portalAvailabilityProvider.select((state) => state.engine.available),
    );
    return tutorialStepsFor(
      isAndroid: system.isAndroid,
      engineAvailable: mode,
    );
  }

  /// Track moving targets only while the app is visible and the window is
  /// visible and focused. A mounted background or minimized tour must not
  /// keep waking the Dart isolate for invisible mask updates.
  Timer? _follow;

  /// Whether the native window reports itself visible and focused. Android
  /// publishes nothing and stays active; a minimized or blurred desktop
  /// window closes this gate together with the app lifecycle.
  bool _windowActive = true;

  /// The chosen registered control for each screen spotlight stage. Kept across
  /// frames so scrolling moves the frame with the same real hitbox until it
  /// leaves the visible area, at which point a visible registered control wins.
  final Map<TutorialScreenTarget, GlobalKey> _screenTargetKeys = {};
  bool _screenSpotlightDismissed = false;
  final Map<int, Offset> _spotlightTapStarts = {};
  bool _screenRevealDone = false;
  bool _screenRevealCheckScheduled = false;
  int _screenRevealChecks = 0;
  static const _screenRevealMaxChecks = 60;

  void _refreshSpotlight() {
    setState(() {});
    _filterHint?.markNeedsBuild();
  }

  // Observe taps without joining the gesture arena or consuming real controls.
  void _onScreenPointer(PointerEvent event) {
    if (mounted &&
        !_stepStarted &&
        _steps.isNotEmpty &&
        _screens == 0 &&
        event is PointerDownEvent &&
        (_targetRect(_steps[_index].target)?.contains(event.position) ?? false)) {
      setState(() => _stepStarted = true);
    }
    if (!mounted || _screenSpotlightDismissed || !_served || _screens <= 0 ||
        _steps.isEmpty || _screenSpotlightTargetFor(_steps[_index].number) == null) {
      _spotlightTapStarts.clear();
      return;
    }
    if (event is PointerDownEvent) {
      _spotlightTapStarts[event.pointer] = event.position;
    } else if (event is PointerMoveEvent) {
      final start = _spotlightTapStarts[event.pointer];
      if (start != null && (event.position - start).distance > kTouchSlop) {
        _spotlightTapStarts.remove(event.pointer);
      }
    } else if (event is PointerCancelEvent) {
      _spotlightTapStarts.remove(event.pointer);
    } else if (event is PointerUpEvent &&
        _spotlightTapStarts.remove(event.pointer) != null) {
      _spotlightTapStarts.clear();
      _screenSpotlightDismissed = true;
      _refreshSpotlight();
    }
  }

  /// Whether the Access step's target has been brought on screen and the
  /// lesson may draw its card/arrow. While pending the overlay draws nothing
  /// between scroll frames, so an offscreen target never gets a stray frame.
  bool _accessRevealDone = false;
  bool _accessRevealScrolling = false;
  bool _accessRevealCheckScheduled = false;
  int _accessRevealChecks = 0;
  bool _spotlightSyncScheduled = false;
  static const _accessRevealMaxChecks = 60;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _syncFollowTimer(state);
  }

  void _onSpotlightRegistryChanged() {
    if (!mounted || _spotlightSyncScheduled) return;
    _spotlightSyncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _spotlightSyncScheduled = false;
      if (mounted) _refreshSpotlight();
    });
  }

  void _syncFollowTimer(AppLifecycleState? state) {
    final foreground =
        state == null || isDesktopTargetPlatform || state == AppLifecycleState.resumed;
    if (!foreground || !_windowActive) {
      _follow?.cancel();
      _follow = null;
      return;
    }
    _follow ??= Timer.periodic(const Duration(milliseconds: 16), (_) {
      if (!mounted) return;
      // A screen the tour opened may still carry a spotlight that has to follow a
      // real control on it; once that spotlight is gone too (or the tour is done
      // hiding, `_screens > 0` with nothing left to point at) the card is not
      // drawn, so the frame clock is a no-op cost and stops until the screen closes.
      if (_screens > 0 && _screenSpotlightTargetFor(_steps[_index].number) == null) {
        _follow?.cancel();
        _follow = null;
        return;
      }
      _refreshSpotlight();
    });
  }

  @override
  void initState() {
    super.initState();
    // `fromStep` may point past the pages this subscription can actually teach: the
    // quick-settings step is Android-only, so a desktop `fromStep: 8` has no index 7. Clamp
    // against the filtered list, not the full `tutorialSteps` length, so the page never
    // indexes past the end of the pages that exist.
    _index = _steps.isEmpty
        ? 0
        : widget.fromStep.clamp(0, _steps.length - 1);
    _tourStepNumber = _steps.isEmpty ? null : _steps[_index].number;
    // A screen left open by a previous run must not count against this one: start from the
    // current balance, not from zero, so a stale counter cannot fast-forward an opensScreen page.
    _screens = (tutorialScreenOpened.value - tutorialScreenClosed.value).clamp(0, 9);
    tourScrollLocked.value = true;
    WidgetsBinding.instance.addObserver(this);
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onScreenPointer);
    final visual = ref.read(portalWindowVisualProvider);
    _windowActive = visual.visible && (isDesktopTargetPlatform || visual.focused);
    _syncFollowTimer(WidgetsBinding.instance.lifecycleState);
    TutorialBus.last.addListener(_onAction);
    tutorialTilePicked.addListener(_onTilePicked);
    _syncTileLesson();
    _prepareStage5();
    // A page that opened a screen hides the tour while that screen is up, and brings it back on
    // the way out: a card over a list the owner must read is in the way of the thing it teaches.
    tutorialScreenOpened.addListener(_onScreenChanged);
    tutorialScreenClosed.addListener(_onScreenChanged);
    tutorialSpotlightRegistry.addListener(_onSpotlightRegistryChanged);
    // A subscription with no runnable engine leaves no page to teach; the tour renders nothing
    // instead of indexing past the empty list.
    if (_steps.isNotEmpty) {
      if (_steps[_index].wait == Duration.zero) {
        _waiting = false;
      } else {
        _waitFor(_steps[_index]);
      }
    }
  }

  /// How many screens the tour's own pages have pushed. While it is above zero the tour is not
  /// drawn: the owner is reading the screen the tour told him to open.
  int _screens = 0;

  /// A page that opened a screen is done the moment the owner closes that screen himself: the
  /// tour steps aside while it is up, and the page advances on the way out — never on a timer,
  /// so a page cannot run past the owner.
  void _onScreenChanged() {
    if (!mounted || _steps.isEmpty) return;
    final screens = (tutorialScreenOpened.value - tutorialScreenClosed.value).clamp(0, 9);
    if (screens > _screens) {
      // A screen the tour asked for just opened: hide the tour until the owner closes it.
      final previousScreens = _screens;
      _screens = screens;
      if (_steps[_index].opensScreen && !_served) {
        _stepStarted = true;
        _served = true;
        _screenBase = previousScreens;
        _screenTargetKeys.clear();
        if (_steps[_index].target == TutorialTarget.globe) {
          tutorialPortalsLessonActive.value = true;
        }
        if (_steps[_index].number == 2) {
          tourResetTiles.value++;
          _showFilterHint();
        }
        // The server list is the routing rules in full; its symbols are worth a word before the
        // owner starts tapping servers.
        if (_steps[_index].number == 5) {
          _showServerListHint();
        }
        // The exceptions lesson is taught on the real Access screen itself: its
        // own non-dimming banner carries the copy and the region offers.
        if (_steps[_index].number == tutorialExceptionsStep) {
          tutorialAccessLessonActive.value = true;
        }
      }
      setState(() {});
      return;
    }
    if (screens < _screens) {
      // The owner closed the screen this page opened. The lesson was to see it, so the page is
      // done the moment it closes — the filter list included, whether a filter was toggled or
      // the owner just backed out with the back button.
      _screens = screens;
      if (_steps[_index].number == tutorialExceptionsStep) {
        tutorialAccessLessonActive.value = false;
      }
      if (_steps[_index].opensScreen &&
          _served &&
          screens <= _screenBase!) {
        _next();
        return;
      }
      setState(() {});
      return;
    }
    setState(() => _screens = screens);
  }

  /// Wait for Portals to lay out its filter rows before measuring the switch.
  void _showFilterHint() {
    _removeFilterHint();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !_served ||
          _steps[_index].number != 2 ||
          _closingScreen ||
          _filterHint != null) {
        return;
      }
      final overlay = Overlay.of(context, rootOverlay: true);
      late final OverlayEntry entry;
      entry = OverlayEntry(
        // Keep the mask and hint above both nested and root navigators.
        builder: (_) => Stack(
          fit: StackFit.expand,
          children: [
            _screenSpotlight(TutorialScreenTarget.filterVisibilitySwitch),
            _FilterHint(
              text: context.appLocalizations.tutorialBody2Off,
              ok: _filterToggles >= 1,
              onOk: _closeScreen,
              avoid: _screenHintAvoidRect(),
            ),
          ],
        ),
      );
      _filterHint = entry;
      overlay.insert(entry);
    });
  }

  /// Draws the routing-rules hint over the server list once the network-mode page opens it. The
  /// symbols are explained here so the first visit to the list already has a key to read it.
  void _showServerListHint() {
    _removeFilterHint();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !_served ||
          _steps[_index].number != 5 ||
          _closingScreen ||
          _filterHint != null) {
        return;
      }
      final overlay = Overlay.of(context, rootOverlay: true);
      late final OverlayEntry entry;
      entry = OverlayEntry(
        builder: (_) => Stack(
          fit: StackFit.expand,
          children: [
            _screenSpotlight(TutorialScreenTarget.portalPowerButton),
            _FilterHint(
              text: context.appLocalizations.tutorialServerListHint,
              ok: _interactionGate.stage5Ok || _screenSpotlightDismissed,
              onOk: _closeScreen,
              avoid: _screenHintAvoidRect(),
            ),
          ],
        ),
      );
      _filterHint = entry;
      overlay.insert(entry);
    });
  }

  // Advance only when the route's completion updates the screen counters. Advancing
  // before that notification lets the previous screen's close affect the next step.
  //
  // Both Portals modes use the same exit, whether pushed or a root destination.
  void _closeScreen() {
    if (_closingScreen) return;
    final close = tutorialScreenCloser;
    final nav = _nav;
    if (close == null && (nav == null || !nav.canPop())) return;
    _closingScreen = true;
    _removeFilterHint();
    if (close != null) {
      close();
      return;
    }
    nav!.pop();
  }

  void _removeFilterHint() {
    if (_filterHint != null && _filterHint!.mounted) {
      _filterHint!.remove();
    }
    _filterHint = null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _nav = Navigator.maybeOf(context);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onScreenPointer);
    _spotlightTapStarts.clear();
    tourScrollLocked.value = false;
    _tourStepNumber = null;
    _removeFilterHint();
    TutorialBus.last.removeListener(_onAction);
    tutorialTilePicked.removeListener(_onTilePicked);
    tutorialTileLesson.value = false;
    tutorialTilePicked.value = null;
    tutorialScreenOpened.removeListener(_onScreenChanged);
    tutorialScreenClosed.removeListener(_onScreenChanged);
    tutorialSpotlightRegistry.removeListener(_onSpotlightRegistryChanged);
    tutorialAccessLessonActive.value = false;
    tutorialPortalsLessonActive.value = false;
    _follow?.cancel();
    _waitTimer?.cancel();
    super.dispose();
  }

  /// Scrolls the working screen so the delay column is on it, when the list is longer than the
  /// screen. The mask is measured every frame, so it travels with the rows instead of staying
  /// where they were.
  void _revealNumbers(TutorialStep step) {
    if (step.number != 7) return;
    final scroll = heroScroll;
    if (!scroll.hasClients) return;
    final target = (scroll.offset + scroll.position.viewportDimension * 0.35)
        .clamp(0.0, scroll.position.maxScrollExtent);
    if (target <= scroll.offset + 8) return;
    unawaited(
      scroll.animateTo(
        target,
        duration: const Duration(milliseconds: 480),
        curve: Curves.easeOutCubic,
      ),
    );
  }

  /// The real control a screen lesson frames: stage 4's visibility switches
  /// (internal step 2) and stage 5's power buttons (internal step 5). The
  /// Access lesson (step 10) is deliberately not here: it stays non-dimming.
  TutorialScreenTarget? _screenSpotlightTargetFor(int number) => switch (number) {
    2 => TutorialScreenTarget.filterVisibilitySwitch,
    5 => TutorialScreenTarget.portalPowerButton,
    _ => null,
  };

  /// Reveal the last visibility switch or the first power button once per
  /// lesson. Lazy lists can move their estimated end after a jump, so recheck
  /// after layout; subsequent scrolling stays under the owner's control.
  void _scheduleScreenReveal(TutorialScreenTarget target) {
    if (_screenRevealCheckScheduled) return;
    _screenRevealCheckScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _screenRevealCheckScheduled = false;
      if (!mounted ||
          !_served ||
          _screenSpotlightTargetFor(_steps[_index].number) != target ||
          _screenSpotlightDismissed ||
          _closingScreen) {
        return;
      }
      _screenRevealChecks++;
      for (final key in tutorialSpotlightRegistry.keysOf(
        target,
      )) {
        if (_tutorialRenderBox(key) == null) continue;
        final position = Scrollable.maybeOf(key.currentContext!)?.position;
        if (position == null || !position.hasContentDimensions) continue;
        final toEnd = target == TutorialScreenTarget.filterVisibilitySwitch;
        final distance = toEnd ? position.extentAfter : position.extentBefore;
        if (distance > 0.5 &&
            _screenRevealChecks < _screenRevealMaxChecks) {
          position.jumpTo(
            toEnd ? position.maxScrollExtent : position.minScrollExtent,
          );
          return;
        }
        _screenRevealDone = true;
        break;
      }
      if (_screenRevealChecks >= _screenRevealMaxChecks) {
        _screenRevealDone = true;
      }
      _refreshSpotlight();
    });
  }

  Widget _screenSpotlight(TutorialScreenTarget target) {
    if (_screenSpotlightDismissed) return const SizedBox.shrink();
    if (!_screenRevealDone) {
      _scheduleScreenReveal(target);
      return const SizedBox.shrink();
    }
    final size = MediaQuery.sizeOf(context);
    final padding = MediaQuery.paddingOf(context);
    final rect = _screenSpotlightRect(target, size, padding);
    if (rect == null) return const SizedBox.shrink();
    return _buildScreenSpotlight(
      rect,
      resolveHole: () => _screenSpotlightRect(target, size, padding)?.inflate(6),
    );
  }

  Rect? _screenHintAvoidRect() {
    if (!_screenRevealDone || _screenSpotlightDismissed) return null;
    final target = _screenSpotlightTargetFor(_steps[_index].number);
    if (target == null) return null;
    return _screenSpotlightRect(
      target,
      MediaQuery.sizeOf(context),
      MediaQuery.paddingOf(context),
    );
  }

  /// Measures the visible registered controls and chooses one by geometry, not
  /// by filter name. The filter lesson starts at the last switch after reveal;
  /// the server lesson starts at the first power button. Keep the chosen key
  /// while visible so the cutout follows its real hitbox during scrolling.
  Rect? _screenSpotlightRect(
    TutorialScreenTarget target,
    Size screen,
    EdgeInsets padding,
  ) {
    final topBound = padding.top + pageToolbarHeight;
    final bottomBound = screen.height - padding.bottom;
    final leftBound = padding.left;
    final rightBound = screen.width - padding.right;
    final candidates = <({GlobalKey key, Rect rect})>[];
    for (final key in tutorialSpotlightRegistry.keysOf(target)) {
      final box = _tutorialRenderBox(key);
      if (box == null) continue;
      final rect = box.localToGlobal(Offset.zero) & box.size;
      if (rect.width <= 0 || rect.height <= 0) continue;
      if (rect.left < leftBound - 0.5 ||
          rect.top < topBound - 0.5 ||
          rect.right > rightBound + 0.5 ||
          rect.bottom > bottomBound + 0.5) {
        continue;
      }
      candidates.add((key: key, rect: rect));
    }
    if (candidates.isEmpty) {
      _screenTargetKeys.remove(target);
      return null;
    }
    final chosen = _screenTargetKeys[target];
    if (chosen != null) {
      for (final candidate in candidates) {
        if (identical(candidate.key, chosen)) return candidate.rect;
      }
    }
    candidates.sort((a, b) {
      final byTop = a.rect.top.compareTo(b.rect.top);
      return byTop != 0 ? byTop : a.rect.left.compareTo(b.rect.left);
    });
    final next = target == TutorialScreenTarget.filterVisibilitySwitch
        ? candidates.last
        : candidates.first;
    _screenTargetKeys[target] = next.key;
    return next.rect;
  }

  /// Dims the opened screen with a cutout and arrow on the real control. The
  /// mask is visual only (`IgnorePointer`): scrolling, Back and the hint stay
  /// reachable, and a tap in the cutout lands on the registered control itself.
  /// [resolveHole] measures the live hitbox during paint, after layout, so a
  /// scroll frame never leaves the cutout a frame behind the control.
  Widget _buildScreenSpotlight(
    Rect rect, {
    required Rect? Function() resolveHole,
  }) {
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                key: tutorialSpotlightKey,
                painter: _HolePainter(
                  hole: rect.inflate(6),
                  color: Colors.black.withValues(alpha: 0.72),
                  resolveHole: resolveHole,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Rect _safeViewport(Size screen, EdgeInsets padding) => Rect.fromLTRB(
    padding.left,
    padding.top,
    screen.width - padding.right,
    screen.height - padding.bottom,
  );

  bool _accessTargetVisible() {
    final box = _tutorialRenderBox(
      tutorialKeys[TutorialTarget.accessControl],
    );
    if (box == null) return false;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    final safe = _safeViewport(
      MediaQuery.sizeOf(context),
      MediaQuery.paddingOf(context),
    );
    return rect.left >= safe.left - 0.5 &&
        rect.top >= safe.top - 0.5 &&
        rect.right <= safe.right + 0.5 &&
        rect.bottom <= safe.bottom + 0.5;
  }

  void _scheduleAccessRevealCheck() {
    if (_accessRevealCheckScheduled) return;
    _accessRevealCheckScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _accessRevealCheckScheduled = false;
      _performAccessRevealStep();
    });
  }

  /// Brings the real Access control on screen before the exceptions card is
  /// drawn. Uses the working screen's own scroll controller with bounded
  /// scroll positions, then falls back to the target's ancestor scrollable.
  /// Every step checks `mounted`, the current step and lifecycle-driven frame
  /// builds, so absent targets, engine loss, disposal and backgrounding end in
  /// a bounded no-op instead of a timer or probe loop.
  void _performAccessRevealStep() {
    if (!mounted ||
        _accessRevealDone ||
        _accessRevealScrolling ||
        _steps.isEmpty ||
        _steps[_index].number != tutorialExceptionsStep ||
        _screens > 0 ||
        _served) {
      return;
    }
    _accessRevealChecks++;
    if (_accessRevealChecks > _accessRevealMaxChecks) {
      setState(() => _accessRevealDone = true);
      return;
    }
    final targetContext =
        tutorialKeys[TutorialTarget.accessControl]?.currentContext;
    if (targetContext == null || !targetContext.mounted) {
      setState(() => _accessRevealDone = true);
      return;
    }
    // On entry (including a resumed tour), reset the real dashboard before
    // measuring the button. In wide mode its header is pinned outside the
    // server scrollable, so merely ensuring the button is visible does nothing.
    // Do this once, after layout: later owner scrolling must remain untouched.
    // The target may still be waiting for layout in this frame, but its
    // ancestor already identifies the correct dashboard scroll position.
    if (_accessRevealChecks == 1 &&
        targetContext.findAncestorWidgetOfExactType<HeroDashboard>() != null &&
        heroScroll.positions.length == 1) {
      final position = heroScroll.position;
      if (position.pixels > position.minScrollExtent + 0.5) {
        position.jumpTo(position.minScrollExtent);
        setState(() {});
        return;
      }
    }
    final box = _tutorialRenderBox(
      tutorialKeys[TutorialTarget.accessControl],
    );
    if (box == null) {
      if (_accessRevealChecks >= _accessRevealMaxChecks) {
        setState(() => _accessRevealDone = true);
      }
      return;
    }
    if (_accessTargetVisible()) {
      setState(() => _accessRevealDone = true);
      return;
    }
    final safe = _safeViewport(
      MediaQuery.sizeOf(context),
      MediaQuery.paddingOf(context),
    );
    final rect = box.localToGlobal(Offset.zero) & box.size;
    double delta = 0;
    if (rect.top < safe.top) {
      delta = rect.top - (safe.top + 8);
    } else if (rect.bottom > safe.bottom) {
      delta = rect.bottom - (safe.bottom - 8);
    }
    final scrollable = Scrollable.maybeOf(targetContext);
    ScrollPosition? heroPosition;
    if (scrollable != null && heroScroll.positions.isNotEmpty) {
      for (final position in heroScroll.positions) {
        if (identical(position, scrollable.position)) {
          heroPosition = position;
          break;
        }
      }
    }
    if (heroPosition != null && delta.abs() >= 0.5) {
      final desired = (heroPosition.pixels + delta).clamp(
        heroPosition.minScrollExtent,
        heroPosition.maxScrollExtent,
      );
      if ((desired - heroPosition.pixels).abs() >= 0.5) {
        _accessRevealScrolling = true;
        unawaited(
          heroScroll
              .animateTo(
                desired,
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
              )
              .whenComplete(() {
                if (!mounted) return;
                _accessRevealScrolling = false;
                setState(() {});
              }),
        );
        return;
      }
    }
    if (scrollable != null &&
        (scrollable.axisDirection == AxisDirection.down ||
            scrollable.axisDirection == AxisDirection.up)) {
      _accessRevealScrolling = true;
      unawaited(
        Scrollable.ensureVisible(
          targetContext,
          alignment: 0.1,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
        ).whenComplete(() {
          if (!mounted) return;
          _accessRevealScrolling = false;
          setState(() {});
        }),
      );
      return;
    }
    if (_accessRevealChecks >= _accessRevealMaxChecks) {
      setState(() => _accessRevealDone = true);
    }
  }

  /// The owner has just done the thing this page asks for: the page closes itself.
  void _onAction() {
    commonPrint.log('_onAction: event=${TutorialBus.last.value} step=${_steps.isEmpty ? 'none' : _steps[_index].number} waiting=$_waiting mounted=$mounted');
    if (!mounted || _waiting || _steps.isEmpty) return;
    final step = _steps[_index];
    final action = TutorialBus.last.value;
    if (action != null &&
        (action == step.done ||
            (step.number == 3 && action == TutorialEvent.chipHeld) ||
            (step.number == 4 && action == TutorialEvent.chipActivated) ||
            (step.number == 7 && action == TutorialEvent.pingAllStarted))) {
      setState(() => _stepStarted = true);
    }
    if (step.number == 7) {
      if (action == TutorialEvent.pingPeriodOpened) {
        TutorialBus.last.value = null;
        setState(() => _boltMenuOpen = true);
        return;
      }
      if (action == TutorialEvent.pingPeriodClosed && _boltMenuOpen) {
        TutorialBus.last.value = null;
        if (_holdingBolt) {
          _next();
        } else {
          // An early hold may open the real menu, but does not skip tap practice.
          setState(() => _boltMenuOpen = false);
        }
        return;
      }
    }
    // The spotlight introduces a real control once, then gets out of the way
    // for the rest of this screen lesson, including scrolling and other actions.
    if (_served &&
        !_screenSpotlightDismissed &&
        _screenSpotlightTargetFor(step.number) != null &&
        (action == TutorialEvent.filterToggled ||
            action == TutorialEvent.filterExpanded ||
            action == TutorialEvent.groupPinged ||
            action == TutorialEvent.serverSelected)) {
      _screenSpotlightDismissed = true;
      _refreshSpotlight();
    }
    // The switch page, after the switch: a swept chip strip is one more step toward the three
    // or four that move the page on.
    if (step.number == 1 &&
        _showingChips &&
        TutorialBus.last.value == TutorialEvent.chipScrolled) {
      TutorialBus.last.value = null;
      _chipScrolls += 1;
      setState(() {});
      if (_chipScrolls >= 2) {
        _next();
      }
      return;
    }
    // The bolt's request goes to Core, then this same page immediately
    // teaches the server rows. There is no intermediate OK or result gate.
    if (step.number == 7 &&
        !_showingPings &&
        !_holdingBolt &&
        TutorialBus.last.value == TutorialEvent.pingAllStarted) {
      TutorialBus.last.value = null;
      _interactionGate.allServerPingRequested();
      _showStage7Servers();
      return;
    }
    if (step.number == 7 && _holdingBolt) return;
    // Count the actual row-hold gestures; they need not wait for slow or
    // failed network measurements before the owner can finish the lesson.
    if (step.number == 7 &&
        _showingPings &&
        TutorialBus.last.value == TutorialEvent.pingRowHeld) {
      TutorialBus.last.value = null;
      _interactionGate.serverDelayHeld();
      setState(() {});
      return;
    }
    // The filter-list page: one filter off is enough for the hint's OK, so the owner can finish
    // by using the list instead of pressing back.
    if (step.number == 2 &&
        _served &&
        TutorialBus.last.value == TutorialEvent.filterToggled) {
      TutorialBus.last.value = null;
      _filterToggles += 1;
      _filterHint?.markNeedsBuild();
      return;
    }
    // Four real filter interactions — power toggle, expand/collapse, group ping, server pick —
    // all count toward the same page. One unlocks OK; seven close the list automatically.
    if (step.number == 5 &&
        _served &&
        (TutorialBus.last.value == TutorialEvent.filterToggled ||
            TutorialBus.last.value == TutorialEvent.filterExpanded ||
            TutorialBus.last.value == TutorialEvent.groupPinged ||
            TutorialBus.last.value == TutorialEvent.serverSelected)) {
      TutorialBus.last.value = null;
      _interactionGate.portalInteraction();
      _filterHint?.markNeedsBuild();
      if (_interactionGate.stage5AutoAdvance) _closeScreen();
      return;
    }
    // The tap/hold page: a held tile is now off (DIRECT), a tapped one on — the hint follows
    // whichever the owner just did, read here before the page's own `done` gate. The tile only
    // fires `chipHeld` when the hold really changed the route (a hold on an already-DIRECT tile
    // is a no-op and never reaches here), so every hold that arrives is a real state change and
    // counts toward the three the page asks for, exactly as a tap does.
    if (step.number == 3 &&
        TutorialBus.last.value == TutorialEvent.chipHeld) {
      TutorialBus.last.value = null;
      _chipToggles += 1;
      setState(() {
        _tileEnabled = false;
        _confirmed = true;
      });
      if (_chipToggles < 3) return;
      _next();
      return;
    }
    // Stage 3 waits for three real double taps, not one. A single tap is the tap/hold lesson's
    // `chipActivated` and never lands here, so it cannot count as a double tap.
    if (step.number == 4 &&
        TutorialBus.last.value == TutorialEvent.chipDoubleTapped) {
      TutorialBus.last.value = null;
      _chipDoubleTaps += 1;
      setState(() {});
      if (_chipDoubleTaps >= 3) {
        _next();
      }
      return;
    }
    if (step.done == null || step.done != TutorialBus.last.value) return;
    TutorialBus.last.value = null;
    // The tile page shows the result before it closes: the owner should read what his own
    // gesture did, not be moved on with the question of whether it worked.
    // Switching the mode is followed by the list arriving: the owner has to see that before the
    // next page asks him for anything.
    if (step.number == 1) {
      // The switch has moved. The strip of tiles is sliding in, and the card with the focus
      // frame must not chase it: hide the card and the mask, let the strip arrive (its own
      // slide-down, ~260 ms), and only then come back asking the owner to sweep. The page then
      // advances on three or four sweeps, or the OK button.
      if (!_showingChips) {
        commonPrint.log('step1 handler: to chips');
        _cardHidden = true;
        _noMask = true;
        _waitTimer?.cancel();
        _waitTimer = Timer(const Duration(milliseconds: 420), () {
          if (!mounted) return;
          setState(() {
            _noMask = false;
            _cardHidden = false;
            _showingChips = true;
            _chipScrolls = 0;
          });
          tourScrollLocked.value = false;
        });
        setState(() {});
      }
      return;
    }
    if (step.number == 3) {
      _chipToggles += 1;
      setState(() {
        _tileEnabled = true;
        _confirmed = true;
      });
      if (_chipToggles < 3) return;
    }
    _next();
  }

  /// The tap/hold page is the only page where a tile tap starts as a selection.
  ///
  /// The flag is kept beside the page so the tile never has to read the tour's index or its
  /// words; on every other page, and outside the tour, a tap keeps its production meaning.
  void _syncTileLesson() {
    final active = _steps.isNotEmpty && _steps[_index].number == 3;
    tutorialTilePicked.value = null;
    tutorialTileLesson.value = active;
  }

  /// Start the power lesson with the first usable filter OFF. Use the real
  /// bypass action so its button, saved selection and route all agree.
  void _prepareStage5() {
    if (_steps.isEmpty || _steps[_index].number != 5) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _steps[_index].number != 5 || _stage5Prepared) return;
      for (final group in ref.read(proxiesListStateProvider).groups) {
        final selected =
            ref.read(portalPendingProvider)[group.name] ??
            ref.read(selectedProxyNameProvider(group.name)) ??
            group.now;
        if (portalFallbackFor(group) == null &&
            (selected == null || isBuiltinOutboundName(selected))) {
          continue;
        }
        if (!isBuiltinOutboundName(selected ?? '') ||
            ref.read(portalPendingProvider).containsKey(group.name)) {
          ref
              .read(portalBypassProvider.notifier)
              .deactivate(ref, group.copyWith(now: selected));
        }
        break;
      }
      setState(() => _stage5Prepared = true);
    });
  }

  /// A tile was selected on the tap/hold page. The card names the gesture that changes that
  /// filter: the hold when it was already on, the tap when it was off. Nothing has been
  /// switched yet, so this is not a state change and never counts toward the page.
  void _onTilePicked() {
    final pick = tutorialTilePicked.value;
    if (!mounted || pick == null || _steps.isEmpty) return;
    if (_steps[_index].number != 3) return;
    setState(() {
      _stepStarted = true;
      _tileEnabled = pick.on;
      _confirmed = true;
    });
  }

  /// Switch from the bolt to server rows immediately after the core request
  /// has been dispatched, without an intermediate OK.
  void _showStage7Servers() {
    if (_steps.isEmpty) return;
    setState(() => _showingPings = true);
    tourScrollLocked.value = false;
    _revealNumbers(_steps[_index]);
  }

  void _showStage7Hold() {
    setState(() {
      _showingPings = false;
      _holdingBolt = true;
      // Keep the spotlight bands active while the dashboard scrolls back to
      // the bolt. An unmasked transition exposes unrelated page controls.
      _cardHidden = true;
    });
    // Scrollable.ensureVisible also aligns the horizontal Home PageView.
    // On wide dashboards the pinned bolt has no vertical scroll to reveal.
    final key = tutorialKeys[TutorialTarget.autoPing]!;
    final bolt = _tutorialRenderBox(key);
    final position = bolt == null
        ? null
        : Scrollable.maybeOf(key.currentContext!)?.position;
    final reveal =
        bolt != null && position != null && position.axis == Axis.vertical
        ? position.ensureVisible(
            bolt,
            alignment: 0.2,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
          )
        : Future<void>.value();
    unawaited(
      reveal.whenComplete(() {
        if (!mounted || !_holdingBolt || _boltMenuOpen) return;
        setState(() => _cardHidden = false);
      }),
    );
  }

  void _waitFor(TutorialStep step) {
    _waitTimer?.cancel();
    if (step.wait == Duration.zero) {
      setState(() => _waiting = false);
      return;
    }
    setState(() => _waiting = true);
    _waitTimer = Timer(step.wait, () {
      if (!mounted) return;
      setState(() => _waiting = false);
      _revealNumbers(step);
    });
  }

  void _next() {
    tutorialPortalsLessonActive.value = false;
    _spotlightTapStarts.clear();
    _screenSpotlightDismissed = false;
    tutorialAccessLessonActive.value = false;
    _served = false;
    _confirmed = false;
    _screenBase = null;
    _closingScreen = false;
    _screenTargetKeys.clear();
    _screenRevealDone = false;
    _screenRevealChecks = 0;
    _accessRevealDone = false;
    _accessRevealScrolling = false;
    _accessRevealChecks = 0;
    _chipToggles = 0;
    _chipDoubleTaps = 0;
    _interactionGate.reset();
    _filterToggles = 0;
    _removeFilterHint();
    _chipScrolls = 0;
    _showingPings = false;
    _holdingBolt = false;
    _boltMenuOpen = false;
    _stepStarted = false;
    _sawStepTarget = false;
    _stage5Prepared = false;
    _cardHidden = false;
    _noMask = false;
    _showingChips = false;
    tourScrollLocked.value = true;
    AppHaptics.tap();
    // Persist the destination's displayed page number. Older version-65
    // checkpoints used a zero-based index and are decoded separately above.
    ref.read(appSettingProvider.notifier).update((state) => state.copyWith(
      tutorialStep: _index + 2,
      tutorialVersion: tutorialVersion,
    ));
    if (_index + 1 >= _steps.length) {
      _finish();
      return;
    }
    setState(() => _index += 1);
    _tourStepNumber = _steps[_index].number;
    _syncTileLesson();
    _prepareStage5();
    _waitFor(_steps[_index]);
  }

  /// The exceptions lesson starts by opening the real apps list. Nothing is
  /// merged into the settings here: the owner chooses apps or smart-selection
  /// regions on that screen and saves there, and the lesson advances only when
  /// the screen closes.
  void _openAccessLesson() {
    if (_closingScreen || _served) return;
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
  }

  void _finish() {
    tutorialAccessLessonActive.value = false;
    _removeFilterHint();
    // The root overlay owns completion and may sit above every Navigator.
    // Persist completion and let onDone remove that exact overlay, just as _close does.
    ref.read(appSettingProvider.notifier).update((state) => state.copyWith(
      tutorialSeen: true,
      tutorialStep: 0,
      tutorialVersion: tutorialVersion,
    ));
    widget.onDone();
  }

  /// The close button belongs to the overlay, not to the navigator.  In
  /// particular, on Windows the dashboard lives in the desktop shell's root
  /// navigator, so popping that navigator before removing the overlay can
  /// leave the tutorial on screen.  Mark the tour as seen and dismiss its
  /// overlay directly instead.
  void _close() {
    tutorialAccessLessonActive.value = false;
    _removeFilterHint();
    ref.read(appSettingProvider.notifier).update((state) => state.copyWith(
      tutorialSeen: true,
      tutorialStep: 0,
      tutorialVersion: tutorialVersion,
    ));
    widget.onDone();
  }

  /// The four bands that catch a tap outside the hole. Inside the hole nothing is caught, so
  /// the button underneath answers the owner's own finger.
  List<Widget> _frameAround(Rect? hole, Size screen) {
    Widget band(Rect rect) => Positioned.fromRect(
      rect: rect,
      // The bands swallow the tap so it cannot reach a control the page is not about, but they
      // do not advance: a tour that moves on when the owner misses the target teaches nothing.
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {},
        child: const SizedBox.expand(),
      ),
    );
    if (hole == null) {
      return [
        band(Offset.zero & screen),
      ];
    }
    final top = hole.top.clamp(0.0, screen.height);
    final bottom = hole.bottom.clamp(0.0, screen.height);
    final left = hole.left.clamp(0.0, screen.width);
    final right = hole.right.clamp(0.0, screen.width);
    return [
      band(Rect.fromLTWH(0, 0, screen.width, top)),
      band(Rect.fromLTWH(0, bottom, screen.width, screen.height - bottom)),
      band(Rect.fromLTWH(0, top, left, (bottom - top))),
      band(Rect.fromLTWH(right, top, screen.width - right, (bottom - top))),
    ];
  }

  Rect? _targetRect(TutorialTarget? target) {
    if (target == null) return null;
    // After the switch is pressed the page is about the tile strip, not the switch: the hole
    // widens onto the whole row of tiles while the owner sweeps them left and right.
    if (_showingChips && target == TutorialTarget.modeSwitch) {
      target = TutorialTarget.chipStrip;
    }
    // The hold and the double-tap on a tile have the same problem as the server column: one
    // tile can be scrolled off screen by the sweep on page one. Frame the whole strip, the way
    // the bolt page frames the whole column.
    if (target == TutorialTarget.chip) {
      target = TutorialTarget.chipStrip;
    }
    // After the bolt is pressed the page is about the pings on the servers, not the bolt: the
    // hole moves onto the whole server column while the owner sweeps it.
    final effective = (_showingPings && target == TutorialTarget.autoPing)
        ? TutorialTarget.autoPingColumn
        : target;
    RenderObject? list;
    try {
      list = tutorialKeys[effective]?.currentContext?.findRenderObject();
    } catch (_) {
      // The element left the tree this frame; treat it as a lost target.
      list = null;
    }
    // A kept-alive page can still own the key and a laid-out render object
    // without painting it. Offstage can even report normal coordinates.
    if (target == TutorialTarget.autoPing && list != null && list.attached) {
      RenderObject child = list;
      while (child.parent != null) {
        final parent = child.parent!;
        if (!parent.paintsChild(child)) return null;
        child = parent;
      }
    }
    if (list is RenderSliver && list.attached && list.geometry != null) {
      final rect = MatrixUtils.transformRect(list.getTransformTo(null), list.paintBounds);
      final strip = _tutorialRenderBox(tutorialKeys[TutorialTarget.chipStrip]);
      if (strip == null) return rect.isEmpty ? null : rect;
      final bottom = strip.localToGlobal(Offset(0, strip.size.height)).dy;
      final cut = rect.intersect(Rect.fromLTRB(rect.left, bottom, rect.right, rect.bottom));
      return cut.isEmpty ? null : cut;
    }
    final box = _tutorialRenderBox(tutorialKeys[effective]);
    if (box == null) return null;
    final origin = box.localToGlobal(Offset.zero);
    final full = origin & box.size;
    if (target == TutorialTarget.autoPing) {
      final viewport = RenderAbstractViewport.maybeOf(box) as RenderBox?;
      if (viewport == null) return _showingPings ? null : full;
      if (!viewport.hasSize) return null;
      final visible = viewport.localToGlobal(Offset.zero) & viewport.size;
      if (!_showingPings) {
        // A scrolled bolt may be inside the window but behind the app bar.
        return _cardHidden || visible.contains(full.center) ? full : null;
      }
      // A server Column extends beyond the scroll viewport and underneath
      // the pinned filter strip. Frame only the visible rows, never its
      // offscreen children or the Portals action in the header.
      var top = visible.top;
      final strip = _tutorialRenderBox(tutorialKeys[TutorialTarget.chipStrip]);
      if (strip != null) {
        final header = strip.localToGlobal(Offset.zero) & strip.size;
        if (header.top >= visible.top && header.top < visible.bottom &&
            header.bottom <= visible.bottom) {
          top = header.bottom;
        }
      }
      final clipped = full.intersect(Rect.fromLTRB(
        visible.left, top, visible.right, visible.bottom,
      ));
      return clipped.isEmpty ? null : clipped;
    }
    // A Material switch answers in a 48 dp box and draws a 34×14 track inside it: the frame
    // goes on what the owner can see, not on the invisible margin that takes the touch. The
    // segmented control is drawn edge to edge and is framed whole; the pages below still
    // carry a switch, so the old measurement stays for them.
    final widget = tutorialKeys[effective]?.currentContext?.widget;
    if (target == TutorialTarget.modeSwitch &&
        widget is! SegmentedControl<bool>) {
      return Rect.fromCenter(
        center: full.center,
        width: full.width * 34 / 48,
        height: full.height * 14 / 48,
      );
    }
    return full;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(portalWindowVisualProvider, (_, next) {
      final active = next.visible && (isDesktopTargetPlatform || next.focused);
      if (active == _windowActive) return;
      _windowActive = active;
      _syncFollowTimer(WidgetsBinding.instance.lifecycleState);
    });
    // No runnable engine means no page to teach; render nothing rather than index past the list.
    if (_steps.isEmpty) return const SizedBox.shrink();
    final step = _steps[_index];
    if ((step.number == 5 && !_stage5Prepared) || _boltMenuOpen) {
      return const SizedBox.shrink();
    }
    final size = MediaQuery.sizeOf(context);
    // A screen the tour opened hides the card: the owner reads the screen first.
    // Stages 4/5 (internal steps 2/5) add a visual spotlight on a real control
    // of that screen; the Access lesson (step 10) remains non-dimming.
    if (_screens > 0 || (_served && step.opensScreen)) {
      // Screen spotlights live with their hints above the opened route.
      return const SizedBox.shrink();
    }
    // The Access introduction brings the real button on screen and waits for
    // layout and any scroll to finish before drawing its arrow/card.
    if (step.number == tutorialExceptionsStep &&
        !_served &&
        _screens == 0 &&
        !_accessRevealDone) {
      final targetContext =
          tutorialKeys[TutorialTarget.accessControl]?.currentContext;
      if (targetContext == null || !targetContext.mounted) {
        // Nothing to reveal: fall back to the existing safe card placement.
        _accessRevealDone = true;
      } else {
        _scheduleAccessRevealCheck();
        return const SizedBox.shrink();
      }
    }
    final screen = size;
    final padding = MediaQuery.paddingOf(context);
    // A non-invertible transform (e.g. a retained PageView child) yields
    // NaN, not null. Never pass it to the painter or the input bands. A
    // finite bolt can briefly be outside the window during its own reveal.
    final measured = _targetRect(step.target);
    final rect = measured != null &&
            measured.isFinite &&
            !measured.isEmpty &&
            (_cardHidden || measured.overlaps(Offset.zero & screen))
        ? measured
        : null;
    if (rect != null) _sawStepTarget = true;
    // A one-mode dashboard can omit the bolt from the start. Don't wait for
    // a first successful measurement before offering an exit on this lesson.
    final targetLost =
        step.target != null && rect == null && (_sawStepTarget || step.number == 7);
    // The card fills the larger free gap beside the thing it points at, and never leaves the
    // screen: the gap is the card's height limit, and the page scrolls inside it when the text is
    // larger than the gap.
    const margin = 16.0;
    const gap = 24.0;
    // Visible safe bounds: keep every candidate gap, and therefore the card and
    // its buttons, below the status bar and above the navigation/gesture area.
    // A target scrolled past an edge used to leave a negative gap on the other
    // side (or an unclipped room extending under the system bars), so the card
    // could be anchored outside the screen with its actions untappable.
    final safeLeft = (padding.left + margin).clamp(0.0, screen.width);
    final safeTop = (padding.top + margin).clamp(0.0, screen.height);
    final safeRight = (screen.width - padding.right - margin).clamp(
      safeLeft,
      screen.width,
    );
    final safeBottom = (screen.height - padding.bottom - margin).clamp(
      safeTop,
      screen.height,
    );
    // Four gaps around the control, measured, not guessed: below, above, right, left. Each gap
    // is clipped to the safe viewport, so an offscreen target yields an empty gap on its side
    // instead of a negative rectangle. The card takes the roomiest one that can hold a readable
    // page, so the same tour works on a phone, on a wide window, with the largest text and with a
    // control that sits at the top, the bottom, or beyond either edge.
    final gaps = <({String side, Rect room})>[
      if (rect == null)
        (side: 'free', room: Rect.fromLTRB(safeLeft, safeTop, safeRight, safeBottom))
      else ...[
        (
          side: 'below',
          room: Rect.fromLTRB(
            safeLeft,
            (rect.bottom + gap).clamp(safeTop, safeBottom),
            safeRight,
            safeBottom,
          ),
        ),
        (
          side: 'above',
          room: Rect.fromLTRB(
            safeLeft,
            safeTop,
            safeRight,
            (rect.top - gap).clamp(safeTop, safeBottom),
          ),
        ),
        (
          side: 'right',
          room: Rect.fromLTRB(
            (rect.right + gap).clamp(safeLeft, safeRight),
            safeTop,
            safeRight,
            safeBottom,
          ),
        ),
        (
          side: 'left',
          room: Rect.fromLTRB(
            safeLeft,
            safeTop,
            (rect.left - gap).clamp(safeLeft, safeRight),
            safeBottom,
          ),
        ),
      ],
    ];
    // A gap is usable when a page fits in it: two lines of text and the two buttons. The first
    // gap that clears the bar wins — below, then above, then right, then left — because "below"
    // is where a reader looks after the control, and the roomiest gap is not always the one
    // furthest from the eye.
    const minRoom = Size(200, 132);
    // Below the control is where a reader looks next, so it wins whenever a page fits there; the
    // others are only for a control near the bottom edge. A gap on the side of a control that
    // spans the screen is zero wide and never wins.
    ({String side, Rect room}) usable = gaps.first;
    bool fits(Rect r) => r.width >= minRoom.width && r.height >= minRoom.height;
    for (final gapRoom in gaps) {
      if (fits(gapRoom.room)) {
        usable = gapRoom;
        break;
      }
    }
    // ignore: avoid_print
    assert(() {
      if (rect != null) {
        // ignore: avoid_print
        print(
          'TOUR page ${step.number}: gaps '
          '${gaps.map((g) => "${g.side}=${g.room.width.round()}x${g.room.height.round()}").join(" ")} '
          '-> ${usable.side}',
        );
      }
      return true;
    }());
    // Nothing clears the bar — a control wider than the screen with no room above or below:
    // the roomiest gap is used and its page scrolls; the bands still keep the control's own
    // rectangle clear.
    if (!fits(usable.room)) {
      var roomiest = gaps.first;
      for (final gapRoom in gaps) {
        if (gapRoom.room.width * gapRoom.room.height >
            roomiest.room.width * roomiest.room.height) {
          roomiest = gapRoom;
        }
      }
      usable = roomiest;
    }
    final room = usable.room;
    // The card never takes more than its own gap, and never more than two fifths of the screen:
    // the page behind it is the lesson.
    // Never taller than its gap, and never taller than two fifths of the screen: the page behind
    // it is the lesson, and the card's own text scrolls inside whatever height is left.
    final cardSpace = room.height.clamp(0.0, screen.height * 0.42);
    // A window can be far wider than a readable card. The card is capped so a page never turns
    // into a banner spanning the screen, while the gap's own width still decides where it sits.
    const maxCardWidth = 480.0;
    final cardWidth = room.width.clamp(0.0, maxCardWidth);
    // The bolt can occupy the usual top-right exit corner on narrow screens.
    // Keep the close control out of the real target's hitbox.
    const closeExtent = 68.0;
    final closeRight = Rect.fromLTWH(
      screen.width - padding.right - closeExtent,
      padding.top,
      closeExtent,
      closeExtent,
    );
    final closeLeft = Rect.fromLTWH(
      padding.left, padding.top, closeExtent, closeExtent,
    );
    final rightBlocked = rect?.overlaps(closeRight) ?? false;
    final leftBlocked = rect?.overlaps(closeLeft) ?? false;
    final closeAtLeft = rightBlocked && !leftBlocked;
    final closeAtBottom = rightBlocked && leftBlocked;
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          // The dim is painted but never touched, and the only things that catch a tap are the
          // four bands around the hole. The hole itself belongs to the real control underneath:
          // the tour asks the owner to press it, so it must be pressable.
          // While the mask is lifted the whole screen is left bare: the owner watches the chips
          // arrive, and nothing dims or swallows a tap over them.
          if (!_noMask && !targetLost) ...[
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  key: tutorialSpotlightKey,
                  painter: _HolePainter(
                    hole: rect?.inflate(6),
                    color: Colors.black.withValues(alpha: 0.72),
                  ),
                ),
              ),
            ),
            ..._frameAround(rect, size),
          ],
          if (!_waiting && !_cardHidden)
          IgnorePointer(
            ignoring: false,
            child: _CardSlot(
            left: room.left,
            width: cardWidth,
            // A slot that starts from the bottom is first limited in height: with only a
            // `bottom` set, a child taller than the room grows up over the control instead of
            // being cut off inside its own gap.
            // Anchored to the edge the room was measured from: an "above" page ends where the
            // gap ends, a "below" page starts where the gap starts, and in both cases the card is
            // exactly `cardSpace` tall — never stretched by a row that has no other child.
            cardSpace: cardSpace,
            upper: usable.side == 'above' || usable.side == 'left',
            // The room's real bottom: the page inside the card scrolls, so a card that has to be
            // shorter than a readable page is the correct trade — it never covers the control.
            roomTop: room.top,
            roomBottom: room.bottom,
            child: _TutorialCard(
              maxHeight: cardSpace,
              step: step,
              index: _index,
              total: _steps.length,
              bodyOverride: step.number == 3 && _confirmed
                  ? (_tileEnabled
                      ? context.appLocalizations.tutorialChipOn
                      : context.appLocalizations.tutorialChipOff)
                  : step.number == 1 && _showingChips
                      ? context.appLocalizations.tutorialBody1Chips
                      : step.number == 7 && _showingPings
                          ? context.appLocalizations.tutorialBody8
                          : step.number == 7 && _holdingBolt
                              ? context.appLocalizations.tutorialBody7Hold
                              : null,
              // The bolt changes the lesson without a button. Only two real
              // row holds reveal the OK that introduces holding the bolt.
              isLast: _index == _steps.length - 1 && step.number != 7,
              holdsMore:
                  (step.number == 1 && _showingChips) ||
                  (step.number == 7 && _showingPings && _interactionGate.stage7Ok),
              onNext: step.number == tutorialExceptionsStep
                  ? _openAccessLesson
                  : step.number == 7 && _showingPings
                      ? _showStage7Hold
                      : _next,
              onSkip: _next,
            ),
            ),
          ),
          // A lost target must offer an exit even during the bolt reveal.
          if (!_noMask && (targetLost || (!_stepStarted && !_cardHidden)))
            Positioned(
              top: closeAtBottom ? null : 0,
              bottom: closeAtBottom ? 0 : null,
              right: closeAtLeft ? null : 0,
              left: closeAtLeft ? 0 : null,
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Material(
                    color: Colors.black.withValues(alpha: 0.45),
                    shape: const CircleBorder(),
                    child: IconButton(
                      key: tutorialCloseKey,
                      tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                      icon: const GlyphIcon(AppGlyphs.close, color: Colors.white, size: 18),
                      onPressed: _close,
                    ),
                  ),
                ),
              ),
            ),
          // One way forward: the card's own button. A second Next floating at the bottom made
          // the tour read as two different screens fighting for the same tap.
        ],
      ),
    );
  }
  /// The yellow arrow: beside the target when there is room, above or below otherwise.
}

/// The card, findable by tests: the stand checks that it never overlaps the control it explains.
/// A key, not the painted box: a card's decoration may spill a shadow outside its layout box, and
/// a test that measured the painted edge would report a collision the layout never had.
const tutorialCardKey = Key('tutorial-card-layout');

class _TutorialCard extends StatelessWidget {
  const _TutorialCard({
    required this.step,
    required this.index,
    required this.total,
    required this.onNext,
    required this.onSkip,
    this.bodyOverride,
    this.maxHeight,
    this.isLast = false,
    this.holdsMore = false,
  });

  final TutorialStep step;
  final String? bodyOverride;
  final double? maxHeight;
  final bool isLast;
  final bool holdsMore;
  final int index;
  final int total;
  final VoidCallback onNext;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // A fixed height, not a maximum: the row it sits in gives it `cardSpace`, and a column that
    // only says "at most" lets a long page grow past it, over the control the page explains. The
    // page scrolls inside this box; the buttons sit outside the scroll.
    return Container(
      constraints: BoxConstraints(maxHeight: maxHeight ?? double.infinity),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
      decoration: ShapeDecoration(
        color: theme.colorScheme.surfaceContainerHigh,
        shape: AppShape.lg,
        shadows: const [
          BoxShadow(color: Color(0x66000000), blurRadius: 24, offset: Offset(0, 8)),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
          Text(
            context.appLocalizations.tutorialStepOf(index + 1, total),
            style: AppTextStyle.caption2.of(context).copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            step.title(context.appLocalizations),
            style: AppTextStyle.headline.of(context),
          ),
          const SizedBox(height: 8),
          if (step.number == 8) ...[
            const QuickSettingsGuide(),
            const SizedBox(height: 8),
          ],
          Text(
            bodyOverride ?? step.body(context.appLocalizations),
            style: AppTextStyle.subheadline.of(context).copyWith(height: 1.35),
          ),
          if (step.pictures.isNotEmpty) ...[
            const SizedBox(height: 12),
            SizedBox(
              height: 190,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: step.pictures.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) => ClipRSuperellipse(
                  borderRadius: AppRadius.all(12),
                  child: Image.asset(
                    step.pictures[index],
                    height: 190,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 8),
                ],
              ),
            ),
          ),
          // Practice pages use OK; the optional Access lesson also offers Later.
          Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              if (step.number == tutorialExceptionsStep) ...[
                TextButton(
                  onPressed: onSkip,
                  child: Text(context.appLocalizations.later),
                ),
                FilledButton(
                  onPressed: onNext,
                  child: Text(context.appLocalizations.add),
                ),
              ] else if (isLast || holdsMore)
                FilledButton(
                  onPressed: onNext,
                  child: Text(context.appLocalizations.tutorialOk),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Places the card against the edge of the free gap, without a `Positioned` that
/// would let the card grow with its content: a row with no other child stretches, and a page of
/// two lines must not be a screen tall.
class _CardSlot extends StatelessWidget {
  const _CardSlot({
    required this.left,
    required this.width,
    required this.upper,
    required this.roomTop,
    required this.roomBottom,
    required this.cardSpace,
    required this.child,
  });

  final double left;
  final double width;
  final bool upper;
  /// Unused: kept for the record of which edge the room was measured from.
  final double roomTop;
  final double roomBottom;
  final double cardSpace;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // An "above"/"left" card hugs the bottom edge of its gap — right against the control it
    // explains — and grows up only as tall as its own words. Anchoring with `bottom` instead of
    // `top = roomBottom - cardSpace` fixes a short card being pinned to the far end of the gap
    // with half a screen of air between it and the control.
    final screenHeight = MediaQuery.sizeOf(context).height;
    return Stack(
      children: [
        Positioned(
          left: left,
          width: width,
          top: upper ? null : roomTop,
          bottom: upper ? screenHeight - roomBottom : null,
          child: ConstrainedBox(
            key: tutorialCardKey,
            constraints: BoxConstraints(maxHeight: cardSpace, maxWidth: width),
            // The card is as tall as its own words and no taller: the slot is a limit, not a
            // box. A page of two lines is a small card, however large the screen.
            child: child,
          ),
        ),
      ],
    );
  }
}

/// The floating hint drawn over the filter list: it says what to do there, and its OK appears
/// once a filter is off. It lives in its own overlay entry so it can sit on top of the sheet the
/// page opened, without a barrier that would keep the sheet's own controls from the owner.
class _FilterHint extends StatelessWidget {
  const _FilterHint({
    required this.text,
    required this.ok,
    required this.onOk,
    this.avoid,
  });

  final String text;
  final bool ok;
  final VoidCallback onOk;
  final Rect? avoid;

  /// The hint's words, with a line prefixed by `§` drawn as a small footnote — the legend's
  /// main points read at a glance, the fine print under them stays out of the way.
  TextSpan _bodySpan(BuildContext context) {
    final normal = AppTextStyle.subheadline.of(context).copyWith(height: 1.35);
    final small = AppTextStyle.caption2.of(context).copyWith(
      height: 1.3,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    final lines = text.split('\n');
    return TextSpan(
      children: [
        for (var i = 0; i < lines.length; i++)
          ..._lineSpan(lines[i], normal, small, last: i == lines.length - 1),
      ],
    );
  }

  Iterable<TextSpan> _lineSpan(
    String line,
    TextStyle? normal,
    TextStyle? small, {
    required bool last,
  }) {
    final isSmall = line.startsWith('§');
    final content = isSmall ? line.substring(1).trim() : line;
    return [
      TextSpan(text: content, style: isSmall ? small : normal),
      if (!last) const TextSpan(text: '\n'),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final topPadding = MediaQuery.paddingOf(context).top;
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const IgnorePointer(child: SizedBox.expand()),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                const inset = 16.0;
                const toolbarInset = pageToolbarHeight + inset;
                final target = avoid;
                final above = target == null
                    ? 0.0
                    : target.top - topPadding - toolbarInset - inset;
                final below = target == null
                    ? constraints.maxHeight
                    : constraints.maxHeight -
                          (target.bottom - topPadding) -
                          inset * 2;
                final upper = target != null && above > below;
                final available = upper ? above : below;
                // Long translations and enlarged text scroll inside the hint,
                // leaving both the real target and the toolbar reachable.
                return Align(
                  alignment: target == null
                      ? const Alignment(0, 0.72)
                      : upper
                      ? Alignment.topCenter
                      : Alignment.bottomCenter,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      inset,
                      upper ? toolbarInset : 0,
                      inset,
                      inset,
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: available.clamp(
                          0.0,
                          constraints.maxHeight * 0.42,
                        ),
                      ),
                      child: Material(
                        key: tutorialScreenHintKey,
                        color: theme.colorScheme.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(20),
                        elevation: 8,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: SingleChildScrollView(
                                  child: Text.rich(_bodySpan(context)),
                                ),
                              ),
                              if (ok) ...[
                                const SizedBox(height: 10),
                                FilledButton(
                                  onPressed: onOk,
                                  child: Text(
                                    context.appLocalizations.tutorialOk,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// The dimmed screen with a rounded hole in it.
class _HolePainter extends CustomPainter {
  _HolePainter({
    required Rect? hole,
    required this.color,
    this.resolveHole,
  }) : _hole = hole;

  final Color color;

  /// Optional live measurement: when set, the hole is resolved at paint time
  /// (after layout), so a scrolled target and its cutout agree in one frame.
  final Rect? Function()? resolveHole;

  Rect? _hole;

  /// The rect the latest paint used; tests compare it with the real hitbox.
  Rect? get hole => _hole;

  @override
  void paint(Canvas canvas, Size size) {
    if (resolveHole != null) {
      final resolved = resolveHole!();
      _hole = resolved;
      // A transient scroll frame with no visible registered control hides the
      // mask until one is visible again instead of dimming the whole screen.
      if (resolved == null) return;
    }
    final hole = _hole;
    final outer = Path()..addRect(Offset.zero & size);
    if (hole == null) {
      canvas.drawPath(outer, Paint()..color = color);
      return;
    }
    final outline = RSuperellipse.fromRectAndRadius(
      hole, const Radius.circular(18),
    );
    final inner = Path()..addRSuperellipse(outline);
    canvas.drawPath(
      Path.combine(PathOperation.difference, outer, inner),
      Paint()..color = color,
    );
    canvas.drawRSuperellipse(
      outline,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xFF00F5A0),
    );
    _arrow(canvas, size, hole);
  }






  /// The pointer: a yellow arrow beside the hole, at its own height, so it never lands on the
  /// card and never covers the text it belongs to. Ten-pixel shaft into a thirty-pixel head.
  void _arrow(Canvas canvas, Size size, Rect hole) {
    const yellow = Color(0xFFFFD400);
    const half = 16.0;
    const shaft = 9.0;
    final cy = hole.center.dy;
    final spaceRight = size.width - (hole.right + 18);
    final spaceLeft = hole.left - 18;
    final right = spaceRight >= spaceLeft;
    // Nothing to point with when the control spans the width: the frame alone carries it.
    // The arrow is as long as the dim beside the control allows: a wide control on a narrow
    // screen still gets a short one rather than none.
    final len = ((right ? spaceRight : spaceLeft) - 8).clamp(0.0, 92.0);
    if (len < 24) return;
    final headLen = (len * 0.45).clamp(14.0, 26.0);
    final tipX = right ? hole.right + 18 : hole.left - 18;
    final dirX = right ? -1.0 : 1.0; // the head looks at the hole
    final tailX = tipX - dirX * len;

    final head = Path()
      ..moveTo(tipX, cy)
      ..lineTo(tipX - dirX * headLen, cy - half)
      ..lineTo(tipX - dirX * headLen, cy + half)
      ..close();
    canvas.drawLine(
      Offset(tailX, cy),
      Offset(tipX - dirX * (headLen - 2), cy),
      Paint()
        ..color = yellow
        ..strokeWidth = shaft
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawPath(head, Paint()..color = yellow);
  }
  @override
  bool shouldRepaint(_HolePainter oldDelegate) =>
      oldDelegate.hole != _hole ||
      oldDelegate.color != color ||
      oldDelegate.resolveHole != resolveHole ||
      resolveHole != null;
}

/// Opens the tour over whatever is on screen and remembers where it stopped.
/// The tour is a layer of the working screen, not a route.
///
/// A route brings a modal barrier with it, and that barrier — not the tour's own bands — is what
/// a finger hits: the page could ask the owner to press a control and the press would never
/// arrive. This notifier is the whole lifecycle: set it to the first step to open, null to close.
final tutorialRequest = ValueNotifier<int?>(null);

/// True while a tour is on screen. The working screen can be mounted more than once for one
/// session — a page switch, a mode change rebuilds it — and each mount used to push another
/// tour. Two tours mean two barriers, and finishing one leaves the other over the screen where
/// it eats every tap while showing nothing.
bool tourIsShowing = false;

// Both lessons use the globe. Only accept the gesture being taught, even
// when a keyboard shortcut bypasses the mask.
int? _tourStepNumber;

bool tutorialMayOpenPortals({required bool filters}) =>
    _tourStepNumber == (filters ? 2 : 5) && !tutorialPortalsLessonActive.value;

OverlayEntry? _tourEntry;

/// Shows the tour in the window's own overlay.
///
/// The overlay is the only surface whose coordinate space is the window's: the target's rectangle
/// is measured in global coordinates and drawn here, so a frame cannot land beside its control
/// because of a sidebar or a title bar, and the mask covers everything the owner can see.
Future<void> showPortalTutorial(BuildContext context, {int fromStep = 0}) async {
  if (tourIsShowing) return;
  // The tour is taught with a finger: the switch sits in the mask's hole and is pressed by
  // touch. A TV's remote walks focus under the mask instead, so the tour is not shown there.
  if (system.isTV) return;
  tourIsShowing = true;
  final container = ProviderScope.containerOf(context, listen: false);
  // Every fresh walk teaches the switch from the simulated Simple portal,
  // regardless of the live mode at entry. A noglobal subscription must not
  // force Network back on before the owner can press the real switch.
  tourSimulatesSimple.value = true;
  // A press made before the tour opened (the owner switched to the simple portal, or any
  // control fired an event) left `last` holding it. `ValueNotifier` only notifies on change,
  // so the tour's own switch press would then be a silent no-op. Forget it so that press is heard.
  TutorialBus.last.value = null;
  if (fromStep == 0) {
    container
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.global));
    container
        .read(proxiesActionProvider.notifier)
        .updateCurrentGroupName(GroupName.GLOBAL.name);
  }
  final overlay = Overlay.of(context, rootOverlay: true);
  late final OverlayEntry entry;
  entry = OverlayEntry(
    // Filter/server routes are opaque. Keep the tour and its close listeners alive
    // underneath them instead of recreating it at fromStep when the route pops.
    maintainState: true,
    // Do not pause decorative visuals: a portal started on page 6 must ignite
    // and stay lit while the owner practises ping on page 7.
    builder: (_) => PortalTutorial(
      fromStep: fromStep,
      onDone: () {
        if (_tourEntry != null && _tourEntry!.mounted) _tourEntry!.remove();
        if (identical(_tourEntry, entry)) _tourEntry = null;
        tourIsShowing = false;
        tourSimulatesSimple.value = false;
      },
    ),
  );
  _tourEntry = entry;
  overlay.insert(entry);
}
