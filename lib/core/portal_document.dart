/// The document the simple portal actually runs: every node of the subscription, one selected.
///
/// The child used to be started on the selected node alone, which made the core blind to the
/// rest of the list: it holds one outbound, so there is nothing to measure and every figure had
/// to be produced by the app — a second core, a sweep, a map of its own. mihomo has never worked
/// that way. It holds every node of a group and its own url-test keeps the numbers fresh, which
/// is why a dashboard can show them live without measuring anything.
///
/// This document gives the child the same shape: one outbound per node, a routing rule that
/// sends the tunnel's traffic to the selected one, and a `burstObservatory` that makes the core
/// time all of them on its own schedule. The app then reads the numbers instead of producing
/// them.
library;

import 'dart:convert';

import 'xray_subscription.dart';
import 'xray_measure.dart' show balancerMembers;
import 'xray_ping.dart';
import '../enum/enum.dart';

/// The tag prefix every node's outbound carries. The observatory selects by it.
const portalNodeTagPrefix = 'node:';

/// The outbound the selected node's traffic goes to before the core starts.
const portalSelectedTag = 'portal-selected';

/// The document for [servers] with [selected] as the node the tunnel uses.
///
/// The panel's own element is passed through per node: its first real outbound is the node, and
/// anything it declares about that node (transport, tls, headers) is kept untouched. What the
/// document adds is a tag, a rule, and the observatory.
///
/// [probeInterval] is how often the core re-times every node. mihomo's own url-test groups use
/// the same order of magnitude; the value comes from the owner's switch, not from a constant
/// buried here.
String portalChildDocument(
  List<XrayServerConfig> servers, {
  required String selected,

  /// How often the core re-times every node. Null means no schedule at all: the document then
  /// carries no observatory, because a placeholder period would be a schedule nobody asked for.
  Duration? probeInterval,
  String probeUrl = 'https://www.gstatic.com/generate_204',
  PingAlgorithm pingAlgorithm = PingAlgorithm.native,
}) {
  if (pingAlgorithm == PingAlgorithm.native || probeInterval == null) {
    return _nativePortalChildDocument(
      servers,
      selected: selected,
      probeInterval: probeInterval,
      probeUrl: probeUrl,
    );
  }
  final chosen = xrayServerFor(servers, selected);
  final selectedBalancer = chosen == null
      ? null
      : xrayBalancerTag(chosen.config);
  final document = selectedBalancer != null
      ? Map<String, Object?>.from(chosen!.config)
      : <String, Object?>{
          'log': {'loglevel': 'warning'},
          'routing': {
            'domainStrategy': 'AsIs',
            'rules': [
              {
                'type': 'field',
                'network': 'tcp,udp',
                'outboundTag': portalSelectedTag,
              },
            ],
          },
        };
  final outbounds = <Map<String, Object?>>[
    if (selectedBalancer != null)
      for (final node in (document['outbounds'] as List? ?? const []))
        if (node is Map) Map<String, Object?>.from(node),
  ];
  final probeTags = <String, String>{};
  final names = <String, int>{};
  for (final server in servers) {
    names.update(server.name, (n) => n + 1, ifAbsent: () => 1);
  }
  for (final server in servers) {
    if (names[server.name] != 1) continue;
    final balancer = xrayBalancerTag(server.config);
    final node = _nodeOutbound(server.config);
    final members = balancer != null
        ? balancerMembers(server.config, balancer)
        : [?node];
    for (var i = 0; i < members.length; i++) {
      final tag =
          '$portalNodeTagPrefix${server.name}${balancer != null ? '#$i' : ''}';
      final originalTag = members[i]['tag'];
      if (server == chosen &&
          selectedBalancer != null &&
          originalTag is String) {
        probeTags[originalTag] = tag;
      }
      // Probe copies do not borrow a mux connection or its local ready signal.
      outbounds.add({
        ...members[i],
        'tag': tag,
        'mux': {'enabled': false},
      });
    }
    if (selectedBalancer == null && server.name == selected && node != null) {
      outbounds.add({...node, 'tag': portalSelectedTag});
    }
  }
  if (selectedBalancer == null) {
    if (!outbounds.any((item) => item['tag'] == portalSelectedTag) &&
        outbounds.isNotEmpty) {
      outbounds.add({...outbounds.first, 'tag': portalSelectedTag});
    }
    outbounds.add({'tag': 'portal-direct', 'protocol': 'freedom'});
    outbounds.add({'tag': 'portal-blocked', 'protocol': 'blackhole'});
  }
  document['outbounds'] = outbounds;
  final previous = document['burstObservatory'] ?? document['observatory'];
  final selectors = <Object?>[
    portalNodeTagPrefix,
    if (previous is Map && previous['subjectSelector'] is List)
      ...(previous['subjectSelector'] as List),
  ];
  final previousPing = previous is Map ? previous['pingConfig'] : null;
  document.remove('observatory');
  document.remove('burstObservatory');
  document['burstObservatory'] = {
    'subjectSelector': selectors,
    'pingConfig': {
      if (previousPing is Map) ...Map<String, Object?>.from(previousPing),
      'destination': xrayPingUrl(
        pingAlgorithm,
        probeUrl,
        outbounds,
        probeTags: probeTags,
      ),
      'interval': '${probeInterval.inSeconds}s',
      'timeout': previousPing is Map ? previousPing['timeout'] ?? '5s' : '5s',
      'sampling': 1,
      'httpMethod': 'HEAD',
    },
  };
  return const JsonEncoder.withIndent(' ').convert(document);
}

/// The restart path requires the current probe URL explicitly. Keeping it required prevents
/// a node switch from silently reverting the balancer observatory to the default endpoint.
String portalRestartChildDocument(
  List<XrayServerConfig> servers, {
  required String selected,
  required String probeUrl,
  PingAlgorithm pingAlgorithm = PingAlgorithm.native,
  Duration? probeInterval,
}) => portalChildDocument(
  servers,
  selected: selected,
  probeUrl: probeUrl,
  pingAlgorithm: pingAlgorithm,
  probeInterval: probeInterval,
);

/// The name [tag] belongs to in a document built by [portalChildDocument], or null.
///
/// The order of the tag indexes is the order of the subscription, so the list the app keeps and
/// the list the core runs name the same nodes — this is the one place that mapping is written.
String? portalNameForTag(List<XrayServerConfig> servers, String tag) {
  final name = portalNameOfTag(tag);
  if (name == null) return null;
  // Checked against the list rather than trusted: a tag from a document built on an older
  // subscription must not put its figure on a row of the newer one.
  // The visible delay map is keyed by name; attributing either of two equal names would
  // put one node's RTT on both rows. Wait for an identity-aware row model instead.
  return servers.where((server) => server.name == name).length == 1
      ? name
      : null;
}

/// The name a tag carries, with no list to check it against.
String? portalNameOfTag(String tag) {
  if (!tag.startsWith(portalNodeTagPrefix)) return null;
  var name = tag.substring(portalNodeTagPrefix.length);
  final repeat = name.lastIndexOf('#');
  if (repeat > 0) {
    final suffix = name.substring(repeat + 1);
    if (int.tryParse(suffix) != null) name = name.substring(0, repeat);
  }
  return name.isEmpty ? null : name;
}

/// The tag of the first node called [name] in a document built by [portalChildDocument].
String? portalTagOf(List<XrayServerConfig> servers, String name) {
  for (final server in servers) {
    if (server.name == name) return '$portalNodeTagPrefix$name';
  }
  return null;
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
    if (protocol.isEmpty || protocol == 'blackhole' || protocol == 'freedom') {
      continue;
    }
    if (item.containsKey('balancers') || item.containsKey('selector')) continue;
    return Map<String, Object?>.from(item);
  }
  return null;
}

String _nativePortalChildDocument(
  List<XrayServerConfig> servers, {
  required String selected,

  /// How often the core re-times every node. Null means no schedule at all: the document then
  /// carries no observatory, because a placeholder period would be a schedule nobody asked for.
  Duration? probeInterval,
  String probeUrl = 'https://www.gstatic.com/generate_204',
}) {
  final chosen = xrayServerFor(servers, selected);
  if (chosen != null && xrayBalancerTag(chosen.config) != null) {
    // Auto is a routing policy, not an alias for its first proxy. Keep the panel's
    // selectors, strategy, fallback and observatory together.
    final document = Map<String, Object?>.from(chosen.config);
    // The panel times its own balancer with its own probe. A panel that probes plain http on
    // port 80 gets no answer on a network that filters it, and then leastLoad never receives a
    // single RTT sample: the group keeps its first member and the dashboard calls the group
    // dead while the tunnel carries traffic. The mechanism stays the panel's; the destination
    // becomes the url this app already measures its rows with.
    final burst = document['burstObservatory'];
    if (burst is Map) {
      final ping = burst['pingConfig'];
      if (ping is Map) {
        document['burstObservatory'] = <String, Object?>{
          ...Map<String, Object?>.from(burst),
          'pingConfig': <String, Object?>{
            ...Map<String, Object?>.from(ping),
            'destination': probeUrl,
            if (probeInterval != null)
              'interval': '${probeInterval.inSeconds}s',
          },
        };
      }
    }
    return const JsonEncoder.withIndent(' ').convert(document);
  }
  final outbounds = <Map<String, Object?>>[];
  final seen = <String, int>{};
  for (var index = 0; index < servers.length; index++) {
    final server = servers[index];
    final node = _nodeOutbound(server.config);
    if (node == null) continue;
    // The tag carries the name, not the position. Two lists of the same subscription can
    // differ in order — one has the auto-select group, the other does not — and a tag that
    // means "the third node" then names the wrong row. The name is the only thing both
    // sides agree on, so it is what the tag says.
    final repeat = seen.update(
      server.name,
      (count) => count + 1,
      ifAbsent: () => 0,
    );
    final tag = repeat == 0
        ? '$portalNodeTagPrefix${server.name}'
        : '$portalNodeTagPrefix${server.name}#$repeat';
    outbounds.add({...node, 'tag': tag});
    if (server.name == selected) {
      // The selected node keeps a second handle with a stable tag, so the routing rule below
      // does not have to name an index that changes when the subscription is re-read.
      outbounds.add({...node, 'tag': portalSelectedTag});
    }
  }
  // A selected name that is not in the list (a stale pick) falls back to the first node: the
  // portal must come up on something rather than refuse.
  if (!outbounds.any((item) => item['tag'] == portalSelectedTag) &&
      outbounds.isNotEmpty) {
    final first = outbounds.first;
    outbounds.add({...first, 'tag': portalSelectedTag});
  }
  outbounds.add({'tag': 'portal-direct', 'protocol': 'freedom'});
  outbounds.add({'tag': 'portal-blocked', 'protocol': 'blackhole'});

  final document = <String, Object?>{
    'log': {'loglevel': 'warning'},
    'outbounds': outbounds,
    // The tunnel's traffic goes to the node the owner picked; the observatory does the rest.
    'routing': {
      'domainStrategy': 'AsIs',
      'rules': [
        {
          'type': 'field',
          'network': 'tcp,udp',
          'outboundTag': portalSelectedTag,
        },
      ],
    },
  };
  if (probeInterval != null) {
    // The core times every node itself, on this period, and keeps the results. Nothing of the
    // app runs for this: no sweep, no second core, no map to fill.
    document['burstObservatory'] = {
      'subjectSelector': [portalNodeTagPrefix],
      // Interval and timeout are Go duration strings, not numbers: Xray parses them with
      // time.ParseDuration and rejects anything else.
      'pingConfig': {
        'destination': probeUrl,
        'interval': '${probeInterval.inSeconds}s',
        'timeout': '5s',
        'sampling': 3,
        'httpMethod': 'HEAD',
      },
    };
  }
  return const JsonEncoder.withIndent(' ').convert(document);
}
