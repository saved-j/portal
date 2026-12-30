import 'dart:convert';

import 'subscription_availability.dart'
    show decodeShareLinkBody, parseShareLinks;

/// A subscription body as the Xray clients understand it.
///
/// Documented by the Incy developer docs: a JSON subscription is either one full xray
/// configuration or an **array of them**, and each element of the array is a separate
/// server. The name of that server is the tag of its first proxy outbound; its description
/// comes from `meta.serverDescription`. Anything else in the document is passed to the core
/// untouched.
class XrayServerConfig {
  const XrayServerConfig({
    required this.name,
    required this.config,
    required this.protocol,
    this.description = '',
    this.described = false,
    this.flag = '',
    this.address = '',
    this.port = 0,
  });

  final String name;
  final String description;

  /// True when [description] is the panel's own note for this server rather than the fallback
  /// the app derived from the transport.
  ///
  /// The panel puts that note in `meta.serverDescription`, which is the field the clients that
  /// show a comment under the name read. The distinction matters when a body is chosen between
  /// candidates: a list of servers without notes is a poorer answer than the same list with
  /// them, even though it parses the same.
  final bool described;
  final String flag;

  /// Where the server listens. The row pings this address directly: the engine never holds
  /// these servers, so asking it for a delay could only ever answer "timeout".
  final String address;
  final int port;

  /// The protocol of the outbound that carries traffic — `vless`, `hysteria2`, `trojan`.
  ///
  /// It is inside the configuration, not beside it: a full config states its protocol per
  /// outbound, so reading it here is the only honest source instead of labelling every
  /// server of this format `xray`.
  final String protocol;

  /// The whole configuration for this one server, ready to be handed to the core.
  final Map<String, dynamic> config;

  /// `🇪🇪 Эстония · Максимальная скорость`, the line the owner reads.
  String get label {
    final head = flag.isEmpty ? name : '$flag $name';
    return description.isEmpty ? head : '$head · $description';
  }
}

/// Why a body yielded the servers it did, when it yielded none.
enum XraySubscriptionProblem {
  /// Not JSON at all: a panel error page, a truncated answer, or a share-link list.
  notJson,

  /// JSON without a full configuration: the panel spoke another schema.
  noConfig,

  /// A valid answer that carries no servers.
  empty,
}

/// A parsed body: the servers it holds, and why it holds none when it holds none.
///
/// The three empty outcomes used to be one empty list, so a panel answering 502 with an
/// HTML page was indistinguishable from a subscription with no nodes.
class XraySubscriptionResult {
  const XraySubscriptionResult(this.servers, [this.problem, this.error]);

  final List<XrayServerConfig> servers;
  final XraySubscriptionProblem? problem;

  /// The decoder's own words, when there were any.
  final String? error;

  bool get ok => servers.isNotEmpty;

  /// One line a reader can show, naming what the body actually was.
  String get message {
    final reason = switch (problem) {
      null => '',
      XraySubscriptionProblem.notJson => 'the answer is not JSON',
      XraySubscriptionProblem.noConfig => 'no full configuration in the answer',
      XraySubscriptionProblem.empty => 'the subscription is empty',
    };
    if (reason.isEmpty) return '';
    return error == null || error!.isEmpty ? reason : '$reason: $error';
  }
}

/// Reads every server out of a subscription body.
///
/// Kept for the callers that only need the list; [parseXraySubscriptionResult] is what a
/// caller uses when an empty list has to be explained.
List<XrayServerConfig> parseXraySubscription(String body) =>
    parseXraySubscriptionResult(body).servers;

/// Reads every server out of a subscription body, with the reason when there are none.
XraySubscriptionResult parseXraySubscriptionResult(String body) {
  final text = body.trim();
  if (text.isEmpty) {
    return const XraySubscriptionResult([], XraySubscriptionProblem.empty);
  }
  final links = _vlessLinkConfigs(text);
  final otherLinks = _otherLinkConfigs(text);
  if (links.isNotEmpty || otherLinks.isNotEmpty) {
    // Keep the panel's original link order, not protocol buckets.
    final remaining = [...links, ...otherLinks];
    final ordered = <XrayServerConfig>[];
    for (final line in decodeShareLinkBody(text).split(RegExp(r'\r?\n'))) {
      final parsed = parseShareLinks(line);
      if (parsed.isEmpty) continue;
      final node = parsed.first;
      final index = remaining.indexWhere(
        (server) =>
            server.name == node['name'] &&
            server.protocol == node['type'] &&
            server.address == node['server'],
      );
      if (index >= 0) ordered.add(remaining.removeAt(index));
    }
    final lines = decodeShareLinkBody(text)
        .split(RegExp(r'\r?\n'))
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty && !line.startsWith('#'))
        .toList();
    if (ordered.length != lines.length) {
      return const XraySubscriptionResult([], XraySubscriptionProblem.noConfig);
    }
    return XraySubscriptionResult(_uniqueServerNames(ordered));
  }
  Object? decoded;
  try {
    decoded = jsonDecode(text);
  } catch (error) {
    return XraySubscriptionResult(
      const [],
      XraySubscriptionProblem.notJson,
      '$error',
    );
  }

  final configs = <Map<String, dynamic>>[];
  if (decoded is List) {
    for (final item in decoded) {
      if (item is Map && _isFullConfig(item)) {
        configs.add(Map<String, dynamic>.from(item));
      }
    }
  } else if (decoded is Map && _isFullConfig(decoded)) {
    configs.add(Map<String, dynamic>.from(decoded));
  }
  if (configs.isEmpty) {
    return const XraySubscriptionResult([], XraySubscriptionProblem.noConfig);
  }

  final servers = <XrayServerConfig>[];
  for (var index = 0; index < configs.length; index++) {
    final config = configs[index];
    final meta = config['meta'];
    final map = meta is Map ? meta : const {};
    // The panel writes the whole line in `remarks`: `🇪🇪 Эстония · Максимальная скорость`.
    // Its first segment is the name, the rest is what the server is for.
    // Per the format docs the panel writes the whole line in top-level `remarks`, as
    // `🇵🇱 Poland | TCP` or `🇪🇪 Эстония · Максимальная скорость`: flag and name first,
    // then what the server is for after the separator.
    final remarks = '${config['remarks'] ?? ''}'.trim();
    final parts = remarks.split(RegExp(r'\s*[·|]\s*'));
    final remarkName = parts.isEmpty ? '' : parts.first.trim();
    final remarkNote = parts.length > 1 ? parts.skip(1).join('·').trim() : '';
    // The panel's own note, in the field the clients that show a comment under the name read:
    // `meta.serverDescription` («Максимальная скорость», «Для мобильного интернета»). A
    // separator inside `remarks` is the other way the same note arrives, so it is the second
    // source rather than the only one.
    final metaNote = '${map['serverDescription'] ?? ''}'.trim();
    final note = metaNote.isNotEmpty ? metaNote : remarkNote;
    final network = ((config['outbounds'] as List?) ?? const [])
        .whereType<Map>()
        .map((outbound) => outbound['streamSettings'])
        .whereType<Map>()
        .map((stream) => '${stream['network'] ?? ''}'.toLowerCase())
        .firstWhere((value) => value.isNotEmpty, orElse: () => '');
    final endpoint = _endpointOf(config);
    servers.add(
      XrayServerConfig(
        protocol: _protocolOf(config),
        name: remarkName.isNotEmpty
            ? remarkName
            : (_firstProxyTag(config) ?? '${index + 1}'),
        // No invention: a server the panel did not describe has no note, and the row shows
        // its protocol there instead. A transport label is a fact about the connection, not
        // the panel's words about the server.
        description: note.isNotEmpty
            ? note
            : (network == 'xhttp' ? 'XHTTP' : ''),
        described: note.isNotEmpty,
        flag: '${map['serverFlag'] ?? ''}'.trim(),
        address: endpoint.$1,
        port: endpoint.$2,
        config: config,
      ),
    );
  }
  return XraySubscriptionResult(_uniqueServerNames(servers));
}

/// Give equal panel remarks distinct row identities before selection and delay storage.
/// Reserve every original name so a generated suffix never steals another server's name.
List<XrayServerConfig> _uniqueServerNames(List<XrayServerConfig> servers) {
  final reserved = {for (final server in servers) server.name};
  final used = <String>{};
  return [
    for (final server in servers)
      if (used.add(server.name))
        server
      else
        (() {
          var suffix = 2;
          var name = '${server.name} ($suffix)';
          while (reserved.contains(name) || used.contains(name)) {
            suffix++;
            name = '${server.name} ($suffix)';
          }
          used.add(name);
          return XrayServerConfig(
            name: name,
            config: server.config,
            protocol: server.protocol,
            description: server.description,
            described: server.described,
            flag: server.flag,
            address: server.address,
            port: server.port,
          );
        })(),
  ];
}

/// Convert supported VMess/Trojan links into the same per-server Xray documents
/// as VLESS. Unknown transports are not guessed; preflight rejects partial lists.
List<XrayServerConfig> _otherLinkConfigs(String body) {
  final result = <XrayServerConfig>[];
  for (final line in decodeShareLinkBody(body).split(RegExp(r'\r?\n'))) {
    final nodes = parseShareLinks(line);
    if (nodes.isEmpty) continue;
    final node = nodes.first;
    final protocol = '${node['type']}';
    if (protocol != 'vmess' && protocol != 'trojan') continue;
    final network = '${node['network'] ?? 'tcp'}';
    if (!const {'tcp', 'ws', 'grpc'}.contains(network)) continue;
    final address = '${node['server'] ?? ''}';
    final port = node['port'];
    if (address.isEmpty || port is! int || port < 2 || port > 65535) continue;
    final name = '${node['name'] ?? '$address:$port'}';
    final tls = node['tls'] == true || protocol == 'trojan';
    final stream = <String, dynamic>{
      'network': network,
      'security': tls ? 'tls' : 'none',
      if (network == 'ws')
        'wsSettings': {
          'path': node['ws-path'] ?? '/',
          if (node['ws-headers'] is Map) 'headers': node['ws-headers'],
        },
      if (network == 'grpc')
        'grpcSettings': {'serviceName': node['grpc-service-name'] ?? ''},
      if (tls)
        'tlsSettings': {
          if (node['servername'] != null) 'serverName': node['servername'],
          if (node['skip-cert-verify'] == true) 'allowInsecure': true,
        },
    };
    final settings = protocol == 'vmess'
        ? <String, dynamic>{
            'vnext': [
              {
                'address': address,
                'port': port,
                'users': [
                  {
                    'id': node['uuid'],
                    'alterId': node['alterId'] ?? 0,
                    'security': node['cipher'] ?? 'auto',
                  },
                ],
              },
            ],
          }
        : <String, dynamic>{
            'servers': [
              {'address': address, 'port': port, 'password': node['password']},
            ],
          };
    result.add(
      XrayServerConfig(
        name: name,
        protocol: protocol,
        address: address,
        port: port,
        config: {
          'remarks': name,
          'outbounds': [
            {
              'tag': name,
              'protocol': protocol,
              'settings': settings,
              'streamSettings': stream,
            },
          ],
        },
      ),
    );
  }
  return result;
}

List<XrayServerConfig> _vlessLinkConfigs(String body) {
  final decoded = decodeShareLinkBody(body);
  final result = <XrayServerConfig>[];
  for (final line in decoded.split(RegExp(r'\r?\n'))) {
    final raw = line.trim();
    if (!raw.startsWith('vless://') || parseShareLinks(raw).isEmpty) continue;
    final uri = Uri.tryParse(raw);
    if (uri == null ||
        uri.userInfo.isEmpty ||
        uri.host.isEmpty ||
        uri.port < 2 ||
        uri.port > 65535) {
      continue;
    }
    final q = uri.queryParameters;
    final network = q['type'] ?? 'tcp';
    if (!const {
      'tcp',
      'ws',
      'grpc',
      'xhttp',
      'httpupgrade',
      'splithttp',
    }.contains(network)) {
      continue;
    }
    final security = q['security'] ?? 'none';
    if (!const {'none', 'tls', 'reality'}.contains(security)) continue;
    Map<String, dynamic>? jsonObject(String? value) {
      if (value == null || value.isEmpty) return null;
      try {
        final decoded = jsonDecode(value);
        return decoded is Map<String, dynamic> ? decoded : null;
      } catch (_) {
        return null;
      }
    }

    final name = uri.fragment.isEmpty
        ? '${uri.host}:${uri.port}'
        : Uri.decodeComponent(uri.fragment);
    final stream = <String, dynamic>{'network': network, 'security': security};
    if (network == 'xhttp' || network == 'splithttp') {
      final extra = jsonObject(q['extra']) ?? <String, dynamic>{};
      if (jsonObject(q['xmux']) case final xmux?) extra['xmux'] = xmux;
      stream['xhttpSettings'] = <String, dynamic>{
        if (q['host']?.isNotEmpty == true) 'host': q['host'],
        if (q['path']?.isNotEmpty == true) 'path': q['path'],
        if (q['mode']?.isNotEmpty == true) 'mode': q['mode'],
        if (extra.isNotEmpty) 'extra': extra,
      };
    } else if (network == 'ws') {
      stream['wsSettings'] = {
        'path': q['path'] ?? '/',
        if (q['host']?.isNotEmpty == true) 'headers': {'Host': q['host']},
      };
    } else if (network == 'grpc') {
      stream['grpcSettings'] = {'serviceName': q['serviceName'] ?? ''};
    } else if (network == 'httpupgrade') {
      stream['httpupgradeSettings'] = {
        'path': q['path'] ?? '/',
        if (q['host']?.isNotEmpty == true) 'host': q['host'],
      };
    }
    if (security == 'tls') {
      stream['tlsSettings'] = {
        if (q['sni']?.isNotEmpty == true) 'serverName': q['sni'],
        if (q['alpn']?.isNotEmpty == true) 'alpn': q['alpn']!.split(','),
        if (q['fp']?.isNotEmpty == true) 'fingerprint': q['fp'],
        if (q['allowInsecure'] == '1') 'allowInsecure': true,
      };
    } else if (security == 'reality') {
      stream['realitySettings'] = {
        if (q['sni']?.isNotEmpty == true) 'serverName': q['sni'],
        if (q['pbk']?.isNotEmpty == true) 'publicKey': q['pbk'],
        if (q['sid']?.isNotEmpty == true) 'shortId': q['sid'],
        if (q['fp']?.isNotEmpty == true) 'fingerprint': q['fp'],
      };
    }
    final config = <String, dynamic>{
      'remarks': name,
      'outbounds': [
        {
          'tag': name,
          'protocol': 'vless',
          'settings': {
            'vnext': [
              {
                'address': uri.host,
                'port': uri.port,
                'users': [
                  {
                    'id': uri.userInfo,
                    'encryption': q['encryption'] ?? 'none',
                    if (q['flow']?.isNotEmpty == true) 'flow': q['flow'],
                  },
                ],
              },
            ],
          },
          'streamSettings': stream,
        },
      ],
    };
    result.add(
      XrayServerConfig(
        name: name,
        config: config,
        protocol: 'vless',
        address: uri.host,
        port: uri.port,
      ),
    );
  }
  return result;
}

/// The address and port of the outbound that carries traffic.
///
/// Xray states them per protocol: `settings.vnext[0]` for vless/vmess, `settings.servers[0]`
/// for trojan, `settings.address`/`port` at the top for the shims. Anything else yields
/// `('', 0)`, which the row shows as "—" instead of inventing a value.
(String, int) _endpointOf(Map<String, dynamic> config) {
  final outbounds = config['outbounds'];
  if (outbounds is! List) return ('', 0);
  for (final item in outbounds) {
    if (item is! Map || !xrayProxyOutbound(item)) continue;
    final settings = item['settings'];
    if (settings is! Map) continue;
    final vnext = settings['vnext'];
    if (vnext is List && vnext.isNotEmpty && vnext.first is Map) {
      final first = vnext.first as Map;
      return ('${first['address'] ?? ''}'.trim(), _port(first['port']));
    }
    final servers = settings['servers'];
    if (servers is List && servers.isNotEmpty && servers.first is Map) {
      final first = servers.first as Map;
      return ('${first['address'] ?? ''}'.trim(), _port(first['port']));
    }
    final direct = '${settings['address'] ?? ''}'.trim();
    if (direct.isNotEmpty) return (direct, _port(settings['port']));
  }
  return ('', 0);
}

/// Only transport addresses cross to the privileged bridge, never credentials.
List<String> bridgeEndpoints(String document) {
  if (document.isEmpty) return const [];
  final decoded = jsonDecode(document);
  final outbounds = decoded is Map ? decoded['outbounds'] : null;
  if (outbounds is! List) return const [];
  final peers = <String>{};
  void addEndpoint(String host, int port) {
    if (host.isEmpty || port <= 0 || port > 65535) return;
    if (host.contains(RegExp(r'[\s/@?#]'))) return;
    peers.add(host.contains(':') ? '[$host]:$port' : '$host:$port');
  }

  for (final outbound in outbounds) {
    if (outbound is! Map || !xrayProxyOutbound(outbound)) continue;
    final settings = outbound['settings'];
    if (settings is! Map) continue;
    for (final key in ['vnext', 'servers', 'peers', 'address']) {
      final entries = key == 'address' ? [settings] : settings[key];
      if (entries is! List) continue;
      for (final entry in entries.whereType<Map>()) {
        final endpoint = entry['endpoint'];
        if (key == 'peers' && endpoint is String) {
          final uri = Uri.tryParse('udp://$endpoint');
          if (uri != null && uri.hasPort && uri.userInfo.isEmpty) {
            addEndpoint(uri.host, uri.port);
          }
        } else {
          addEndpoint('${entry['address'] ?? ''}'.trim(), _port(entry['port']));
        }
      }
    }
  }
  return peers.toList();
}

int _port(Object? value) {
  if (value is int) return value;
  return int.tryParse('${value ?? ''}') ?? 0;
}

/// A full configuration carries both halves of the tunnel, per the format's own definition.
bool _isFullConfig(Map item) =>
    item['inbounds'] != null || item['outbounds'] != null;

/// The tag of the first outbound that carries traffic.
///
/// Per the docs the server's name is the first proxy outbound — not the first outbound,
/// which is usually `direct` or a balancer selector.
String? _firstProxyTag(Map<String, dynamic> config) {
  final outbounds = config['outbounds'];
  if (outbounds is! List) return null;
  for (final item in outbounds) {
    if (item is! Map || !xrayProxyOutbound(item)) continue;
    final tag = '${item['tag'] ?? ''}'.trim();
    if (tag.isEmpty) continue;
    return tag;
  }
  return null;
}

/// Non-transport helpers must not become the implicit route or a generated node.
bool xrayProxyOutbound(Map item) {
  final protocol = '${item['protocol'] ?? ''}'.trim().toLowerCase();
  return !const {
        '',
        'blackhole',
        'block',
        'direct',
        'freedom',
        'dns',
        'loopback',
        'selector',
        'urltest',
        'fallback',
      }.contains(protocol) &&
      !item.containsKey('balancers') &&
      !item.containsKey('selector');
}

/// The user-traffic listener replaced by the app. Do not copy a DNS/API
/// listener's sniffing or accidentally route app traffic as a reserve loop.
/// Keep the same preference in Android's XrayTunDocument.
Map? xrayTrafficInbound(Map config) {
  final inbounds = config['inbounds'];
  if (inbounds is! List) return null;
  for (final protocol in const ['tun', 'socks', 'mixed', 'http']) {
    for (final inbound in inbounds.whereType<Map>()) {
      if ('${inbound['protocol']}'.toLowerCase() == protocol) return inbound;
    }
  }
  return null;
}

/// The default is the first unrestricted route, not necessarily the last rule.
/// If no rule matches, Xray uses the first outbound. A bare share-link node has
/// no panel policy and still needs Portal's generated selector and probe tags.
bool xrayHasPanelRoute(Map<String, dynamic> config) {
  final outbounds = config['outbounds'];
  if (outbounds is! List || outbounds.isEmpty) return false;
  final routing = config['routing'];
  final rules = routing is Map ? routing['rules'] : null;
  if (!(routing is Map && routing.isNotEmpty ||
      config['dns'] is Map ||
      config['inbounds'] is List)) {
    return false;
  }

  final inlet = xrayTrafficInbound(config)?['tag'];
  // Some panels spell the default as separate TCP and UDP rules. Keep an
  // intentional UDP block, but never let unmatched traffic escape via freedom.
  var hasProxy = false;
  for (final network in const ['tcp', 'udp']) {
    Object? target = outbounds.first;
    if (rules is List) {
      for (final rule in rules.whereType<Map>()) {
        if (!_isDefaultTrafficRule(rule, inlet: inlet, transport: network)) {
          continue;
        }
        final tag = rule['outboundTag'];
        final balancer = rule['balancerTag'];
        if (tag is String && tag.isNotEmpty) {
          target = outbounds
              .whereType<Map>()
              .where((node) => node['tag'] == tag)
              .firstOrNull;
        } else if (balancer is String && balancer.isNotEmpty) {
          target = balancerMembers(config, balancer).firstOrNull;
        } else {
          return false;
        }
        break;
      }
    }
    if (target is! Map) return false;
    if (const {'block', 'blackhole'}.contains(target['protocol'])) continue;
    if (!xrayProxyOutbound(target)) return false;
    hasProxy = true;
  }
  return hasProxy;
}

/// Whether the selected document owns a working fallback route. This is separate
/// from classifying a multi-member default balancer: a single primary may still
/// fall through the panel's own loopback and reserve tiers.
bool xrayHasPanelFallback(Map<String, dynamic> config) {
  final routing = config['routing'];
  final outbounds = config['outbounds'];
  if (routing is! Map || outbounds is! List) return false;
  final rules = routing['rules'];
  final balancers = routing['balancers'];
  if (rules is! List || balancers is! List) return false;
  for (final rule in rules) {
    if (rule is! Map || !_isDefaultTrafficRule(rule)) continue;
    final tag = rule['balancerTag'];
    if (tag is! String || tag.isEmpty) return false;
    for (final balancer in balancers) {
      if (balancer is! Map || balancer['tag'] != tag) continue;
      final fallback = balancer['fallbackTag'];
      return fallback is String &&
          fallback.isNotEmpty &&
          (outbounds.any((item) => item is Map && item['tag'] == fallback) ||
              balancers.any((item) => item is Map && item['tag'] == fallback));
    }
    return false;
  }
  return false;
}

/// The reserve tier reached from the default balancer's loopback fallback.
/// Its members can be checked without treating that restricted tier as the
/// default route or changing the panel's routing document.
String? xrayPanelReserveBalancerTag(Map<String, dynamic> config) {
  if (!xrayHasPanelFallback(config)) return null;
  final routing = config['routing'] as Map;
  final rules = routing['rules'] as List;
  final balancers = routing['balancers'] as List;
  final outbounds = config['outbounds'] as List;
  String? fallbackTag;
  for (final rule in rules) {
    if (rule is! Map || !_isDefaultTrafficRule(rule)) continue;
    final tag = rule['balancerTag'];
    for (final balancer in balancers) {
      if (balancer is Map && balancer['tag'] == tag) {
        fallbackTag = balancer['fallbackTag'] as String?;
        break;
      }
    }
    break;
  }
  if (fallbackTag == null) return null;
  for (final outbound in outbounds) {
    if (outbound is! Map ||
        outbound['tag'] != fallbackTag ||
        outbound['protocol'] != 'loopback') {
      continue;
    }
    final settings = outbound['settings'];
    final inbound = settings is Map ? settings['inboundTag'] : null;
    if (inbound is! String || inbound.isEmpty) return null;
    for (final rule in rules) {
      if (rule is! Map) continue;
      final tags = rule['inboundTag'];
      final matches =
          tags == inbound || (tags is List && tags.contains(inbound));
      final reserve = rule['balancerTag'];
      if (matches &&
          reserve is String &&
          reserve != fallbackTag &&
          balancerMembers(config, reserve).length >= 2) {
        return reserve;
      }
    }
  }
  return null;
}

/// The default route's balancer, only when it selects at least two real proxies.
///
/// Happ wraps an ordinary node in a single-member balancer and routes fallback
/// traffic through a separate tier. Neither makes that node a balancer row.
String? xrayBalancerTag(Map<String, dynamic> config) {
  final routing = config['routing'];
  if (routing is! Map) return null;
  final rules = routing['rules'];
  if (rules is! List) return null;
  for (final rule in rules) {
    if (rule is! Map || !_isDefaultTrafficRule(rule)) continue;
    // Routing is ordered: a later catch-all cannot replace this default, even
    // when this one targets an ordinary outbound or a single-member balancer.
    final tag = rule['balancerTag'];
    return tag is String &&
            tag.isNotEmpty &&
            balancerMembers(config, tag).length >= 2
        ? tag
        : null;
  }
  return null;
}

bool _isDefaultTrafficRule(Map rule, {Object? inlet, String? transport}) {
  const routingFields = {
    'type',
    'ruleTag',
    'domainMatcher',
    'outboundTag',
    'balancerTag',
    'network',
  };
  for (final entry in rule.entries) {
    if (routingFields.contains(entry.key)) continue;
    final value = entry.value;
    if (entry.key == 'port' && const {'1-65535', '0-65535'}.contains(value)) {
      continue;
    }
    if (entry.key == 'inboundTag' &&
        inlet is String &&
        inlet.isNotEmpty &&
        (value == inlet || (value is List && value.contains(inlet)))) {
      continue;
    }
    if (value == null ||
        value == '' ||
        (value is List && value.isEmpty) ||
        (value is Map && value.isEmpty)) {
      continue;
    }
    // Any nonempty traffic matcher, including an inbound or source restriction,
    // makes this a conditional route rather than the document's default.
    return false;
  }
  final network = rule['network'];
  if (network == null || network == '') return true;
  final parts = network is String ? network.split(',') : network;
  if (parts is! List) return false;
  final networks = parts.map((value) => '$value'.trim().toLowerCase()).toSet();
  if (transport != null) return networks.contains(transport);
  return networks.length == 2 && networks.containsAll({'tcp', 'udp'});
}

/// The proxy outbounds matching a balancer's static selector, in document order.
///
/// Xray matches a balancer's selector by tag prefix, so `auto` claims `auto`, `auto-2` and the
/// rest of the group. A strategy may further filter these candidates dynamically, so these
/// are configured members, not the selected route. Freedom, blackhole, DNS and loopback
/// are not nodes. Fallback tags and observatory subjects do not add selector members.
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
    if (!xrayProxyOutbound(item)) continue;
    members.add(Map<String, Object?>.from(item));
  }
  return members;
}

/// The server the owner means, by name; the first one when the name is unknown.
///
/// A selection made for the engine's list does not survive here (the two builds name their
/// servers differently), so an unknown name must not leave the portal without a node.
XrayServerConfig? xrayServerFor(
  List<XrayServerConfig> servers,
  String? preferred,
) {
  if (servers.isEmpty) return null;
  if (preferred != null) {
    for (final server in servers) {
      if (server.name == preferred) return server;
    }
  }
  return servers.first;
}

/// The protocol chain of the outbound that carries traffic — `xhttp/tls/vless`,
/// `tls/vless`, `vless`. The badge reads the transport, the security layer when it is not
/// plain, and the protocol, because a single word (`vless`) hid the fact that two servers on
/// the same protocol can run different transports — which is exactly what the owner chooses
/// between. `tcp` is the default transport and is omitted.
String _protocolOf(Map<String, dynamic> config) {
  final outbounds = config['outbounds'];
  if (outbounds is! List) return 'xray';
  for (final item in outbounds) {
    if (item is! Map || !xrayProxyOutbound(item)) continue;
    final protocol = '${item['protocol']}'.toLowerCase();
    final stream = item['streamSettings'];
    final network = stream is Map
        ? '${stream['network'] ?? ''}'.trim().toLowerCase()
        : '';
    final security = stream is Map
        ? '${stream['security'] ?? ''}'.trim().toLowerCase()
        : '';
    return [
      if (network.isNotEmpty && network != 'tcp') network,
      if (security.isNotEmpty && security != 'none') security,
      protocol,
    ].join('/');
  }
  return 'xray';
}
