import 'dart:convert';
import 'dart:typed_data';

import 'package:yaml/yaml.dart';

import 'subscription_availability.dart' show parseShareLinks;
import 'subscription_formats.dart';
import 'xray_subscription.dart' show parseXraySubscription;

/// Whether a downloaded subscription body carries something a mode could run.
///
/// The core validator is the authority on whether a config is *valid*. This
/// answers a different question the validator does not: whether a body that
/// validates is actually a subscription rather than an error page that happens
/// to parse, and whether it carries any nodes at all. The two are combined in
/// the refresh path — the validator runs first (it may decrypt or convert the
/// body in place), and this classifies what is left.
enum SubscriptionContent {
  /// The body carries a recognised subscription with nodes to connect through.
  usable,

  /// The body is empty, or a format that cannot be a subscription: an error
  /// page, a blank answer, a config with zero nodes. It must not replace what
  /// is on disk.
  empty,

  /// The body could not be read as any format the app knows, but it is not
  /// obviously empty (an encrypted config, a raw WireGuard file). The app
  /// cannot prove it has nodes, so it must not guess: the original is kept and
  /// the blocker is reported instead.
  unknown,
}

/// Classifies a body that the core validator has already accepted.
///
/// Runs on the validated bytes, not the raw download: an age-encrypted config
/// has already been decrypted in place by then, so its nodes are visible and it
/// is judged on what it actually holds rather than on the ciphertext the parser
/// could not read.
SubscriptionContent classifySubscriptionContent(Uint8List bytes) {
  if (bytes.length < 16) return SubscriptionContent.empty;
  final text = utf8.decode(bytes, allowMalformed: true);
  if (text.trim().isEmpty) return SubscriptionContent.empty;

  final format = detectFormat(text);
  switch (format) {
    case SubscriptionFormat.xray:
      // A recognised shape is not enough: a list of links that decode to
      // nothing, or a config with no outbounds, is still "effectively empty".
      return xrayHasNodes(text)
          ? SubscriptionContent.usable
          : SubscriptionContent.empty;
    case SubscriptionFormat.mihomo:
      // A config the engine can load but with nothing to connect through is
      // "effectively empty": replacing a working list with it would drop the
      // connection. Remote providers count — they bring their own nodes.
      return mihomoHasNodes(text)
          ? SubscriptionContent.usable
          : SubscriptionContent.empty;
    case null:
      break;
  }

  // A mihomo document detectFormat did not name — e.g. providers only — is
  // still mihomo; judge it by its nodes.
  if (mihomoHasNodes(text)) return SubscriptionContent.usable;
  if (_looksOpaque(text)) return SubscriptionContent.unknown;
  return SubscriptionContent.empty;
}

/// True when a mihomo body names at least one node, inline or via a provider.
///
/// A body the YAML reader cannot open is not a "zero node" config: it is an
/// unreadable one, and the caller must treat it as unknown rather than empty.
bool mihomoHasNodes(String body) {
  Object? document;
  try {
    document = loadYaml(body);
  } catch (_) {
    return false;
  }
  if (document is! Map) return false;
  final proxies = document['proxies'];
  if (proxies is List && proxies.isNotEmpty) return true;
  final providers = document['proxy-providers'];
  if (providers is Map && providers.isNotEmpty) return true;
  return false;
}

/// True when an Xray body carries at least one runnable node: a share link, or
/// a server inside a ready client config that actually names an endpoint. A
/// config with only `inbounds` (no outbound to connect through) is not a node.
bool xrayHasNodes(String body) {
  if (parseShareLinks(body).isNotEmpty) return true;
  return parseXraySubscription(body).any(
    (server) => server.address.isNotEmpty || server.port > 0,
  );
}

/// True when a body is real but in a form the YAML reader cannot see nodes in.
///
/// An age-encrypted blob carries its header in plaintext, and a raw
/// WireGuard/AmneziaWG file is INI-shaped. Both are valid configs the reader
/// cannot count nodes in, so they are unknown, never empty.
bool _looksOpaque(String text) {
  final head = text.trimLeft();
  if (head.startsWith('age-encryption.org/v1')) return true;
  if (RegExp(r'^\s*\[Interface\]', multiLine: true).hasMatch(text)) return true;
  return false;
}
