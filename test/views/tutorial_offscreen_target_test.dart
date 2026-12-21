// The tour must keep its card and actions reachable when the control it
// explains has been scrolled off the visible, safe part of the screen.
//
//   flutter test test/views/tutorial_offscreen_target_test.dart

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/portal_feed.dart' show FeedStrikes;
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/app_glyphs.dart';
import 'package:fl_clash/ui/icons/glyph.dart';
import 'package:fl_clash/views/access.dart';
import 'package:fl_clash/views/dashboard/hero.dart' show tourScrollLocked;
import 'package:fl_clash/views/dashboard/portal_controls.dart'
    show portalAvailabilityProvider;
import 'package:fl_clash/views/tutorial/portal_tutorial.dart';
import 'package:fl_clash/views/tutorial/tutorial_bus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/test_app.dart';

const _screen = Size(430, 920);
const _safePadding = EdgeInsets.only(top: 32, bottom: 24);
const _safeViewport = Rect.fromLTRB(0, 32, 430, 896);

class _TestSystemAction extends SystemAction {
  @override
  Future<List<Package>> getPackages() async => ref.read(packagesProvider);

  @override
  Future<bool> isInstalledAppsPermissionGranted() async => true;

  @override
  Future<bool> requestInstalledAppsPermission() async => true;
}

NavigationItem _navItem(PageLabel label, Glyph glyph) => NavigationItem(
  glyph: glyph,
  label: label,
  builder: (_) => const SizedBox.shrink(),
);

ProviderContainer _container() {
  final container = ProviderContainer(
    overrides: [
      systemActionProvider.overrideWith(_TestSystemAction.new),
      portalAvailabilityProvider.overrideWith(
        (ref) => (
          engine: (available: true, strikes: const FeedStrikes(), reason: ''),
          xray: (available: true, strikes: const FeedStrikes(), reason: ''),
        ),
      ),
      navigationStateProvider.overrideWithValue(
        NavigationState(
          pageLabel: PageLabel.dashboard,
          navigationItems: [
            _navItem(PageLabel.dashboard, AppGlyphs.dashboard),
            _navItem(PageLabel.access, AppGlyphs.appsList),
          ],
          viewMode: ViewMode.mobile,
          locale: null,
          currentIndex: 0,
        ),
      ),
    ],
  );
  container.read(packagesProvider.notifier).value = const [
    Package(
      packageName: 'com.example.browser',
      label: 'Browser',
      system: false,
      internet: true,
      lastUpdateTime: 0,
    ),
  ];
  return container;
}

class _TourHost extends ConsumerWidget {
  const _TourHost({required this.controller});

  final ScrollController controller;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = ref.watch(currentPageLabelProvider);
    if (page == PageLabel.access) {
      return const Scaffold(body: SafeArea(child: AccessView()));
    }
    return _host(controller);
  }
}

int _exceptionsIndex() {
  final visible = tutorialStepsFor(isAndroid: true, engineAvailable: true);
  return visible.indexWhere((step) => step.number == tutorialExceptionsStep);
}

Widget _host(ScrollController controller) {
  return Scaffold(
    body: SingleChildScrollView(
      controller: controller,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 220),
          SizedBox(
            height: 48,
            child: Center(
              child: SizedBox(
                width: 48,
                height: 48,
                child: IconButton(
                  key: tutorialKeys[TutorialTarget.accessControl],
                  onPressed: () {},
                  icon: const Icon(Icons.apps),
                ),
              ),
            ),
          ),
          const SizedBox(height: 1600),
        ],
      ),
    ),
  );
}

Future<void> _pumpTour(
  WidgetTester tester, {
  required ProviderContainer container,
  required ScrollController controller,
  required VoidCallback onDone,
  double textScale = 1.0,
}) async {
  globalState.container = container;
  tester.view.physicalSize = _screen;
  tester.view.devicePixelRatio = 1.0;
  tester.view.padding = const FakeViewPadding(top: 32, bottom: 24);
  tester.view.viewPadding = const FakeViewPadding(top: 32, bottom: 24);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: TestApp(
        locale: const Locale('en'),
        homeBuilder: (child) => MediaQuery(
          data: MediaQueryData(
            size: _screen,
            padding: _safePadding,
            viewPadding: _safePadding,
            devicePixelRatio: 1.0,
            textScaler: TextScaler.linear(textScale),
          ),
          child: child,
        ),
        child: Stack(
          children: [
            _TourHost(controller: controller),
            PortalTutorial(fromStep: _exceptionsIndex(), onDone: onDone),
          ],
        ),
      ),
    ),
  );
  await tester.pump(const Duration(seconds: 1));
}

Rect _targetRect() {
  final box = tutorialKeys[TutorialTarget.accessControl]?.currentContext
      ?.findRenderObject();
  expect(box, isA<RenderBox>(), reason: 'Access target must be mounted');
  final renderBox = box! as RenderBox;
  expect(renderBox.hasSize, isTrue);
  return renderBox.localToGlobal(Offset.zero) & renderBox.size;
}

void _expectInsideSafeViewport(Rect rect, String label) {
  expect(
    rect.left >= _safeViewport.left - 0.5 &&
        rect.top >= _safeViewport.top - 0.5 &&
        rect.right <= _safeViewport.right + 0.5 &&
        rect.bottom <= _safeViewport.bottom + 0.5,
    isTrue,
    reason:
        '$label must stay inside the safe viewport '
        '($_safeViewport); got $rect',
  );
}

Future<void> _shrink(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 1));
}

void main() {
  setUp(() {
    tutorialScreenOpened.value = 0;
    tutorialScreenClosed.value = 0;
    tutorialScreenCloser = null;
    tutorialAccessLessonActive.value = false;
    tourSimulatesSimple.value = false;
    tourScrollLocked.value = false;
    tourResetTiles.value = 0;
    TutorialBus.last.value = null;
    tutorialTileLesson.value = false;
    tutorialTilePicked.value = null;
  });

  tearDown(() {
    system.setAndroidForTesting(null);
    tutorialScreenOpened.value = 0;
    tutorialScreenClosed.value = 0;
    tutorialScreenCloser = null;
    tutorialAccessLessonActive.value = false;
    tourSimulatesSimple.value = false;
    tourScrollLocked.value = false;
    tourResetTiles.value = 0;
    TutorialBus.last.value = null;
    tutorialTileLesson.value = false;
    tutorialTilePicked.value = null;
  });

  testWidgets(
    'exceptions actions stay tappable when Access is scrolled above the screen',
    (tester) async {
      system.setAndroidForTesting(true);
      final container = _container();
      addTearDown(container.dispose);
      final settingsSub = container.listen(appSettingProvider, (_, _) {});
      addTearDown(settingsSub.close);
      final vpnSub = container.listen(vpnSettingProvider, (_, _) {});
      addTearDown(vpnSub.close);
      final controller = ScrollController();
      addTearDown(controller.dispose);
      var done = 0;

      await _pumpTour(
        tester,
        container: container,
        controller: controller,
        onDone: () => done++,
      );
      expect(find.text('Adding exceptions'), findsOneWidget);

      // A real scroll moves the Access button completely above the viewport,
      // the way the stage-7 ping reveal leaves the dashboard behind.
      controller.jumpTo(520);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));

      final target = _targetRect();
      expect(
        target.bottom,
        lessThan(0),
        reason: 'fixture: Access must sit above the screen, got $target',
      );

      final card = find.byKey(tutorialCardKey);
      expect(card, findsOneWidget);
      final cardRect = tester.getRect(card);
      _expectInsideSafeViewport(cardRect, 'Card');
      expect(
        cardRect.overlaps(target),
        isFalse,
        reason: 'the card must not cover the control it explains',
      );

      final later = find.widgetWithText(TextButton, 'Later');
      final add = find.widgetWithText(FilledButton, 'Add');
      expect(later, findsOneWidget);
      expect(add, findsOneWidget);
      final laterRect = tester.getRect(later);
      final addRect = tester.getRect(add);
      _expectInsideSafeViewport(laterRect, 'Later');
      _expectInsideSafeViewport(addRect, 'Add');

      final stepBefore = container.read(appSettingProvider).tutorialStep;
      // Tap the real button; it enters the real Access screen first and must
      // not advance to Android's final tile page yet.
      await tester.tap(later);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.byType(AccessView), findsOneWidget);
      expect(done, 0);
      expect(find.text('Tile in the shade'), findsNothing);
      expect(find.byKey(tutorialCardKey), findsNothing);
      expect(container.read(appSettingProvider).tutorialStep, stepBefore);

      final accessOk = find.widgetWithText(FilledButton, 'OK');
      expect(accessOk, findsOneWidget);
      await tester.tap(accessOk);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(done, 0);
      expect(find.text('Tile in the shade'), findsOneWidget);
      expect(find.text('9 of 9'), findsOneWidget);
      var settings = container.read(appSettingProvider);
      expect(settings.tutorialStep, 8);
      expect(settings.tutorialSeen, isFalse);

      final ok = find.widgetWithText(FilledButton, 'OK');
      expect(ok, findsOneWidget);
      _expectInsideSafeViewport(tester.getRect(ok), 'OK');
      await tester.tap(ok);
      await tester.pump();

      settings = container.read(appSettingProvider);
      expect(done, 1);
      expect(settings.tutorialSeen, isTrue);
      expect(settings.tutorialVersion, tutorialVersion);
      expect(settings.tutorialStep, 0);

      await _shrink(tester);
    },
  );

  testWidgets(
    'partially offscreen target with large text keeps actions safe and scrollable',
    (tester) async {
      system.setAndroidForTesting(true);
      final container = _container();
      addTearDown(container.dispose);
      final settingsSub = container.listen(appSettingProvider, (_, _) {});
      addTearDown(settingsSub.close);
      final vpnSub = container.listen(vpnSettingProvider, (_, _) {});
      addTearDown(vpnSub.close);
      final controller = ScrollController();
      addTearDown(controller.dispose);

      await _pumpTour(
        tester,
        container: container,
        controller: controller,
        onDone: () {},
        textScale: 3.0,
      );
      expect(find.text('Adding exceptions'), findsOneWidget);

      // Leave only a sliver of Access visible at the top edge, under the
      // status-bar inset, while the page text is at its largest scale.
      controller.jumpTo(266);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));

      final target = _targetRect();
      expect(
        target.top < 0 && target.bottom > 0,
        isTrue,
        reason: 'fixture: Access must be partially offscreen, got $target',
      );
      expect(tester.takeException(), isNull);

      final card = find.byKey(tutorialCardKey);
      expect(card, findsOneWidget);
      final cardRect = tester.getRect(card);
      _expectInsideSafeViewport(cardRect, 'Card');
      expect(
        cardRect.overlaps(target),
        isFalse,
        reason: 'the card must not cover the control it explains',
      );
      expect(
        find.descendant(of: card, matching: find.byType(SingleChildScrollView)),
        findsOneWidget,
        reason: 'the body stays scrollable inside the card',
      );

      final later = find.widgetWithText(TextButton, 'Later');
      final add = find.widgetWithText(FilledButton, 'Add');
      expect(later, findsOneWidget);
      expect(add, findsOneWidget);
      _expectInsideSafeViewport(tester.getRect(later), 'Later');
      _expectInsideSafeViewport(tester.getRect(add), 'Add');
      expect(tester.takeException(), isNull);

      await _shrink(tester);
    },
  );
}
