import 'dart:async';
import 'package:fl_clash/common/app_ports.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/ui/icons/app_glyphs.dart';
import 'package:fl_clash/views/views.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fl_clash/providers/providers.dart';

/// Whether `label` is one of the window's own destinations: switching to it replaces the page
/// instead of pushing a route, so there is nothing above the page to pop afterwards.
bool isRootDestination(WidgetRef ref, PageLabel label) => ref
    .read(navigationStateProvider)
    .navigationItems
    .any((item) => item.label == label);

/// How a caller leaves the screen `openRootDestination` opened for it.
///
/// A pushed destination is popped where it was pushed — the caller's own navigator, which on a
/// desktop is the page's, not the window's. A root destination replaced the page, so the way back
/// is the dashboard the caller came from.
VoidCallback closeRootDestination(
  BuildContext context,
  WidgetRef ref,
  PageLabel label,
) {
  // Decided when the close runs: the caller may sit above every navigator (the
  // tour overlay), and a route can be pushed above it after this is wired up.
  return () {
    final navigator = Navigator.maybeOf(context);
    // A route pushed on top of this context closes itself, even when the same
    // label is also a sidebar destination (a pushed Access page must pop, not
    // replace the root page underneath it).
    if (navigator != null && navigator.canPop()) {
      navigator.pop();
      return;
    }
    if (isRootDestination(ref, label)) {
      ref.read(currentPageLabelProvider.notifier).toPage(PageLabel.dashboard);
      return;
    }
    navigator?.pop();
  };
}

/// Reuse an existing desktop destination; retain the phone's route/back stack.
Future<void> openRootDestination(
  BuildContext context,
  WidgetRef ref,
  PageLabel label,
  WidgetBuilder builder,
) {
  final root = isRootDestination(ref, label);
  if (root) {
    final done = Completer<void>();
    late final ProviderSubscription<PageLabel> subscription;
    subscription = ref.listenManual(currentPageLabelProvider, (_, next) {
      if (next == label) return;
      subscription.close();
      if (!done.isCompleted) done.complete();
    });
    ref.read(currentPageLabelProvider.notifier).toPage(label);
    return done.future;
  }
  return Navigator.of(context).push<void>(MaterialPageRoute(builder: builder));
}

class Navigation implements NavigationPort {
  static Navigation? _instance;

  @override
  List<NavigationItem> getItems({
    bool openLogs = false,
    bool hasProxies = false,
    bool portalNetwork = true,
  }) {
    return [
      NavigationItem(
        glyph: AppGlyphs.dashboard,
        label: PageLabel.dashboard,
        builder: (_) =>
            const DashboardView(key: GlobalObjectKey(PageLabel.dashboard)),
      ),
      // Portals are the network mode's server list; the simple portal has no
      // groups to choose between, so the destination does not exist there.
      NavigationItem(
        glyph: AppGlyphs.proxies,
        label: PageLabel.proxies,
        builder: (_) =>
            const ProxiesView(key: GlobalObjectKey(PageLabel.proxies)),
        modes: hasProxies && portalNetwork
            ? [NavigationItemMode.mobile, NavigationItemMode.desktop]
            : [],
      ),
      NavigationItem(
        glyph: AppGlyphs.profiles,
        label: PageLabel.profiles,
        builder: (_) =>
            const ProfilesView(key: GlobalObjectKey(PageLabel.profiles)),
      ),
      NavigationItem(
        glyph: AppGlyphs.connections,
        label: PageLabel.connections,
        builder: (_) => const ConnectionFeedsView(
          key: GlobalObjectKey(PageLabel.connections),
        ),
        modes: [NavigationItemMode.desktop, NavigationItemMode.moreFull],
      ),
      NavigationItem(
        glyph: AppGlyphs.dns,
        label: PageLabel.dns,
        builder: (_) =>
            const DnsQueriesView(key: GlobalObjectKey(PageLabel.dns)),
        modes: [NavigationItemMode.moreFull],
      ),
      NavigationItem(
        glyph: AppGlyphs.resources,
        label: PageLabel.resources,
        builder: (_) =>
            const ResourcesView(key: GlobalObjectKey(PageLabel.resources)),
        modes: [NavigationItemMode.more],
      ),
      NavigationItem(
        glyph: AppGlyphs.appsList,
        label: PageLabel.access,
        builder: (_) =>
            const AccessView(key: GlobalObjectKey(PageLabel.access)),
      ),
      NavigationItem(
        glyph: AppGlyphs.logs,
        label: PageLabel.logs,
        builder: (_) => const LogsView(key: GlobalObjectKey(PageLabel.logs)),
        modes: openLogs
            ? [NavigationItemMode.desktop, NavigationItemMode.more]
            : [],
      ),
      NavigationItem(
        glyph: AppGlyphs.settings,
        label: PageLabel.tools,
        builder: (_) => const ToolsView(key: GlobalObjectKey(PageLabel.tools)),
        modes: [NavigationItemMode.desktop, NavigationItemMode.mobile],
      ),
    ];
  }

  Navigation._internal();

  factory Navigation() {
    _instance ??= Navigation._internal();
    return _instance!;
  }
}

final navigation = Navigation();
