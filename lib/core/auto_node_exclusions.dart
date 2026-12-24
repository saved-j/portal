import 'package:fl_clash/models/config.dart';
import 'package:fl_clash/models/portal_selection.dart';

import 'auto_country_filter.dart';
import 'xray_subscription.dart';

/// Per-server exclusions of the Portal-owned AUTO fastest choice, for the simple
/// portal (Xray).
///
/// The shape is one `Map<String, List<String>>` in
/// [AppSettingProps.portalAutoExcludedNodes], keyed by [portalProfileKey]: a server
/// name belongs to the subscription it was delivered in, so an exclusion saved on one
/// profile must never hide a server of another.
///
/// Semantics, agreed with the editor:
/// - A server on the profile's saved list is skipped by the automatic choice and drawn
///   grey, but is always manually selectable — exclusion never blocks a manual pick.
/// - The saved list is the whole truth for its profile. The country ban
///   ([AppSettingProps.portalAutoExcludedCountries], RU/CN by default) is only the
///   initial state of the per-server checkboxes: re-checking an RU/CN row removes it
///   from the list, and from then on the ban does not override that row again.
/// - No key for a profile means its editor was never saved, and the country ban still
///   decides for that profile. A saved empty list is a deliberate allow-everything
///   decision and is not the same as a missing key.
///
/// These are pure functions: nothing here reads or writes storage or providers. The
/// editor keeps a working `Map<String, List<String>>`, updates it with
/// [toggleAutoNodeExclusion], and commits it through [withPortalAutoExcludedNodes]
/// only when the owner saves.

/// The saved exclusions of [profileId], or null when that profile has no saved
/// per-server decision yet (its country ban still applies). An empty list is a real
/// decision: the owner allowed every server of that profile.
List<String>? portalAutoExcludedNodesFor(
  AppSettingProps settings,
  int? profileId,
) {
  final byProfile = settings.portalAutoExcludedNodes;
  final key = portalProfileKey(profileId);
  if (!byProfile.containsKey(key)) return null;
  return byProfile[key];
}

/// Whether [server] is excluded from the automatic fastest choice for [profileId].
///
/// With a saved list, membership is the whole truth — a re-checked RU/CN row is
/// eligible. Without one, the country ban (RU/CN by default) decides.
bool portalAutoServerExcluded(
  AppSettingProps settings,
  int? profileId,
  XrayServerConfig server,
) {
  final saved = portalAutoExcludedNodesFor(settings, profileId);
  if (saved != null) return saved.contains(server.name);
  final code = serverCountryCode(server);
  return code != null && settings.portalAutoExcludedCountries.contains(code);
}

/// The merged exclusion an AUTO choice algorithm can iterate with: either the
/// profile's saved server names, or — while it has no saved decision — the country
/// ban. A winner loop skips a server whose name is in [servers] or whose country is
/// in [countries]; exactly one of the two is populated for any profile.
({Set<String> countries, Set<String> servers}) portalAutoExclusion(
  AppSettingProps settings,
  int? profileId,
) {
  final saved = portalAutoExcludedNodesFor(settings, profileId);
  if (saved != null) {
    return (countries: const {}, servers: saved.toSet());
  }
  return (
    countries: settings.portalAutoExcludedCountries.toSet(),
    servers: const {},
  );
}

/// The exclusion list a fresh editor for [profileId] starts from: the profile's saved
/// list when it has one, otherwise the [servers] whose country the ban excludes — so
/// RU/CN rows begin unchecked and every other row begins checked, until the owner
/// changes a checkbox and saves.
List<String> initialAutoExcludedNodes(
  AppSettingProps settings,
  int? profileId,
  List<XrayServerConfig> servers,
) {
  final saved = portalAutoExcludedNodesFor(settings, profileId);
  if (saved != null) return List.unmodifiable(saved);
  final banned = settings.portalAutoExcludedCountries.toSet();
  return [
    for (final server in servers)
      if (banned.contains(serverCountryCode(server))) server.name,
  ];
}

/// [working] with [name] toggled for [profileId]: an excluded server becomes
/// eligible, a checked server becomes excluded. Returns a new map and never mutates
/// [working]; nothing is persisted — the editor commits the whole working copy with
/// [withPortalAutoExcludedNodes] only on save.
Map<String, List<String>> toggleAutoNodeExclusion(
  Map<String, List<String>> working,
  int? profileId,
  String name,
) {
  final key = portalProfileKey(profileId);
  final names = List<String>.of(working[key] ?? const []);
  if (!names.remove(name)) {
    names
      ..add(name)
      ..sort();
  }
  // The key stays even when the list empties: an empty list is the saved
  // allow-everything decision, not a missing one.
  return {...working, key: names};
}

/// [settings] with the editor's working list committed for [profileId]. This is the
/// save path: a plain read of [AppSettingProps.portalAutoExcludedNodes] afterwards
/// must be enough to restore the checkboxes exactly.
AppSettingProps withPortalAutoExcludedNodes(
  AppSettingProps settings,
  int? profileId,
  List<String> names,
) =>
    settings.copyWith(
      portalAutoExcludedNodes: {
        ...settings.portalAutoExcludedNodes,
        portalProfileKey(profileId): List.unmodifiable(names),
      },
    );

/// Whether [server] may run for [profileId]. A manual pick is always eligible — the
/// owner's explicit tap overrides every exclusion; an automatic candidate must pass
/// [portalAutoServerExcluded].
bool portalAutoServerEligible(
  AppSettingProps settings,
  int? profileId,
  XrayServerConfig server, {
  bool manualPick = false,
}) =>
    manualPick || !portalAutoServerExcluded(settings, profileId, server);
