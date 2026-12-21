import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/enum/enum.dart' show Mode, GroupName, PageLabel;
import 'package:fl_clash/views/dashboard/hero.dart';
import 'package:fl_clash/views/dashboard/portal_controls.dart'
    show portalAvailabilityProvider;

import 'tutorial_bus.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/haptics.dart';
import 'package:fl_clash/ui/segmented_control.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What the first-run tour can point at.
///
/// The keys live here, not in the dashboard: a widget attaches its own key, so the tour can
/// find it wherever the layout put it — one column on a phone, two on a wide window — without
/// the dashboard knowing that a tour exists.
enum TutorialTarget { modeSwitch, modeLabel, filters, chip, chipStrip, start, autoPing, autoPingColumn, accessControl }

final tutorialKeys = {
  TutorialTarget.modeSwitch: GlobalKey(debugLabel: 'tutorial-mode-switch'),
  TutorialTarget.modeLabel: GlobalKey(debugLabel: 'tutorial-mode-label'),
  TutorialTarget.filters: GlobalKey(debugLabel: 'tutorial-filters'),
  TutorialTarget.chip: GlobalKey(debugLabel: 'tutorial-chip'),
  TutorialTarget.chipStrip: GlobalKey(debugLabel: 'tutorial-chip-strip'),
  TutorialTarget.start: GlobalKey(debugLabel: 'tutorial-start'),
  TutorialTarget.autoPing: GlobalKey(debugLabel: 'tutorial-autoping'),
  TutorialTarget.autoPingColumn: GlobalKey(debugLabel: 'tutorial-autoping-column'),
  TutorialTarget.accessControl: GlobalKey(debugLabel: 'tutorial-access-control'),
};

/// True while the tap/hold page is up.
///
/// The tile reads this so its first tap on that page only selects the filter; the card then
/// names the gesture that changes the filter the owner just picked. Outside this page, and
/// outside the tour, a tap is the enable it has always been.
final tutorialTileLesson = ValueNotifier<bool>(false);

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
const tutorialVersion = 63;

/// The page that offers the Russian-services exceptions preset. It sits just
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
  // The switch, and only the switch. The app opens in the simple portal, so the switch is off by
  // fact, not by paint: the owner's own press is what turns the network on. The card and the mask
  // then step aside so the chips arriving is the thing watched, not the words about it; sweeping
  // them left and right is the same page.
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
  // Opening the filter list is a screen, not a card: the tour hides, the real page comes up,
  // and the next page is about what the owner does there.
  TutorialStep(
    target: TutorialTarget.filters,
    number: 2,
    opensScreen: true,
  ),
  // The word, not the row: the dashboard opens on the name and nothing else. Like the filter
  // list, this page is done when the owner closes the screen he opened — not on the tap that
  // opened it, so the routing-rules hint has time to sit over the list it explains.
  TutorialStep(
    target: TutorialTarget.modeLabel,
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
  // The bolt moves straight to the server rows. Two held rows unlock the only OK;
  // numbers can arrive before or after the owner finishes these gestures.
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
  final clamped = step.clamp(0, visibleSteps - 1);
  if (seen) return 0;
  return version >= tutorialVersion ? clamped : 0;
}

/// Counts the actions that unlock the two practice pages.
class TutorialInteractionGate {
  int _portalInteractions = 0;
  int _serverDelayHolds = 0;
  bool _allServerPingRequested = false;

  bool get stage5Ok => _portalInteractions >= 3;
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

  /// Track moving targets only while the app is visible. A mounted background
  /// tour must not keep waking the Dart isolate for invisible mask updates.
  Timer? _follow;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _syncFollowTimer(state);
  }

  void _syncFollowTimer(AppLifecycleState? state) {
    if (state != null && state != AppLifecycleState.resumed) {
      _follow?.cancel();
      _follow = null;
      return;
    }
    _follow ??= Timer.periodic(const Duration(milliseconds: 16), (_) {
      if (mounted) setState(() {});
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
    // A screen left open by a previous run must not count against this one: start from the
    // current balance, not from zero, so a stale counter cannot fast-forward an opensScreen page.
    _screens = (tutorialScreenOpened.value - tutorialScreenClosed.value).clamp(0, 9);
    tourScrollLocked.value = true;
    WidgetsBinding.instance.addObserver(this);
    _syncFollowTimer(WidgetsBinding.instance.lifecycleState);
    // The ticked regions start from what the exclusion list already holds.
    final props = ref.read(vpnSettingProvider).accessControlProps;
    for (final region in AccessPresetRegion.values) {
      if (regionPresetSelected(props, _accessPlatform, region)) {
        _exceptionRegions.add(region);
      }
    }
    // The arrow on the exceptions page points at the Access control button: once
    // the owner opens that page the exceptions lesson is over. Advance through
    // the normal path so Android still reaches its final tile page, while a
    // desktop finishes because exceptions is its last page.
    _pageSub = ref.listenManual(currentPageLabelProvider, (previous, next) {
      if (next == PageLabel.access &&
          _steps.isNotEmpty &&
          _steps[_index].number == tutorialExceptionsStep) {
        _next();
      }
    });
    TutorialBus.last.addListener(_onAction);
    tutorialTilePicked.addListener(_onTilePicked);
    _syncTileLesson();
    // A page that opened a screen hides the tour while that screen is up, and brings it back on
    // the way out: a card over a list the owner must read is in the way of the thing it teaches.
    tutorialScreenOpened.addListener(_onScreenChanged);
    tutorialScreenClosed.addListener(_onScreenChanged);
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

  /// Regions ticked on the exceptions page before Add is pressed.
  final Set<AccessPresetRegion> _exceptionRegions = <AccessPresetRegion>{};
  ProviderSubscription<PageLabel>? _pageSub;

  AccessPlatform get _accessPlatform => accessPlatformFromFlags(
    isAndroid: system.isAndroid,
    isWindows: system.isWindows,
    isMacOS: system.isMacOS,
  );

  void _toggleExceptionRegion(AccessPresetRegion region) {
    setState(() {
      if (!_exceptionRegions.add(region)) {
        _exceptionRegions.remove(region);
      }
    });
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
        _served = true;
        _screenBase = previousScreens;
        // The filter list is a screen the owner works in, and the page after it points at the
        // first tile: sweep the strip back to its start while the list hides it, and put up the
        // hint that says what to do there.
        if (_steps[_index].number == 2) {
          tourResetTiles.value++;
          _showFilterHint();
        }
        // The server list is the routing rules in full; its symbols are worth a word before the
        // owner starts tapping servers.
        if (_steps[_index].number == 5) {
          _showServerListHint();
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

  /// Draws the hint over the filter list once it opens. The sheet's route is pushed after this
  /// page learns it opened, so the hint waits a frame and lands on top of the sheet.
  void _showFilterHint() {
    _removeFilterHint();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !_served ||
          _steps[_index].number != 2 ||
          _closingScreen ||
          _filterHint != null) return;
      final overlay = Overlay.of(context, rootOverlay: true);
      late final OverlayEntry entry;
      entry = OverlayEntry(
        builder: (_) => _FilterHint(
          text: context.appLocalizations.tutorialBody2Off,
          ok: _filterToggles >= 1,
          onOk: _closeScreen,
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
          _filterHint != null) return;
      final overlay = Overlay.of(context, rootOverlay: true);
      late final OverlayEntry entry;
      entry = OverlayEntry(
        builder: (_) => _FilterHint(
          text: context.appLocalizations.tutorialServerListHint,
          ok: _interactionGate.stage5Ok,
          onOk: _closeScreen,
        ),
      );
      _filterHint = entry;
      overlay.insert(entry);
    });
  }

  // Advance only when the route's completion updates the screen counters. Advancing
  // before that notification lets the previous screen's close affect the next step.
  //
  // The filter list belongs to the page navigator, while the server list is a
  // root destination. The page that opened either screen must close it.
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
    tourScrollLocked.value = false;
    _removeFilterHint();
    TutorialBus.last.removeListener(_onAction);
    tutorialTilePicked.removeListener(_onTilePicked);
    tutorialTileLesson.value = false;
    tutorialTilePicked.value = null;
    tutorialScreenOpened.removeListener(_onScreenChanged);
    tutorialScreenClosed.removeListener(_onScreenChanged);
    _follow?.cancel();
    _waitTimer?.cancel();
    _pageSub?.close();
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

  /// The owner has just done the thing this page asks for: the page closes itself.
  void _onAction() {
    commonPrint.log('_onAction: event=${TutorialBus.last.value} step=${_steps.isEmpty ? 'none' : _steps[_index].number} waiting=$_waiting mounted=$mounted');
    if (!mounted || _waiting || _steps.isEmpty) return;
    final step = _steps[_index];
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
        TutorialBus.last.value == TutorialEvent.pingAllStarted) {
      TutorialBus.last.value = null;
      _interactionGate.allServerPingRequested();
      _showStage7Servers();
      return;
    }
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
    // all count toward the same page. Three unlock OK; seven close the list automatically.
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

  /// A tile was selected on the tap/hold page. The card names the gesture that changes that
  /// filter: the hold when it was already on, the tap when it was off. Nothing has been
  /// switched yet, so this is not a state change and never counts toward the page.
  void _onTilePicked() {
    final pick = tutorialTilePicked.value;
    if (!mounted || pick == null || _steps.isEmpty) return;
    if (_steps[_index].number != 3) return;
    setState(() {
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
    _served = false;
    _confirmed = false;
    _screenBase = null;
    _closingScreen = false;
    _chipToggles = 0;
    _chipDoubleTaps = 0;
    _interactionGate.reset();
    _filterToggles = 0;
    _removeFilterHint();
    _chipScrolls = 0;
    _showingPings = false;
    _showingChips = false;
    tourScrollLocked.value = true;
    AppHaptics.tap();
    // The step is written down as it is reached: a tour cut off by a restart resumes here.
    ref.read(appSettingProvider.notifier).update((state) => state.copyWith(
      tutorialStep: _index + 1,
    ));
    if (_index + 1 >= _steps.length) {
      _finish();
      return;
    }
    setState(() => _index += 1);
    _syncTileLesson();
    _waitFor(_steps[_index]);
  }

  /// Accepted the exceptions page: the ticked smart-selection regions go into
  /// the exclusion list and access control is switched on, then leave the page.
  void _acceptExceptions() {
    final platform = _accessPlatform;
    final regions = _exceptionRegions.toSet();
    ref.read(vpnSettingProvider.notifier).update(
      (state) => state.copyWith(
        accessControlProps: withPresetRegionsAccepted(
          state.accessControlProps,
          platform,
          regions,
        ),
      ),
    );
    _next();
  }

  void _finish() {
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
    final box = tutorialKeys[effective]?.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    final origin = box.localToGlobal(Offset.zero);
    final full = origin & box.size;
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
    // While a screen the tour opened is up, the tour is not drawn at all: the owner reads the
    // screen first, and the page that follows is the one that says how to use it.
    if (_screens > 0) return const SizedBox.shrink();
    // No runnable engine means no page to teach; render nothing rather than index past the list.
    if (_steps.isEmpty) return const SizedBox.shrink();
    if (_served && _steps[_index].opensScreen) return const SizedBox.shrink();
    final step = _steps[_index];
    // PortalModeSwitch hides the bolt along with the mode switch when there is
    // only one mode. Keep a way forward without changing saved step indices.
    final size = MediaQuery.sizeOf(context);
    final screen = size;
    final padding = MediaQuery.paddingOf(context);
    final rect = _targetRect(step.target);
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
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          // The dim is painted but never touched, and the only things that catch a tap are the
          // four bands around the hole. The hole itself belongs to the real control underneath:
          // the tour asks the owner to press it, so it must be pressable.
          // While the mask is lifted the whole screen is left bare: the owner watches the chips
          // arrive, and nothing dims or swallows a tap over them.
          if (!_noMask) ...[
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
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
                          : null,
              // The bolt changes the lesson without a button. Only two real
              // row holds reveal the one OK that closes the server lesson.
              isLast: _index == _steps.length - 1 && step.number != 7,
              holdsMore:
                  (step.number == 1 && _showingChips) ||
                  (step.number == 7 && _showingPings && _interactionGate.stage7Ok),
              onExceptionsAccepted: step.number == tutorialExceptionsStep
                  ? _acceptExceptions
                  : null,
              options: step.number == tutorialExceptionsStep
                  ? [
                      for (final region in const [
                        AccessPresetRegion.russia,
                        AccessPresetRegion.china,
                      ])
                        _RegionCheckRow(
                          label: _regionLabel(context, region),
                          checked: _exceptionRegions.contains(region),
                          onTap: () => _toggleExceptionRegion(region),
                        ),
                    ]
                  : null,
              onNext: _next,
            ),
            ),
          ),
          // The first page alone offers a quiet way out: a small close in the corner ends the
          // tour, so a returning owner is not marched through it again.
          if (_index == 0)
            Positioned(
              top: 0,
              right: 0,
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Material(
                    color: Colors.black.withValues(alpha: 0.45),
                    shape: const CircleBorder(),
                    child: IconButton(
                      icon: const Icon(Icons.close, color: Colors.white, size: 18),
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
    this.bodyOverride,
    this.maxHeight,
    this.isLast = false,
    this.holdsMore = false,
    this.onExceptionsAccepted,
    this.options,
  });

  final TutorialStep step;
  final String? bodyOverride;
  final double? maxHeight;
  final bool isLast;
  final bool holdsMore;
  final VoidCallback? onExceptionsAccepted;
  final List<Widget>? options;
  final int index;
  final int total;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // A fixed height, not a maximum: the row it sits in gives it `cardSpace`, and a column that
    // only says "at most" lets a long page grow past it, over the control the page explains. The
    // page scrolls inside this box; the buttons sit outside the scroll.
    return Container(
      constraints: BoxConstraints(maxHeight: maxHeight ?? double.infinity),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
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
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            step.title(context.appLocalizations),
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text(
            bodyOverride ?? step.body(context.appLocalizations),
            style: theme.textTheme.bodyMedium?.copyWith(height: 1.35),
          ),
          if (options != null) ...[
            const SizedBox(height: 8),
            ...options!,
          ],
          if (step.pictures.isNotEmpty) ...[
            const SizedBox(height: 12),
            SizedBox(
              height: 190,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: step.pictures.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) => ClipRRect(
                  borderRadius: BorderRadius.circular(12),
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
          // The gesture is the way forward on every page; no Skip. The last page, and the two
          // gesture pages that let the owner stop early, carry a plain OK.
          Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              if (step.number == tutorialExceptionsStep) ...[
                TextButton(
                  onPressed: onNext,
                  child: Text(context.appLocalizations.later),
                ),
                FilledButton(
                  onPressed: onExceptionsAccepted,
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
  const _FilterHint({required this.text, required this.ok, required this.onOk});

  final String text;
  final bool ok;
  final VoidCallback onOk;

  /// The hint's words, with a line prefixed by `§` drawn as a small footnote — the legend's
  /// main points read at a glance, the fine print under them stays out of the way.
  TextSpan _bodySpan(ThemeData theme) {
    final normal = theme.textTheme.bodyMedium?.copyWith(height: 1.35);
    final small = theme.textTheme.labelSmall?.copyWith(
      height: 1.3,
      color: theme.colorScheme.onSurfaceVariant,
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
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const IgnorePointer(child: SizedBox.expand()),
          SafeArea(
            child: Align(
              // The hint hangs in the lower quarter, not flush with the bottom: the list runs
              // under it and the OK window must not cover the bottom rows the owner is reading.
              alignment: const Alignment(0, 0.72),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Material(
                  color: theme.colorScheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(20),
                  elevation: 8,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text.rich(
                          _bodySpan(theme),
                        ),
                        if (ok) ...[
                          const SizedBox(height: 10),
                          // Centred, not pushed to an edge: one small window that holds its
                          // message and its OK, no wider than its own words.
                          FilledButton(
                            onPressed: onOk,
                            child: Text(context.appLocalizations.tutorialOk),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The dimmed screen with a rounded hole in it.
class _HolePainter extends CustomPainter {
  const _HolePainter({required this.hole, required this.color});

  final Rect? hole;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final outer = Path()..addRect(Offset.zero & size);
    if (hole == null) {
      canvas.drawPath(outer, Paint()..color = color);
      return;
    }
    final inner = Path()
      ..addRRect(RRect.fromRectAndRadius(hole!, const Radius.circular(18)));
    canvas.drawPath(
      Path.combine(PathOperation.difference, outer, inner),
      Paint()..color = color,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(hole!, const Radius.circular(18)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xFF00F5A0),
    );
    _arrow(canvas, size, hole!);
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
      oldDelegate.hole != hole || oldDelegate.color != color;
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
  tourSimulatesSimple.value = true;
  // A press made before the tour opened (the owner switched to the simple portal, or any
  // control fired an event) left `last` holding it. `ValueNotifier` only notifies on change,
  // so the tour's own switch press would then be a silent no-op. Forget it so that press is heard.
  TutorialBus.last.value = null;
  // The tour teaches the network mode from the simple portal, so the switch must sit on the
  // simple mode before the tour opens — whatever launched the tour (the first run or the
  // settings item). Forced here, in the one shared entry point, and the `tourSimulatesSimple`
  // flag keeps a `noglobal` panel from pushing the rule mode back over it mid-tour.
  if (fromStep == 0) {
    final container = ProviderScope.containerOf(context, listen: false);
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




/// A tappable checkbox row used by the exceptions page of the tour.
class _RegionCheckRow extends StatelessWidget {
  const _RegionCheckRow({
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
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              checked ? Icons.check_box : Icons.check_box_outline_blank,
              size: 22,
              color: checked
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 8),
            Text(label, style: theme.textTheme.bodyMedium),
          ],
        ),
      ),
    );
  }
}
