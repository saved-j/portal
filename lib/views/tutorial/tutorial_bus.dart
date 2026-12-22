import 'package:flutter/widgets.dart';

/// What the tour is waiting for, fired by the widget that actually does it.
///
/// The tour does not press anything on the owner's behalf and does not guess from state alone:
/// the button says when it was pressed, the switch says when it moved. A tour that closed its
/// page because a value changed in the background would be teaching the owner that the value
/// changes by itself.
enum TutorialEvent {
  modeChanged,
  filtersOpened,
  chipHeld,
  chipActivated,
  chipDoubleTapped,
  labelTapped,
  started,
  pingAllStarted,
  pingPeriodOpened,
  pingPeriodClosed,
  pingRowHeld,
  filterToggled,
  chipScrolled,
  // The Portals list is one page but four ways of touching it: a filter's power
  // switch, its expand/collapse, its group ping, and picking a server inside it.
  filterExpanded,
  groupPinged,
  serverSelected,
}

/// The one channel between a control and the tour.
final class TutorialBus {
  TutorialBus._();

  static final ValueNotifier<TutorialEvent?> last = ValueNotifier<TutorialEvent?>(null);

  static void fire(TutorialEvent event) => last.value = event;
}

/// A page that opened a full screen says so, and says when that screen is gone.
///
/// The tour hides while the screen is up: a card and a hole over a page the owner must read is
/// in the way of what the same page is teaching. The counter, not a flag: two screens can be
/// pushed in a row and the tour comes back only after the last one.
final tutorialScreenOpened = ValueNotifier<int>(0);
final tutorialScreenClosed = ValueNotifier<int>(0);

/// How the tour leaves the screen the current page opened.
///
/// The tour cannot close it itself: on a desktop every page of the shell owns a Navigator, so
/// the filter list is a route on the dashboard's navigator and not on the window's — the one the
/// tour is drawn in — and the server list is a root destination that has no route to pop at all.
/// The page that opens a screen hands its own way out with the push, and clears it on the way
/// back, so the tour's OK and the back button end in the same place.
VoidCallback? tutorialScreenCloser;

void tutorialScreenPushed([VoidCallback? close]) {
  tutorialScreenCloser = close;
  tutorialScreenOpened.value++;
}

void tutorialScreenPopped() {
  tutorialScreenCloser = null;
  tutorialScreenClosed.value++;
}

/// The tour asks the tile strip to return to its start. The owner sweeps the tiles on the first
/// page, and the page after the filter list points at the first tile — which a swept strip has
/// left off-screen. Bumped, not toggled, so two requests in a row still scroll.
final tourResetTiles = ValueNotifier<int>(0);

/// True while a tour is up. The first page simulates the simple mode so the owner can turn the
/// network on himself, so a panel that forbids the global mode (`noglobal`) must not push the
/// rule mode back over it mid-lesson.
final tourSimulatesSimple = ValueNotifier<bool>(false);

/// True while the owner hot-switches the portal mode. The switch changes the mode and then
/// stops the tunnel itself; the VPN-options watcher that normally offers a "config changed,
/// restart" tip must hold its tongue while that one transaction runs, or the owner sees a
/// restart prompt the very switch he is making already answers.
final portalModeSwitching = ValueNotifier<bool>(false);

/// True while the tour's exceptions lesson is open on the real Access page.
///
/// The Access screen reads this to draw its own non-dimming lesson banner:
/// explanations and the China/Russia smart-selection offers live on the page,
/// not in an overlay that would cover the app list or the Allow selector.
final tutorialAccessLessonActive = ValueNotifier<bool>(false);

/// A real control inside a screen the tour opened that it can spotlight.
///
/// The tour never paints a copy of a lesson control: it frames the actual widget
/// registered here. The switch and power handlers stay the production handlers.
enum TutorialScreenTarget { filterVisibilitySwitch, portalPowerButton }

/// Registry of real screen controls the tour may point at.
///
/// Controls register the [GlobalKey] attached to their real hitbox and drop it
/// when they are disposed or no longer eligible. The tour chooses among the
/// currently visible entries by geometry, never by a filter name, and measures
/// the live [RenderBox] every frame so scrolling moves or replaces the cutout.
final class TutorialSpotlightRegistry extends ChangeNotifier {
  final Map<TutorialScreenTarget, Map<Object, GlobalKey>> _keys = {
    for (final target in TutorialScreenTarget.values) target: <Object, GlobalKey>{},
  };

  void register(TutorialScreenTarget target, Object id, GlobalKey key) {
    final entries = _keys[target]!;
    if (identical(entries[id], key)) return;
    entries[id] = key;
    notifyListeners();
  }

  void unregister(TutorialScreenTarget target, Object id, GlobalKey key) {
    final entries = _keys[target]!;
    if (!identical(entries[id], key)) return;
    entries.remove(id);
    notifyListeners();
  }

  List<GlobalKey> keysOf(TutorialScreenTarget target) =>
      List<GlobalKey>.unmodifiable(_keys[target]!.values);
}

final tutorialSpotlightRegistry = TutorialSpotlightRegistry();
