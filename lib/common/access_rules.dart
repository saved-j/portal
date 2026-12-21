import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';

/// Engine-side process rules that make the desktop access control real.
///
/// Prizrak-Core applies these before the profile's routing rules. A blacklist
/// bypasses the portal for selected processes. A whitelist bypasses it for
/// everyone else. Network keeps unidentified connections (including DNS) on
/// the profile's route. Simple only admits known apps on a whitelist.
List<Rule> buildDesktopAccessRules(
  AccessControlProps props, {
  bool strictWhitelist = false,
}) {
  if (!props.enable) return const [];
  final names = props.currentList;
  return switch (props.mode) {
    AccessControlMode.rejectSelected => [
      for (final name in names)
        if (_usableName(name) case final clean?)
          Rule(
            ruleAction: RuleAction.PROCESS_NAME,
            content: clean,
            ruleTarget: RuleTarget.DIRECT.value,
          ),
    ],
    AccessControlMode.acceptSelected => [
      if (_whitelistExcludePattern(names, strictWhitelist) case final pattern?)
        Rule(
          ruleAction: RuleAction.PROCESS_NAME_REGEX,
          content: pattern,
          ruleTarget: RuleTarget.DIRECT.value,
        )
      else
        // An empty (or all-malformed) allow list means nothing may use the
        // tunnel: a leading catch-all DIRECT, exactly Android's semantics.
        Rule(ruleAction: RuleAction.MATCH, ruleTarget: RuleTarget.DIRECT.value),
    ],
  };
}

/// A name the engine can parse and match: no commas (the rule format's own
/// separator), no comment marker, not blank. A name with either can never
/// match a real process, so it is dropped rather than mutated into a rule
/// that silently never fires.
String? _usableName(String name) {
  final clean = name.trim();
  if (clean.isEmpty || clean.contains(',') || clean.contains('#')) {
    return null;
  }
  return clean;
}

/// A negative lookahead for all allowed names. With a strict whitelist the
/// empty process name must match DIRECT too. An empty list becomes MATCH,DIRECT.
String? _whitelistExcludePattern(List<String> names, bool strict) {
  final excluded = [
    for (final name in names)
      if (_usableName(name) case final clean?) '${_regexEscape(clean)}\$',
  ];
  if (excluded.isEmpty) return null;
  final anyName = strict ? '.*' : '.+';
  return '^(?!${excluded.join('|')})$anyName\$';
}

String _regexEscape(String value) => value.replaceAllMapped(
  RegExp(r'([\\.^$*+?()[\]{}|])'),
  (match) => '\\${match.group(1)}',
);
