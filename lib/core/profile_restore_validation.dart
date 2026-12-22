import 'dart:convert';

import 'package:yaml/yaml.dart';

import 'portal_document.dart';
import 'profile_rollback.dart';
import 'profile_rollback_rotation.dart';
import 'subscription_health.dart';
import 'xray_subscription.dart';

/// Validate the exact in-memory bytes the transaction will install. Integrity
/// of a sealed snapshot alone says nothing about whether a core can read it.
void validateConfigRestore(
  ProfileRollback snapshot,
  String key,
  String member,
) {
  final bytes = switch (member) {
    'main' => snapshot.mainFile,
    'xray' => snapshot.xraySibling,
    _ => snapshot.variants[rollbackVariantId(member)],
  };
  if (bytes == null) throw const FormatException('Missing restore config');
  final body = utf8.decode(bytes);
  if (key.startsWith('simple:xray:')) {
    final servers = parseXraySubscription(body);
    if (servers.isEmpty || !xrayHealth(body).usable) {
      throw const FormatException('Unreadable Xray restore config');
    }
    jsonDecode(portalChildDocument(servers, selected: servers.first.name));
  } else {
    final yaml = loadYaml(body);
    if (yaml is! Map || yaml.isEmpty) {
      throw const FormatException('Unreadable Mihomo restore config');
    }
  }
}

void validateProfileRestore(ProfileRollback snapshot) {
  validateConfigRestore(snapshot, 'network:mihomo', 'main');
  if (snapshot.xraySibling != null) {
    validateConfigRestore(snapshot, 'simple:xray:legacy', 'xray');
  }
  for (final id in snapshot.variants.keys) {
    final variant = snapshot.meta.subscriptionVariants
        .where((variant) => variant.id == id)
        .firstOrNull;
    if (variant == null) {
      throw const FormatException('Unknown restore variant');
    }
    validateConfigRestore(
      snapshot,
      'simple:${variant.format.name}:$id',
      rollbackVariantMemberName(id),
    );
  }
}
