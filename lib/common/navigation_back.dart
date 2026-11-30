import 'package:flutter/widgets.dart';
import '../enum/enum.dart';
import '../providers/providers.dart';
import '../state.dart';
import 'app_ports.dart';
import 'provider_reader.dart';
import 'system.dart';

/// Kept-alive desktop destinations each own a nested Navigator.
final portalPageNavigators = <PageLabel, GlobalKey<NavigatorState>>{};
GlobalKey<NavigatorState> portalPageNavigator(PageLabel page) =>
    portalPageNavigators.putIfAbsent(page, GlobalKey<NavigatorState>.new);

/// Back never pops the desktop application's root route.
Future<void> portalBack(ProviderReader read) async {
  final root = globalState.navigatorKey.currentState;
  if (root != null && root.canPop()) {
    await root.maybePop(); // Includes dialogs and local history (search/menus).
    return;
  }
  final page = read(currentPageLabelProvider);
  final nested = portalPageNavigators[page]?.currentState;
  if (nested != null && await nested.maybePop()) return;
  if (page != PageLabel.dashboard) {
    read(currentPageLabelProvider.notifier).toPage(PageLabel.dashboard);
    return;
  }
  if (system.isDesktop) {
    await windowPort?.hide(); // Do not close the core, child, tray or process.
  }
}
