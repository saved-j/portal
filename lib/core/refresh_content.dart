import 'dart:convert';
import 'dart:typed_data';

import 'package:yaml/yaml.dart';

/// Runs after core validation, which may decrypt an AGE document in place.
/// Unknown content is refused because its nodes cannot be proved present.
bool hasRefreshNodes(Uint8List bytes) {
  return documentHasRefreshNodes(decodeRefreshDocument(bytes));
}

Object? decodeRefreshDocument(Uint8List bytes) {
  return parseRefreshDocument(utf8.decode(bytes, allowMalformed: true));
}

Object? parseRefreshDocument(String text) {
  Object? document;
  try {
    document = loadYaml(text);
  } catch (_) {
    return null;
  }
  return document;
}

bool documentHasRefreshNodes(Object? document) {
  if (document is! Map) return false;
  final proxies = document['proxies'];
  if (proxies is List &&
      proxies.any(
        (node) =>
            node is Map &&
            '${node['name'] ?? ''}'.trim().isNotEmpty &&
            '${node['server'] ?? ''}'.trim().isNotEmpty,
      )) {
    return true;
  }
  // Provider-only documents may resolve to zero nodes later. Keep the old
  // generation until that can be established by the core.
  return false;
}
