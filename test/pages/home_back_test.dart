import 'package:fl_clash/common/app_ports.dart';
import 'package:fl_clash/common/system.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/pages/home.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/test_app.dart';

class _BackSystemAction extends SystemAction {
  final List<bool> closeRequests;

  _BackSystemAction(this.closeRequests);

  @override
  void build() {}

  @override
  Future<void> handleClose([bool exit = true]) async {
    closeRequests.add(exit);
  }
}

class _BackWindowPort implements WindowPort {
  int hidden = 0;
  int exited = 0;

  @override
  Future<void> hide() async {
    hidden++;
  }

  @override
  void forceExit() {
    exited++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  Future<ProviderContainer> pumpHomeBack(
    WidgetTester tester, {
    required bool isTV,
    required List<bool> closeRequests,
    PageLabel page = PageLabel.dashboard,
  }) async {
    final container = ProviderContainer(
      overrides: [
        navigationItemsStateProvider.overrideWithValue(
          NavigationItemsState(
            value: [
              NavigationItem(
                glyph: AppGlyphs.dashboard,
                label: PageLabel.dashboard,
                builder: (_) => const SizedBox.shrink(),
              ),
              NavigationItem(
                glyph: AppGlyphs.settings,
                label: PageLabel.tools,
                builder: (_) => const SizedBox.shrink(),
              ),
            ],
          ),
        ),
        systemActionProvider.overrideWith(
          () => _BackSystemAction(closeRequests),
        ),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    container.read(currentPageLabelProvider.notifier).toPage(page);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TestApp(
          child: HomeBackScopeContainer(
            isTV: isTV,
            child: const Scaffold(body: Text('Home')),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets('TV Back at the dashboard minimizes without requesting exit', (
    tester,
  ) async {
    final closeRequests = <bool>[];
    final container = await pumpHomeBack(
      tester,
      isTV: true,
      closeRequests: closeRequests,
    );
    expect(container.read(appSettingProvider).minimizeOnExit, isFalse);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(closeRequests, [false]);
  });

  testWidgets('TV Back from another page returns to the dashboard first', (
    tester,
  ) async {
    final closeRequests = <bool>[];
    final container = await pumpHomeBack(
      tester,
      isTV: true,
      closeRequests: closeRequests,
      page: PageLabel.tools,
    );

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(container.read(currentPageLabelProvider), PageLabel.dashboard);
    expect(closeRequests, isEmpty);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(closeRequests, [false]);
  });

  testWidgets('Android Back on the dashboard minimizes without requesting exit', (
    tester,
  ) async {
    system.setAndroidForTesting(true);
    addTearDown(() => system.setAndroidForTesting(null));
    final closeRequests = <bool>[];
    await pumpHomeBack(tester, isTV: false, closeRequests: closeRequests);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(closeRequests, [false]);
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('Android Back from another page returns to the dashboard first', (
    tester,
  ) async {
    system.setAndroidForTesting(true);
    addTearDown(() => system.setAndroidForTesting(null));
    final closeRequests = <bool>[];
    final container = await pumpHomeBack(
      tester,
      isTV: false,
      closeRequests: closeRequests,
      page: PageLabel.tools,
    );

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(container.read(currentPageLabelProvider), PageLabel.dashboard);
    expect(closeRequests, isEmpty);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(closeRequests, [false]);
  });

  testWidgets('one system Back on the desktop dashboard hides only once', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final window = _BackWindowPort();
    final previousWindow = windowPort;
    windowPort = window;
    addTearDown(() => windowPort = previousWindow);
    final container = ProviderContainer(overrides: [
      safeModeProvider.overrideWithValue(true),
      navigationItemsStateProvider.overrideWithValue(
        NavigationItemsState(value: [
          NavigationItem(
            glyph: AppGlyphs.dashboard,
            label: PageLabel.dashboard,
            builder: (_) => const Text('Home'),
          ),
          NavigationItem(
            glyph: AppGlyphs.settings,
            label: PageLabel.tools,
            builder: (_) => const Text('Settings'),
          ),
        ]),
      ),
    ]);
    addTearDown(container.dispose);
    globalState.container = container;
    container.read(viewSizeProvider.notifier).value = const Size(1200, 800);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const TestApp(child: HomePage()),
    ));
    await tester.pumpAndSettle();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(window.hidden, 1);
    expect(window.exited, 0);
    expect(find.text('Home'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('TV Back dismisses an open route before minimizing', (
    tester,
  ) async {
    final closeRequests = <bool>[];
    await pumpHomeBack(tester, isTV: true, closeRequests: closeRequests);
    final context = tester.element(find.text('Home'));
    Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const Scaffold(body: Text('Details'))),
    );
    await tester.pumpAndSettle();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('Details'), findsNothing);
    expect(find.text('Home'), findsOneWidget);
    expect(closeRequests, isEmpty);
  });
}
