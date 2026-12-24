import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const _platformPackages = [
  'tray',
  'window',
  'launch_at_startup',
  'screen_retriever',
  'flutter_local_notifications',
];

const _platformModules = [
  'lib/common/tray.dart',
  'lib/common/window.dart',
  'lib/common/launch.dart',
  'lib/common/system_dns.dart',
  'lib/common/system_notification.dart',
];

final _platformImport = RegExp(
  "^import 'package:(${_platformPackages.join('|')})/",
  multiLine: true,
);

Set<String> _closureOfCommonBarrel() {
  String resolve(String uri, String from) {
    if (uri.startsWith('package:fl_clash/')) {
      return 'lib/${uri.substring('package:fl_clash/'.length)}';
    }
    if (uri.startsWith('dart:') || uri.startsWith('package:')) return uri;
    return p.normalize(p.join(p.dirname(from), uri));
  }

  final directive = RegExp(
    r'''^\s*(?:import|export|part)\s+['"]([^'"]+)['"]''',
    multiLine: true,
  );

  final reached = <String>{'lib/common/common.dart'};
  final queue = <String>[...reached];

  while (queue.isNotEmpty) {
    final current = queue.removeLast();
    final file = File(current);
    if (!file.existsSync()) continue;
    for (final match in directive.allMatches(file.readAsStringSync())) {
      final next = resolve(match.group(1)!, current);
      if (!reached.add(next)) continue;
      queue.add(next);
    }
  }

  return reached;
}

Iterable<File> _dartFilesIn(String root) sync* {
  final directory = Directory(root);
  if (!directory.existsSync()) {
    fail('$root no longer exists; update this test.');
  }
  for (final entity in directory.listSync(recursive: true)) {
    if (entity is File &&
        entity.path.endsWith('.dart') &&
        !entity.path.contains('/generated/')) {
      yield entity;
    }
  }
}

/// Owner-frozen view-tree closure of the common barrel (fact_store #379: the
/// bottom dock was cancelled and the visual redesign deferred, so the barrel's
/// reach through `common/navigation.dart` and the `DashboardWidget` enum stays
/// until that work lands). Pinned as exact non-regression, not as emptiness.
const _frozenViews = <String>[
  'lib/views/about.dart',
  'lib/views/access.dart',
  'lib/views/backup_and_restore.dart',
  'lib/views/config/advanced.dart',
  'lib/views/config/custom_resources.dart',
  'lib/views/config/dns.dart',
  'lib/views/config/filters.dart',
  'lib/views/config/general.dart',
  'lib/views/config/general/port_form.dart',
  'lib/views/config/icon_sets.dart',
  'lib/views/config/network.dart',
  'lib/views/config/ntp.dart',
  'lib/views/config/on_demand.dart',
  'lib/views/config/override.dart',
  'lib/views/config/providers.dart',
  'lib/views/config/rules.dart',
  'lib/views/config/scripts.dart',
  'lib/views/config/sniffer.dart',
  'lib/views/config/tun.dart',
  'lib/views/connection/connection_feeds.dart',
  'lib/views/connection/connections.dart',
  'lib/views/connection/requests.dart',
  'lib/views/dashboard/dashboard.dart',
  'lib/views/dashboard/edit.dart',
  'lib/views/dashboard/hero.dart',
  'lib/views/dashboard/layout.dart',
  'lib/views/dashboard/portal_controls.dart',
  'lib/views/dashboard/portal_gateway.dart',
  'lib/views/dashboard/probe_start_hold.dart',
  'lib/views/dashboard/style.dart',
  'lib/views/dashboard/wide.dart',
  'lib/views/dashboard/widget_registry.dart',
  'lib/views/dashboard/widgets/announcement.dart',
  'lib/views/dashboard/widgets/auto_exclusion_tutorial.dart',
  'lib/views/dashboard/widgets/auto_fastest_button.dart',
  'lib/views/dashboard/widgets/card.dart',
  'lib/views/dashboard/widgets/connection_stats.dart',
  'lib/views/dashboard/widgets/connections_table.dart',
  'lib/views/dashboard/widgets/core_status_button.dart',
  'lib/views/dashboard/widgets/current_outbound.dart',
  'lib/views/dashboard/widgets/intranet_ip.dart',
  'lib/views/dashboard/widgets/memory_info.dart',
  'lib/views/dashboard/widgets/network_takeover.dart',
  'lib/views/dashboard/widgets/outbound_mode.dart',
  'lib/views/dashboard/widgets/profile_detail.dart',
  'lib/views/dashboard/widgets/profiles.dart',
  'lib/views/dashboard/widgets/proxy_groups.dart',
  'lib/views/dashboard/widgets/service_status.dart',
  'lib/views/dashboard/widgets/simple_mode_intro.dart',
  'lib/views/dashboard/widgets/traffic.dart',
  'lib/views/dashboard/widgets/widgets.dart',
  'lib/views/developer.dart',
  'lib/views/disclaimer.dart',
  'lib/views/dns_queries.dart',
  'lib/views/font_family.dart',
  'lib/views/hotkey.dart',
  'lib/views/logs.dart',
  'lib/views/navigation.dart',
  'lib/views/profiles/add.dart',
  'lib/views/profiles/custom/custom.dart',
  'lib/views/profiles/custom/custom_proxies.dart',
  'lib/views/profiles/custom/dialers.dart',
  'lib/views/profiles/custom/groups.dart',
  'lib/views/profiles/custom/icon.dart',
  'lib/views/profiles/custom/members.dart',
  'lib/views/profiles/custom/providers.dart',
  'lib/views/profiles/custom/quick_edit.dart',
  'lib/views/profiles/custom/rules.dart',
  'lib/views/profiles/edit.dart',
  'lib/views/profiles/extend/extend.dart',
  'lib/views/profiles/extend/script.dart',
  'lib/views/profiles/extend/standard.dart',
  'lib/views/profiles/preview.dart',
  'lib/views/profiles/profiles.dart',
  'lib/views/profiles/subscription_facts.dart',
  'lib/views/profiles/subscription_lights.dart',
  'lib/views/proxies/card.dart',
  'lib/views/proxies/common.dart',
  'lib/views/proxies/group_tabs.dart',
  'lib/views/proxies/list.dart',
  'lib/views/proxies/providers.dart',
  'lib/views/proxies/proxies.dart',
  'lib/views/proxies/setting.dart',
  'lib/views/proxies/tab.dart',
  'lib/views/resources.dart',
  'lib/views/theme.dart',
  'lib/views/theme_preview.dart',
  'lib/views/tools.dart',
  'lib/views/tutorial/portal_tutorial.dart',
  'lib/views/tutorial/quick_settings_guide.dart',
  'lib/views/tutorial/tutorial_bus.dart',
  'lib/views/views.dart',
];

void main() {
  test('the common barrel never re-exports a platform module', () {
    final exports = File('lib/common/common.dart').readAsLinesSync();
    final leaked = <String>[];

    for (final module in _platformModules) {
      final line = "export '${p.basename(module)}';";
      if (exports.contains(line)) {
        leaked.add(
          '$line — importing the barrel would pull the platform package into '
          'every one of its consumers',
        );
      }
    }

    expect(leaked, isEmpty, reason: leaked.join('\n'));
  });

  test('only the designated modules reach a desktop platform package', () {
    final offenders = <String>[];

    for (final root in ['lib/common', 'lib/enum', 'lib/models']) {
      for (final file in _dartFilesIn(root)) {
        final relative = p.relative(file.path);
        if (_platformModules.contains(relative)) {
          continue;
        }
        final match = _platformImport.firstMatch(file.readAsStringSync());
        if (match != null) {
          offenders.add('$relative imports ${match.group(1)}');
        }
      }
    }

    expect(offenders, isEmpty, reason: offenders.join('\n'));
  });

  test('nothing the common barrel reaches imports a platform package', () {
    final reached = _closureOfCommonBarrel();
    final offenders = [
      for (final package in _platformPackages)
        if (reached.any((uri) => uri.startsWith('package:$package/'))) package,
    ];

    expect(
      offenders,
      isEmpty,
      reason:
          'A file the common barrel transitively reaches pulls a desktop '
          'platform package into all ${reached.where((f) => f.startsWith('lib/')).length} '
          'of its dependencies:\n${offenders.join('\n')}',
    );
  });

  test('the common barrel reaches exactly the frozen view-tree baseline', () {
    final reached = _closureOfCommonBarrel();
    final views =
        reached.where((file) => file.startsWith('lib/views/')).toList()..sort();

    // The dock was cancelled and the visual redesign deferred, so the barrel's
    // reach into the view tree (through `common/navigation.dart` and the
    // `DashboardWidget` enum) is frozen, not removed. Pin the exact set rather
    // than asserting emptiness: any view file that newly enters the closure —
    // or any frozen one that leaves it — fails this non-regression check.
    final extra = views.toSet().difference(_frozenViews.toSet()).toList()
      ..sort();
    final missing = _frozenViews.toSet().difference(views.toSet()).toList()
      ..sort();
    expect(
      views,
      _frozenViews,
      reason:
          'The common barrel reaches ${views.length} view files; the frozen '
          'owner-approved baseline is ${_frozenViews.length}.\n'
          'entered the closure: ${extra.join(', ')}\n'
          'left the closure:   ${missing.join(', ')}',
    );
  });

  test('common never depends on the manager barrel', () {
    final offenders = <String>[];

    for (final file in _dartFilesIn('lib/common')) {
      if (file.readAsStringSync().contains(
        "import 'package:fl_clash/manager/manager.dart';",
      )) {
        offenders.add(
          '${p.relative(file.path)} — import the one manager it needs, not the '
          'barrel that reaches every platform manager',
        );
      }
    }

    expect(offenders, isEmpty, reason: offenders.join('\n'));
  });
}
