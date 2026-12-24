import 'dart:convert';

import '../enum/enum.dart';
import 'auto_country_filter.dart';
import 'portal_document.dart';
import 'xray_measure.dart';
import 'xray_ping.dart';
import 'xray_subscription.dart';

/// Separate native shade input; the subscription and the running document are untouched.
/// The foreground bolt uses measureConfig and portalChildDocument too, so both paths
/// probe the same members and switch to the exact same selected document.
String xrayShadeCatalog(
  List<XrayServerConfig> servers, {
  required int? profileId,
  required Duration? probeInterval,
  required String probeUrl,
  required PingAlgorithm pingAlgorithm,
  required Set<String> excluded,
  Set<String> excludedNames = const {},
}) {
  final measure = measureConfig(servers);
  final measurement = jsonDecode(measure.config) as Map<String, dynamic>;
  final counts = <String, int>{};
  for (final server in servers) {
    counts.update(server.name, (count) => count + 1, ifAbsent: () => 1);
  }
  final unique = [
    for (final server in servers)
      if (counts[server.name] == 1) server,
  ];
  return jsonEncode({
    'version': 1,
    'profileId': profileId,
    'measurement': measure.config,
    'url': xrayPingUrl(
      pingAlgorithm,
      probeUrl,
      measurement['outbounds'] as List,
    ),
    'entries': [
      for (final entry in measure.entries)
        {'name': entry.name, 'tag': entry.tag},
    ],
    'eligible': [
      for (final server in eligibleAutoServers(unique, excluded)) server.name,
    ].where((name) => !excludedNames.contains(name)).toList(),
    'documents': [
      for (final server in unique)
        {
          'name': server.name,
          'document': portalChildDocument(
            servers,
            selected: server.name,
            probeInterval: probeInterval,
            probeUrl: probeUrl,
            pingAlgorithm: pingAlgorithm,
          ),
        },
    ],
  });
}
