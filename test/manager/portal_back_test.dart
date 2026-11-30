import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/manager/hotkey_manager.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Window implements WindowPort {
  int hidden = 0;
  int exited = 0;
  @override
  Future<void> hide() async { hidden++; }
  @override
  void forceExit() { exited++; }
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  for (final page in [PageLabel.dashboard, PageLabel.tools, PageLabel.proxies]) {
    testWidgets('Escape backs out of $page without exiting the client', (tester) async {
      final window = _Window();
      final container = ProviderContainer(overrides: [safeModeProvider.overrideWithValue(true)]);
      globalState.container = container;
      final previousWindow = windowPort;
      windowPort = window;
      addTearDown(() { container.dispose(); windowPort = previousWindow; });
      container.read(currentPageLabelProvider.notifier).toPage(page);
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          navigatorKey: globalState.navigatorKey,
          builder: (_, child) => HotKeyManager(child: child!),
          home: const Scaffold(body: Focus(autofocus: true, child: Text('Home'))),
        ),
      ));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(window.exited, 0);
      expect(container.read(currentPageLabelProvider), PageLabel.dashboard);
      expect(window.hidden, page == PageLabel.dashboard ? 1 : 0);
      expect(find.text('Home'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
