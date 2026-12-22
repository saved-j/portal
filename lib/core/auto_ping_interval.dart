/// Apply the owner's explicit period to the in-memory Mihomo document only.
///
/// Passing null means "as in the subscription" and leaves every group and
/// provider unchanged. A selected period overrides existing values, including
/// provider health checks reached through `use:` groups. Native checks must not
/// go idle while the portal tunnel is disconnected, so the selected period is
/// non-lazy. The saved subscription itself is never modified.
library;

import '../common/constant.dart' show defaultTestUrl;

const _timedGroupTypes = {'url-test', 'fallback', 'load-balance'};

/// Number of group and provider entries changed in the in-memory document.
int applyAutoPingInterval(Map<String, dynamic> rawConfig, int? seconds) {
  if (seconds == null || seconds <= 0) return 0;
  final groups = rawConfig['proxy-groups'];
  if (groups is! List) return 0;

  final usedProviders = <String>{};
  var written = 0;
  for (final group in groups) {
    if (group is! Map) continue;
    final type = '${group['type'] ?? ''}'.toLowerCase();
    if (!_timedGroupTypes.contains(type)) continue;
    // The owner's period replaces the number, not the subscription's lazy
    // flag: a lazy group must stay lazy or the core probes every node even
    // while nothing uses the tunnel.
    if (group['interval'] != seconds) {
      group['interval'] = seconds;
      written++;
    }
    final use = group['use'];
    if (use is List) {
      for (final name in use) {
        if (name is String) usedProviders.add(name);
      }
    }
  }

  final providers = rawConfig['proxy-providers'];
  if (providers is! Map) return written;
  for (final name in usedProviders) {
    final provider = providers[name];
    if (provider is! Map) continue;
    final existing = provider['health-check'];
    final health = existing is Map
        ? Map<String, dynamic>.from(existing)
        : <String, dynamic>{};
    if (health['enable'] == true &&
        health['interval'] == seconds &&
        '${health['url'] ?? ''}'.trim().isNotEmpty) {
      continue;
    }
    if ('${health['url'] ?? ''}'.trim().isEmpty) {
      health['url'] = defaultTestUrl;
    }
    health['enable'] = true;
    health['interval'] = seconds;
    provider['health-check'] = health;
    written++;
  }
  return written;
}
