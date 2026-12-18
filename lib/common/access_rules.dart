import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';

/// Engine-side process rules that make the desktop access control real.
///
/// The network portal's engine (Prizrak-Core) resolves the owning process of
/// every connection (`find-process-mode`) and matches `PROCESS-NAME` rules
/// against it, so the picked apps become routing rules — no native filter is
/// needed. The rules are prepended ahead of the profile's own, and a rule
/// that matches wins:
///
/// * Blacklist: one `PROCESS-NAME,<app>,DIRECT` per excluded app, so those
///   apps bypass the tunnel while everything else follows the profile.
/// * Whitelist: a single negative-lookahead `PROCESS-NAME-REGEX` that sends
///   every process NOT in the allow list DIRECT; the allowed apps fall
///   through to the profile's rules, and its final MATCH routes them.
///
/// Connections whose process cannot be identified (empty name — notably DNS,
/// which carries none) never match these rules and keep the profile's
/// routing, so the allowed apps can still resolve names through the tunnel.
/// That is the honest limit of the mechanism: it splits connections, not
/// packets.
List<Rule> buildDesktopAccessRules(AccessControlProps props) {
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
      if (_whitelistExcludePattern(names) case final pattern?)
        Rule(
          ruleAction: RuleAction.PROCESS_NAME_REGEX,
          content: pattern,
          ruleTarget: RuleTarget.DIRECT.value,
        )
      else
        // An empty (or all-malformed) allow list means nothing may use the
        // tunnel: a leading catch-all DIRECT, exactly Android's semantics.
        Rule(
          ruleAction: RuleAction.MATCH,
          ruleTarget: RuleTarget.DIRECT.value,
        ),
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

/// `^(?!a$|b$).+$` over the sanitized allow list: matches any non-empty
/// process name that is NOT allowed, so the rule before the profile's rules
/// sends everything else DIRECT. Null when the allow list holds no usable
/// name — a negative lookahead of an empty pattern matches nothing in the
/// engine's regex engine, so the caller emits a leading MATCH instead.
String? _whitelistExcludePattern(List<String> names) {
  final excluded = [
    for (final name in names)
      if (_usableName(name) case final clean?) '${_regexEscape(clean)}\$',
  ];
  if (excluded.isEmpty) return null;
  return '^(?!${excluded.join('|')}).+\$';
}

String _regexEscape(String value) => value.replaceAllMapped(
  RegExp(r'([\\.^$*+?()[\]{}|])'),
  (match) => '\\${match.group(1)}',
);
