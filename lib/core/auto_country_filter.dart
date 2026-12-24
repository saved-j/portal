import 'xray_subscription.dart';

/// Countries excluded from Portal-owned automatic choices on a fresh install.
const defaultExcludedCountries = {'RU', 'CN'};

const _ruNames = {
  'russia',
  'russian federation',
  'россия',
  'российская федерация',
  'российский',
  'российская',
  'российское',
  'russie',
  'rusia',
  'russland',
  'росія',
  'российской федерации',
  'ロシア',
  '俄罗斯',
  '俄羅斯',
  '러시아',
  'روسيا',
  'russie fédération',
};
const _cnNames = {
  'china',
  'people s republic of china',
  'prc',
  'китай',
  'китайская народная республика',
  'китайский',
  'китайская',
  'chine',
  'chinesisch',
  'cina',
  'chiny',
  '中国',
  '中國',
  '中国大陆',
  '中國大陸',
  '中华人民共和国',
  '中華人民共和國',
  '중국',
  '중화인민공화국',
  '中国香港以外',
  'الصين',
};

final _separators = RegExp(r'[\s\|·.,;:/_()\[\]{}—–-]+');

String? _flagCode(String value) {
  final runes = value.runes.toList();
  for (var index = 0; index + 1 < runes.length; index++) {
    final left = runes[index] - 0x1F1E6;
    final right = runes[index + 1] - 0x1F1E6;
    if (left >= 0 && left < 26 && right >= 0 && right < 26) {
      return String.fromCharCodes([65 + left, 65 + right]);
    }
  }
  return null;
}

bool _hasCountryName(String name, Set<String> aliases) {
  final words = name
      .toLowerCase()
      .split(_separators)
      .where((s) => s.isNotEmpty)
      .toList();
  for (final alias in aliases) {
    final parts = alias.split(' ');
    for (var i = 0; i + parts.length <= words.length; i++) {
      if (words.skip(i).take(parts.length).join(' ') == alias) return true;
    }
  }
  return false;
}

/// A flag is authoritative; otherwise use whole country-name tokens, not substrings.
/// Do not examine the description: a note about a destination is not the server's country.
String? serverCountryCode(XrayServerConfig server) {
  final flag = _flagCode(server.flag) ?? _flagCode(server.name);
  if (flag != null) return flag;
  if (_hasCountryName(server.name, _ruNames)) return 'RU';
  if (_hasCountryName(server.name, _cnNames)) return 'CN';
  return null;
}

List<XrayServerConfig> eligibleAutoServers(
  List<XrayServerConfig> servers,
  Set<String> excluded,
) => [
  for (final server in servers)
    if (!excluded.contains(serverCountryCode(server))) server,
];

XrayServerConfig? initialAutoServer(
  List<XrayServerConfig> servers,
  String remembered,
  Set<String> excluded, {
  bool manual = false,
  Set<String> excludedNames = const {},
}) {
  if (remembered.isNotEmpty) {
    for (final server in servers) {
      if (server.name == remembered &&
          (manual ||
              (!excluded.contains(serverCountryCode(server)) &&
                  !excludedNames.contains(server.name)))) {
        return server;
      }
    }
  }
  final eligible = eligibleAutoServers(
    servers,
    excluded,
  ).where((server) => !excludedNames.contains(server.name));
  return eligible.isEmpty ? null : eligible.first;
}

/// The private editor offers the two initial exclusions and every detected flag.
List<String> availableAutoCountries(List<XrayServerConfig> servers) {
  final countries = {
    ...defaultExcludedCountries,
    for (final server in servers) ?serverCountryCode(server),
  };
  final rest =
      countries
          .where((code) => !defaultExcludedCountries.contains(code))
          .toList()
        ..sort();
  return ['RU', 'CN', ...rest];
}

String countryFlag(String code) {
  if (code.length != 2 || !RegExp(r'^[A-Z]{2}$').hasMatch(code)) return '';
  return String.fromCharCodes([
    0x1F1E6 + code.codeUnitAt(0) - 65,
    0x1F1E6 + code.codeUnitAt(1) - 65,
  ]);
}
