import 'package:fl_clash/common/system.dart' show system;
import 'package:fl_clash/core/controller.dart';
import 'package:fl_clash/core/interface.dart';
import 'package:fl_clash/core/portal_feed.dart' show FeedStrikes;
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/dashboard/portal_controls.dart';
import 'package:fl_clash/views/tutorial/portal_tutorial.dart';
import 'package:fl_clash/views/tutorial/tutorial_bus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/test_app.dart';
import '../../helpers/test_profiles.dart';

Group group(String name) => Group(
  type: GroupType.Selector,
  name: name,
  hidden: false,
  now: 'Server $name',
  all: [Proxy(name: 'Server $name', type: 'ss')],
);

class _NoCoreSetupAction extends SetupAction {
  @override
  Future<bool> setRunning(bool running, {bool initialize = false}) async {
    return false;
  }
}

class _MockCore extends Mock implements CoreHandlerInterface {}

void main() {
  bool chipHasFocus(String name) {
    final focused = FocusManager.instance.primaryFocus?.context;
    return focused != null && find.descendant(of: find.ancestor(
      of: find.byElementPredicate((element) => element == focused),
      matching: find.byType(ChoiceChip),
    ), matching: find.text(name)).evaluate().isNotEmpty;
  }

  testWidgets('TV arrows traverse filter, wrapped tiles and palette', (tester) async {
    system.setTVForTesting(true);
    addTearDown(() => system.setTVForTesting(false));
    tester.view.physicalSize = const Size(390, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final profile = Profile.normal(url: 'https://example.invalid/tv');
    final container = ProviderContainer(overrides: [
      profilesProvider.overrideWith(() => TestProfiles([profile])),
      currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
      groupsProvider.overrideWithValue([
        group('Alpha'), group('Beta'), group('Gamma'), group('Delta'),
      ]),
      portalAvailabilityProvider.overrideWith((ref) => (
        engine: (available: true, strikes: const FeedStrikes(), reason: ''),
        xray: (available: true, strikes: const FeedStrikes(), reason: ''),
      )),
    ]);
    addTearDown(container.dispose);
    globalState.container = container;
    container.read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.rule));
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const TestApp(locale: Locale('en'), child: Scaffold(body: PortalFilterStrip())),
    ));
    await tester.pumpAndSettle();

    final strip = find.byKey(tutorialKeys[TutorialTarget.chipStrip]!);
    expect(find.descendant(of: strip, matching: find.byType(SingleChildScrollView)), findsNothing);
    expect(find.ancestor(of: strip, matching: find.byType(SingleChildScrollView)), findsNothing);
    expect(tester.getTopLeft(find.text('Alpha')).dy,
        lessThan(tester.getTopLeft(find.text('Delta')).dy));

    final filter = find.byKey(tutorialKeys[TutorialTarget.filters]!);
    Focus.of(tester.element(filter)).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(chipHasFocus('Alpha'), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump();
    expect(container.read(portalBypassProvider)['Alpha'], 'Server Alpha');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(chipHasFocus('Beta'), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(chipHasFocus('Gamma'), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(chipHasFocus('Delta'), isTrue);
    Focus.of(tester.element(filter)).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(chipHasFocus('Beta'), isTrue);
    final before = container.read(portalDisplayProvider);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    final palette = find.byKey(const ValueKey('tv-tile-appearance'));
    expect(Focus.of(tester.element(find.descendant(of: palette, matching: find.byType(GlyphIcon)).first)).hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump();
    expect(container.read(portalDisplayProvider), isNot(before));

    Focus.of(tester.element(filter)).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump(const Duration(milliseconds: 350));
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    expect(navigator.canPop(), isTrue);
    navigator.pop();
    await tester.pump();
    Focus.of(tester.element(find.text('Alpha'))).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(container.read(portalBypassProvider).containsKey('Alpha'), isFalse);
  });

  testWidgets('TV wrench opens the existing period dialog in Simple mode', (tester) async {
    system.setTVForTesting(true);
    addTearDown(() => system.setTVForTesting(false));
    final profile = Profile.normal(url: 'https://example.invalid/simple');
    final container = ProviderContainer(overrides: [
      profilesProvider.overrideWith(() => TestProfiles([profile])),
      currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
      portalAvailabilityProvider.overrideWith((ref) => (
        engine: (available: true, strikes: const FeedStrikes(), reason: ''),
        xray: (available: true, strikes: const FeedStrikes(), reason: ''),
      )),
    ]);
    addTearDown(container.dispose);
    globalState.container = container;
    container.read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.global));
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const TestApp(locale: Locale('en'), child: Scaffold(body: PortalModeSwitch())),
    ));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('tv-auto-ping-period')));
    await tester.pump();
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('TV lightning reaches period and server row reaches its test', (tester) async {
    system.setTVForTesting(true);
    addTearDown(() => system.setTVForTesting(false));
    tester.view.physicalSize = const Size(900, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    registerFallbackValue(Duration.zero);
    final core = _MockCore();
    when(() => core.asyncTestDelay(any(), any(), any())).thenAnswer(
      (invocation) async => Delay(
        url: invocation.positionalArguments[0] as String,
        name: invocation.positionalArguments[1] as String,
        value: 42,
      ),
    );
    final profile = Profile.normal(url: 'https://example.invalid/tv-actions');
    final container = ProviderContainer(overrides: [
      coreHandlerProvider.overrideWithValue(CoreController.scoped(core)),
      profilesProvider.overrideWith(() => TestProfiles([profile])),
      currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
      groupsProvider.overrideWithValue([group('Alpha')]),
      setupActionProvider.overrideWith(_NoCoreSetupAction.new),
      portalAvailabilityProvider.overrideWith((ref) => (
        engine: (available: true, strikes: const FeedStrikes(), reason: ''),
        xray: (available: true, strikes: const FeedStrikes(), reason: ''),
      )),
    ]);
    addTearDown(container.dispose);
    globalState.container = container;
    container.read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.rule));
    container.read(portalGroupProvider.notifier).pick('Alpha');
    container.read(portalEngineRowsProvider.notifier)
        .remember(profileId: '${profile.id}', group: group('Alpha'));
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const TestApp(locale: Locale('en'), child: Scaffold(body: Column(children: [
        PortalModeSwitch(), PortalServerList(showFilterStrip: false),
      ]))),
    ));
    await tester.pumpAndSettle();

    final lightning = find.byKey(tutorialKeys[TutorialTarget.autoPing]!);
    final wrench = find.byKey(const ValueKey('tv-auto-ping-period'));
    expect(wrench, findsOneWidget);
    Focus.of(tester.element(find.descendant(of: lightning, matching: find.byType(GlyphIcon)).first)).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(Focus.of(tester.element(find.descendant(of: wrench, matching: find.byType(GlyphIcon)).first)).hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump();
    expect(find.byType(AlertDialog), findsOneWidget);
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.pop();
    await tester.pump();

    final row = find.text('Server Alpha').first;
    Focus.of(tester.element(row)).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    final bolt = find.byKey(const ValueKey('tv-server-test-Server Alpha'));
    expect(bolt, findsOneWidget);
    expect(Focus.of(tester.element(find.descendant(of: bolt, matching: find.byType(GlyphIcon)).first)).hasFocus, isTrue);
    TutorialBus.last.value = null;
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump();
    verify(() => core.asyncTestDelay(any(), 'Server Alpha', any())).called(1);
    expect(TutorialBus.last.value, TutorialEvent.pingRowHeld);
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });
}
