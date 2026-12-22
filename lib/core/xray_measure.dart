/// Timing every node at once, the way the engine does it.
///
/// mihomo answers a delay test for a whole list in seconds because one core holds every node
/// and opens a temporary connection through the one being asked about. The second core does the
/// same: a document whose outbounds are all of the subscription's nodes, and a dial per node
/// with that node's tag forced on the context (`session.SetForcedOutboundTagToContext` +
/// `core.Dial`). Nothing listens on a port, nothing is restarted, and the tunnel's own instance
/// is untouched — the sweep has its own core slot, so it can run beside an open portal.
///
/// The mechanism is lifted from the clients that already ship it: `XTLS/libXray`
/// (`xray/ping_batch.go`) and `2dust/AndroidLibXrayLite` (`libv2ray_utils.go`).
library;

import 'dart:convert';

import 'xray_subscription.dart';
import '../enum/enum.dart';

/// A measurement document for [servers] plus the tag of every node in it.
///
/// The panel's own element is passed through per node: its first real outbound is the node, and
/// anything it declares about that node (transport, tls, headers) is kept untouched. What the
/// document adds is a unique tag, so the sweep can name the node it is timing.
///
/// A balancer's configured members can be measured individually. Their fastest delay is a
/// member statistic, not the delay of the route selected by its strategy.
({String config, List<({String name, String tag})> entries}) measureConfig(
  List<XrayServerConfig> servers, {
  PingAlgorithm pingAlgorithm = PingAlgorithm.native,
}) {
  final entries = <({String name, String tag})>[];
  final outbounds = <Map<String, Object?>>[];
  final counts = <String, int>{};
  for (final server in servers) {
    counts.update(server.name, (value) => value + 1, ifAbsent: () => 1);
  }
  for (var index = 0; index < servers.length; index++) {
    final server = servers[index];
    // The delay ledger and visible rows are keyed by name. Two independent nodes with the
    // same name cannot be attributed safely until that identity model changes.
    if (counts[server.name] != 1) continue;
    final balancer = xrayBalancerTag(server.config);
    if (balancer != null) {
      final members = balancerMembers(server.config, balancer);
      if (members.isNotEmpty) {
        for (var member = 0; member < members.length; member++) {
          final tag = 'node-$index-$member';
          outbounds.add({
            ...members[member],
            'tag': tag,
            if (pingAlgorithm != PingAlgorithm.native)
              'mux': {'enabled': false},
          });
          entries.add((name: server.name, tag: tag));
        }
        continue;
      }
      // A cold route probe has no observatory samples and silently dials its first member.
      // If no selectable proxy can be identified, this row has no honest RTT.
      continue;
    }
    final node = _nodeOutbound(server.config);
    if (node == null) continue;
    final tag = 'node-$index';
    outbounds.add({
      ...node,
      'tag': tag,
      if (pingAlgorithm != PingAlgorithm.native) 'mux': {'enabled': false},
    });
    entries.add((name: server.name, tag: tag));
  }
  outbounds.add({'tag': 'blocked', 'protocol': 'blackhole'});
  return (
    config: const JsonEncoder.withIndent(' ').convert({
      'log': {'loglevel': 'warning'},
      'outbounds': outbounds,
    }),
    entries: entries,
  );
}

/// The proxy outbounds matching a balancer's static selector, in document order.
///
/// Xray matches a balancer's selector by tag prefix, so `auto` claims `auto`, `auto-2` and the
/// rest of the group. A strategy may further filter these candidates dynamically, so these
/// measurements describe configured members, not the selected route. Freedom and blackhole
/// are not nodes: timing them would report the local machine's own speed under a server's name.
List<Map<String, Object?>> balancerMembers(
  Map<String, dynamic> config,
  String balancerTag,
) {
  final routing = config['routing'];
  final outbounds = config['outbounds'];
  if (routing is! Map || outbounds is! List) return const [];
  final balancers = routing['balancers'];
  if (balancers is! List) return const [];
  final selectors = <String>[];
  for (final balancer in balancers) {
    if (balancer is! Map || balancer['tag'] != balancerTag) continue;
    final selector = balancer['selector'];
    if (selector is! List) continue;
    for (final item in selector) {
      final text = '${item ?? ''}';
      if (text.isNotEmpty) selectors.add(text);
    }
  }
  if (selectors.isEmpty) return const [];
  final members = <Map<String, Object?>>[];
  for (final item in outbounds) {
    if (item is! Map) continue;
    final tag = '${item['tag'] ?? ''}';
    if (tag.isEmpty) continue;
    if (!selectors.any(tag.startsWith)) continue;
    final protocol = '${item['protocol'] ?? ''}'.toLowerCase();
    if (protocol.isEmpty ||
        const {'blackhole', 'freedom', 'dns', 'loopback'}.contains(protocol)) {
      continue;
    }
    if (item.containsKey('balancers') || item.containsKey('selector')) continue;
    members.add(Map<String, Object?>.from(item));
  }
  return members;
}

/// The number each named row should carry, given the tags that were asked for.
///
/// A balancer row owns several tags; its figure is the fastest configured member that answered,
/// and stays blank when none did. It is not a route RTT. An ordinary row owns one tag.
Map<String, int?> bestMeasured(
  List<({String name, String tag})> entries,
  List<MeasuredNode> rows,
) {
  final byTag = {for (final row in rows) row.tag: row};
  final best = <String, int?>{};
  for (final entry in entries) {
    final row = byTag[entry.tag];
    if (row == null) continue;
    final delay = row.delay;
    if (!best.containsKey(entry.name)) {
      best[entry.name] = delay;
      continue;
    }
    final current = best[entry.name];
    if (delay != null && (current == null || delay < current)) {
      best[entry.name] = delay;
    }
  }
  return best;
}

/// Folds one answer batch into the sweep's running best.
///
/// A group row owns several tags, and the request boundary does not care about groups: two
/// members of one balancer can land in two batches. A later batch must never replace a faster
/// member with a slower one, and a batch that has no answer must not erase one that has.
void mergeBest(Map<String, int?> tally, Map<String, int?> answers) {
  answers.forEach((name, value) {
    if (tally.containsKey(name)) {
      final current = tally[name];
      if (value == null) return;
      if (current != null && current <= value) return;
    }
    tally[name] = value;
  });
}

/// The node outbound of one server's document, without the tag it was given there.
Map<String, Object?>? _nodeOutbound(Object? config) {
  Object? document = config;
  if (config is String) {
    try {
      document = jsonDecode(config);
    } catch (_) {
      return null;
    }
  }
  if (document is! Map) return null;
  final outbounds = document['outbounds'];
  if (outbounds is! List) return null;
  for (final item in outbounds) {
    if (item is! Map) continue;
    final protocol = '${item['protocol'] ?? ''}'.toLowerCase();
    // A blackhole, a freedom outbound or a balancer is not a node; the first real proxy is.
    if (protocol.isEmpty ||
        const {'blackhole', 'freedom', 'dns', 'loopback'}.contains(protocol)) {
      continue;
    }
    if (item.containsKey('balancers') || item.containsKey('selector')) continue;
    return Map<String, Object?>.from(item);
  }
  return null;
}

/// One answer from the sweep.
class MeasuredNode {
  const MeasuredNode({required this.tag, required this.delay, this.error = ''});

  final String tag;

  /// Milliseconds, or null when the node did not answer.
  final int? delay;

  final String error;
}

/// Reads the core's answer: `{"rows":[...]}` on success, `{"error":"..."}` on a fault.
///
/// A row's `delay` below zero is the core naming the failure (-1 refused or failed, -2 timed
/// out); both become "no number", and the reason stays in the log rather than on the row.
List<MeasuredNode> parseMeasured(String raw) {
  Object? document;
  try {
    document = jsonDecode(raw);
  } catch (_) {
    return const [];
  }
  if (document is! Map) return const [];
  final rows = document['rows'];
  if (rows is! List) return const [];
  return [
    for (final row in rows)
      if (row is Map)
        MeasuredNode(
          tag: '${row['tag'] ?? ''}',
          delay: (row['delay'] is num && (row['delay'] as num) > 0)
              ? (row['delay'] as num).toInt()
              : null,
          error: '${row['error'] ?? ''}',
        ),
  ];
}

/// The core's own words when the sweep itself failed.
String measuredError(String raw) {
  try {
    final document = jsonDecode(raw);
    if (document is Map) return '${document['error'] ?? ''}';
  } catch (_) {
    return '';
  }
  return '';
}
