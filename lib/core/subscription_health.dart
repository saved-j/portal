import 'dart:convert';

import 'package:yaml/yaml.dart';
import 'package:flutter/foundation.dart' show ChangeNotifier;

import 'subscription_availability.dart' show parseShareLinks;
import 'xray_subscription.dart' show parseXraySubscription;

/// An offline structural check of a saved format, not a core-start result.
class FormatHealth {
  const FormatHealth(this.serverCount, this.problem);

  final int serverCount;
  final FormatProblem? problem;
  bool get usable => problem == null && serverCount > 0;
}

enum FormatProblem {
  missing,
  invalid,
  noNodes,
  noRules,
  placeholder,
  unsupported,
}

bool _realEndpoint(Object? host, Object? port, Object? name) {
  final address = '$host'.trim().toLowerCase();
  final number = port is int ? port : int.tryParse('$port') ?? 0;
  final label = '$name'.toLowerCase();
  return address.isNotEmpty &&
      address != 'null' &&
      address != '0.0.0.0' &&
      address != '127.0.0.1' &&
      address != '::' &&
      number > 1 &&
      number <= 65535 &&
      !label.contains('app not supported');
}

bool _filled(Object? value) => value is String && value.trim().isNotEmpty;

/// This preflight does not replace Mihomo's complete adapter parser at startup.
bool _mihomoNodeReady(Map node) {
  if (!_realEndpoint(node['server'], node['port'], node['name'])) return false;
  final type = '${node['type'] ?? ''}'.toLowerCase();
  return switch (type) {
    'vless' || 'vmess' => _filled(node['uuid']),
    'trojan' || 'hysteria2' || 'anytls' => _filled(node['password']),
    'ss' => _filled(node['password']) && _filled(node['cipher']),
    'socks5' ||
    'http' ||
    'hysteria' ||
    'tuic' ||
    'wireguard' ||
    'ssh' ||
    'snell' ||
    'mieru' => true,
    _ => false,
  };
}

FormatHealth mihomoHealth(String? content) {
  if (content == null || content.trim().isEmpty) {
    return const FormatHealth(0, FormatProblem.missing);
  }
  try {
    final document = loadYaml(content);
    if (document is! Map) return const FormatHealth(0, FormatProblem.invalid);
    final proxies = document['proxies'];
    if (proxies is! List || proxies.isEmpty) {
      return const FormatHealth(0, FormatProblem.noNodes);
    }
    final real = proxies
        .where(
          (entry) =>
              entry is Map &&
              _realEndpoint(entry['server'], entry['port'], entry['name']),
        )
        .length;
    if (real == 0) return const FormatHealth(0, FormatProblem.placeholder);
    if (proxies.any((entry) => entry is! Map || !_mihomoNodeReady(entry))) {
      return FormatHealth(real, FormatProblem.invalid);
    }
    final rules = document['rules'];
    final subRules = document['sub-rules'];
    if ((rules is! List || rules.isEmpty) &&
        (subRules is! List || subRules.isEmpty)) {
      return FormatHealth(real, FormatProblem.noRules);
    }
    return FormatHealth(real, null);
  } catch (_) {
    return const FormatHealth(0, FormatProblem.invalid);
  }
}

bool _xrayEndpointReady(Map item, String protocol) {
  if (!_realEndpoint(item['address'], item['port'], 'node')) return false;
  return switch (protocol) {
    'vless' || 'vmess' =>
      item['users'] is List &&
          (item['users'] as List).isNotEmpty &&
          (item['users'] as List).every(
            (user) => user is Map && _filled(user['id']),
          ),
    'trojan' || 'shadowsocks' => _filled(item['password']),
    _ => false,
  };
}

bool _xrayConfigReady(Map config) {
  final outbounds = config['outbounds'];
  if (outbounds is! List || outbounds.isEmpty) return false;
  var real = 0;
  for (final outbound in outbounds) {
    if (outbound is! Map) return false;
    final protocol = '${outbound['protocol'] ?? ''}'.toLowerCase();
    if (protocol == 'loopback') {
      final settings = outbound['settings'];
      if (settings is! Map || !_filled(settings['inboundTag'])) return false;
      continue;
    }
    if (const {'freedom', 'blackhole', 'dns'}.contains(protocol)) continue;
    final settings = outbound['settings'];
    if (settings is! Map) return false;
    if (protocol == 'hysteria') {
      final stream = outbound['streamSettings'];
      final options = stream is Map ? stream['hysteriaSettings'] : null;
      if (!_realEndpoint(settings['address'], settings['port'], 'node') ||
          options is! Map ||
          !_filled(options['auth'])) {
        return false;
      }
      real++;
      continue;
    }
    final entries = protocol == 'vless' || protocol == 'vmess'
        ? settings['vnext']
        : settings['servers'];
    if (entries is! List ||
        entries.isEmpty ||
        entries.any(
          (entry) => entry is! Map || !_xrayEndpointReady(entry, protocol),
        )) {
      return false;
    }
    real += entries.length;
  }
  return real > 0;
}

/// A Simple-mode engine document must contain WireGuard nodes only.
FormatHealth wireGuardHealth(String? content) {
  final health = mihomoHealth(content);
  if (!health.usable) return health;
  try {
    final proxies = (loadYaml(content!) as Map)['proxies'] as List;
    if (proxies.every((node) =>
        node is Map &&
        node['type'] == 'wireguard' &&
        _filled(node['private-key']) &&
        _filled(node['public-key']) &&
        (_filled(node['ip']) || _filled(node['ipv6'])))) {
      return health;
    }
  } catch (_) { /* invalid shape */ }
  return const FormatHealth(0, FormatProblem.unsupported);
}

FormatHealth xrayHealth(String? content) {
  if (content == null || content.trim().isEmpty) {
    return const FormatHealth(0, FormatProblem.missing);
  }
  try {
    final configs = parseXraySubscription(content);
    if (configs.isEmpty) {
      final links = parseShareLinks(content);
      if (links.isNotEmpty) {
        if (links.every(
          (node) => !_realEndpoint(node['server'], node['port'], node['name']),
        )) {
          return const FormatHealth(0, FormatProblem.placeholder);
        }
        // The current start path reads full JSON documents, not bare links.
        return const FormatHealth(0, FormatProblem.unsupported);
      }
      return const FormatHealth(0, FormatProblem.noNodes);
    }
    if (configs.every((server) => server.config['inbounds'] == null)) {
      final links = parseShareLinks(content);
      if (links.isNotEmpty && links.every((node) => node['type'] == 'vless')) {
        final ready = configs.every(
          (server) =>
              _realEndpoint(server.address, server.port, server.name) &&
              _xrayConfigReady(server.config),
        );
        return ready && configs.length == links.length
            ? FormatHealth(configs.length, null)
            : const FormatHealth(0, FormatProblem.placeholder);
      }
    }
    final decoded = jsonDecode(content);
    final documents = decoded is List ? decoded : [decoded];
    if (documents.length != configs.length ||
        documents.any((item) => item is! Map || !_xrayConfigReady(item))) {
      return const FormatHealth(0, FormatProblem.invalid);
    }
    final count = configs
        .where(
          (server) => _realEndpoint(server.address, server.port, server.name),
        )
        .length;
    return count == configs.length
        ? FormatHealth(count, null)
        : const FormatHealth(0, FormatProblem.placeholder);
  } catch (_) {
    return const FormatHealth(0, FormatProblem.invalid);
  }
}

enum FormatKind { mihomo, xray, wireguard }

enum LaunchVerdict { accepted, failed }

/// Tracks actual core answers for the saved revision that produced them.
/// Old success cannot turn a freshly downloaded broken file green.
class FormatLaunchLedger extends ChangeNotifier {
  final _answers =
      <(int, FormatKind), ({DateTime? revision, LaunchVerdict verdict})>{};

  void note(
    int profileId,
    DateTime? revision,
    FormatKind format,
    LaunchVerdict answer,
  ) {
    final key = (profileId, format);
    final previous = _answers[key];
    if (previous?.revision != null &&
        revision != null &&
        previous!.revision!.isAfter(revision)) {
      return;
    }
    _answers[key] = (revision: revision, verdict: answer);
    notifyListeners();
  }

  LaunchVerdict? verdict(int profileId, DateTime? revision, FormatKind format) {
    final saved = _answers[(profileId, format)];
    if (saved == null || saved.revision != revision) return null;
    return saved.verdict;
  }
}

final formatLaunchLedger = FormatLaunchLedger();

/// Structural preflight is provisional. A real core rejection wins; a real
/// acceptance can confirm a format whose offline preflight did not know it.
bool formatReady(FormatHealth health, LaunchVerdict? launch) =>
    launch == LaunchVerdict.accepted ||
    (health.usable && launch != LaunchVerdict.failed);
