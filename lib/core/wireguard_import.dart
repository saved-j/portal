import 'dart:convert';

/// Converts a WireGuard/AmneziaWG client INI into the bundled core's proxy.
/// Throws [FormatException] instead of silently dropping settings that affect the tunnel.
Map<String, Object?> parseWireGuardConf(
  String source, {
  String name = 'WireGuard',
}) {
  final sections = <String, List<Map<String, String>>>{};
  Map<String, String>? current;
  for (final raw in source.replaceFirst('\uFEFF', '').split(RegExp(r'\r?\n'))) {
    final line = raw.trim();
    if (line.isEmpty || line.startsWith('#') || line.startsWith(';')) continue;
    if (line.startsWith('[') && line.endsWith(']')) {
      final section = line.substring(1, line.length - 1).trim().toLowerCase();
      if (section != 'interface' && section != 'peer') {
        throw FormatException('Unsupported WireGuard section: $section');
      }
      current = <String, String>{};
      sections.putIfAbsent(section, () => []).add(current);
      continue;
    }
    final split = line.indexOf('=');
    if (current == null || split < 1) {
      throw const FormatException('Invalid WireGuard line');
    }
    final key = line.substring(0, split).trim().toLowerCase();
    final value = line.substring(split + 1).trim();
    if (key.isEmpty || value.isEmpty || current.containsKey(key)) {
      throw FormatException('Invalid or duplicate WireGuard field: $key');
    }
    current[key] = value;
  }
  final interfaces = sections['interface'] ?? [];
  final peers = sections['peer'] ?? [];
  if (interfaces.length != 1 || peers.length != 1) {
    throw const FormatException('One Interface and one Peer are required');
  }
  final iface = interfaces.single;
  final peer = peers.single;
  const interfaceFields = {
    'privatekey',
    'address',
    'dns',
    'mtu',
    'listenport',
    'jc',
    'jmin',
    'jmax',
    's1',
    's2',
    's3',
    's4',
    'h1',
    'h2',
    'h3',
    'h4',
    'i1',
    'i2',
    'i3',
    'i4',
    'i5',
    'j1',
    'j2',
    'itime',
    'version',
    'awgversion',
    'headerprotectionkey',
    'contentpaddingaddition',
    'rekeyaftertime',
    'rekeytimeout',
    'rejectaftertime',
    'keepalivetimeout',
    'maxhandshakeattempts',
    'randomtrailers',
    'disablecookies',
  };
  const peerFields = {
    'publickey',
    'presharedkey',
    'endpoint',
    'allowedips',
    'persistentkeepalive',
  };
  for (final key in iface.keys) {
    if (!interfaceFields.contains(key)) {
      throw FormatException('Unsupported Interface field: $key');
    }
  }
  for (final key in peer.keys) {
    if (!peerFields.contains(key)) {
      throw FormatException('Unsupported Peer field: $key');
    }
  }
  String required(Map<String, String> fields, String key) =>
      fields[key] ?? (throw FormatException('Missing WireGuard field: $key'));
  String key32(String value) {
    try {
      if (base64Decode(value).length == 32) return value;
    } catch (_) {
      /* invalid key */
    }
    throw const FormatException('Invalid WireGuard key');
  }

  int number(String value, String field, {int min = 0, int max = 2147483647}) {
    final result = int.tryParse(value);
    if (result == null || result < min || result > max) {
      throw FormatException('Invalid WireGuard number: $field');
    }
    return result;
  }

  List<String> list(String value) =>
      value.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
  final endpoint = required(peer, 'endpoint');
  final separator = endpoint.lastIndexOf(':');
  if (separator < 1) throw const FormatException('Invalid WireGuard endpoint');
  final host = endpoint.substring(0, separator);
  final server = host.startsWith('[') && host.endsWith(']')
      ? host.substring(1, host.length - 1)
      : host;
  if (server.isEmpty || server.contains(':') && !host.startsWith('[')) {
    throw const FormatException('Invalid WireGuard endpoint');
  }
  final addresses = list(required(iface, 'address'));
  if (addresses.isEmpty) {
    throw const FormatException('Missing WireGuard address');
  }
  final proxy = <String, Object?>{
    'name': name,
    'type': 'wireguard',
    'server': server,
    'port': number(
      endpoint.substring(separator + 1),
      'Endpoint',
      min: 1,
      max: 65535,
    ),
    'private-key': key32(required(iface, 'privatekey')),
    'public-key': key32(required(peer, 'publickey')),
    'allowed-ips': list(required(peer, 'allowedips')),
    'udp': true,
  };
  if ((proxy['allowed-ips'] as List).isEmpty) {
    throw const FormatException('Missing AllowedIPs');
  }
  for (final address in addresses) {
    if (address.contains(':')) {
      if (proxy.containsKey('ipv6')) {
        throw const FormatException('Multiple IPv6 addresses are unsupported');
      }
      proxy['ipv6'] = address;
    } else {
      if (proxy.containsKey('ip')) {
        throw const FormatException('Multiple IPv4 addresses are unsupported');
      }
      proxy['ip'] = address;
    }
  }
  if (iface['dns'] case final dns?) proxy['dns'] = list(dns);
  if (iface['mtu'] case final mtu?) proxy['mtu'] = number(mtu, 'MTU', min: 1);
  if (iface['listenport'] case final listenPort?) {
    number(listenPort, 'ListenPort', min: 1, max: 65535);
  }
  if (peer['presharedkey'] case final psk?) {
    proxy['pre-shared-key'] = key32(psk);
  }
  if (peer['persistentkeepalive'] case final keepalive?) {
    proxy['persistent-keepalive'] = number(
      keepalive,
      'PersistentKeepalive',
      max: 65535,
    );
  }
  const integers = {
    'jc': 'jc',
    'jmin': 'jmin',
    'jmax': 'jmax',
    's1': 's1',
    's2': 's2',
    's3': 's3',
    's4': 's4',
    'itime': 'itime',
  };
  const strings = {
    'h1': 'h1',
    'h2': 'h2',
    'h3': 'h3',
    'h4': 'h4',
    'i1': 'i1',
    'i2': 'i2',
    'i3': 'i3',
    'i4': 'i4',
    'i5': 'i5',
    'j1': 'j1',
    'j2': 'j2',
    'j3': 'j3',
    'headerprotectionkey': 'header-protection-key',
    'contentpaddingaddition': 'content-padding-addition',
    'rekeyaftertime': 'rekey-after-time',
    'rekeytimeout': 'rekey-timeout',
    'rejectaftertime': 'reject-after-time',
    'keepalivetimeout': 'keepalive-timeout',
    'maxhandshakeattempts': 'max-handshake-attempts',
  };
  final awg = <String, Object?>{};
  for (final entry in integers.entries) {
    if (iface[entry.key] case final value?) {
      awg[entry.value] = number(value, entry.key);
    }
  }
  for (final entry in strings.entries) {
    if (iface[entry.key] case final value?) awg[entry.value] = value;
  }
  for (final entry in {
    'randomtrailers': 'random-trailers',
    'disablecookies': 'disable-cookies',
  }.entries) {
    if (iface[entry.key] case final value?) {
      if (value != 'true' && value != 'false' && value != '0' && value != '1') {
        throw FormatException('Invalid WireGuard boolean: ${entry.key}');
      }
      awg[entry.value] = value == 'true' || value == '1';
    }
  }
  final version = iface['version'] ?? iface['awgversion'];
  if (version != null) {
    if (!const {'1', '1.5', '2', '3', '3.1'}.contains(version)) {
      throw const FormatException('Unsupported AmneziaWG version');
    }
    // Prizrak selects the v3 implementation with integer 3; v3.1 flags remain separate.
    awg['version'] = version.startsWith('3')
        ? 3
        : number(version.split('.').first, 'Version');
  }
  if (awg['version'] == 3 &&
      (awg.containsKey('j1') ||
          awg.containsKey('j2') ||
          awg.containsKey('j3') ||
          awg.containsKey('itime'))) {
    throw const FormatException(
      'Legacy AmneziaWG fields cannot be used with version 3',
    );
  }
  if (awg.isNotEmpty) proxy['amnezia-wg-option'] = awg;
  return proxy;
}

String wireGuardProfileYaml(String source, {String name = 'WireGuard'}) {
  final nodeName = name.trim().isEmpty ||
          const {'GLOBAL', 'DIRECT', 'REJECT', 'PASS'}.contains(name.toUpperCase())
      ? 'WireGuard'
      : name;
  final proxy = parseWireGuardConf(source, name: nodeName);
  return jsonEncode({
    'proxies': [proxy],
    'proxy-groups': [
      {
        'name': 'GLOBAL',
        'type': 'select',
        'proxies': [nodeName],
      },
    ],
    'rules': ['MATCH,GLOBAL'],
  });
}

/// Returns a core-ready document for a raw subscription INI, or null for a
/// different body format. A WireGuard-shaped but incomplete INI fails closed.
String? wireGuardSubscriptionYaml(String source, {String name = 'WireGuard'}) {
  final lines = source.replaceFirst('\uFEFF', '').split(RegExp(r'\r?\n'));
  final first = lines.map((line) => line.trim()).firstWhere(
    (line) => line.isNotEmpty && !line.startsWith('#') && !line.startsWith(';'),
    orElse: () => '',
  );
  if (first.toLowerCase() != '[interface]') return null;
  return wireGuardProfileYaml(source, name: name);
}
