import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:fl_clash/common/trash.dart';
import 'package:fl_clash/models/profile.dart';

import 'profile_private_path.dart';
import 'profile_rollback.dart';
import 'profile_rollback_rotation.dart';

/// A persisted verdict that one exact snapshot revision was the last one the
/// core reported connected for. It is written to disk and read back — never
/// only an in-memory launch verdict — so a restart cannot resurrect a version
/// the core never confirmed.
class RollbackWorking {
  const RollbackWorking({
    required this.snapshotSha256,
    required this.revisionKey,
    required this.connectedAt,
  });

  /// SHA-256 of the snapshot manifest this verdict certifies. A verdict whose
  /// digest no longer matches the snapshot on disk is not a working version.
  final String snapshotSha256;

  /// [rollbackRevisionKey] of the exact saved revision the verdict was for.
  final String revisionKey;

  /// When the core last reported the revision connected.
  final DateTime connectedAt;

  Map<String, Object?> toJson() => {
    'version': 1,
    'snapshotSha256': snapshotSha256,
    'revisionKey': revisionKey,
    'connectedAtMicros': connectedAt.microsecondsSinceEpoch,
  };

  static RollbackWorking? fromJson(Object? data) {
    if (data is! Map) return null;
    if (data['version'] != 1) return null;
    final sha = data['snapshotSha256'];
    final revision = data['revisionKey'];
    final at = data['connectedAtMicros'];
    if (sha is! String || !RegExp(r'^[0-9a-f]{64}$').hasMatch(sha)) return null;
    if (revision is! String || at is! num) return null;
    return RollbackWorking(
      snapshotSha256: sha,
      revisionKey: revision,
      connectedAt: DateTime.fromMicrosecondsSinceEpoch(at.toInt()),
    );
  }
}

int _serial = 0;
String _token() =>
    '${pid}_${DateTime.now().microsecondsSinceEpoch}_${_serial++}';

/// The sidecar that carries the working verdict, beside the snapshot directory.
String rollbackWorkingPath(String profilePath) =>
    '$profilePath.rollback.working.json';

/// Records the connected verdict atomically: staged whole, flushed, then
/// swapped in. A previous marker is retained (quarantined), never deleted.
Future<void> recordRollbackWorking(
  String profilePath, {
  required String snapshotSha256,
  required String revisionKey,
  DateTime? connectedAt,
}) async {
  final target = File(rollbackWorkingPath(profilePath));
  final staging = File('${target.path}.staging.${_token()}');
  await staging.parent.create(recursive: true);
  await staging.writeAsString(
    jsonEncode(
      RollbackWorking(
        snapshotSha256: snapshotSha256,
        revisionKey: revisionKey,
        connectedAt: connectedAt ?? DateTime.now(),
      ).toJson(),
    ),
    flush: true,
  );
  if (await target.exists()) {
    await target.rename('${target.path}.retained.${_token()}');
  }
  await staging.rename(target.path);
}

/// Reads the persisted verdict, but only when it still certifies the snapshot
/// and revision that are live on disk. A missing or corrupt marker, a marker
/// for a snapshot that is gone, and a marker whose revision does not match the
/// snapshot's own revision all read as null: nothing to roll back to.
Future<RollbackWorking?> readRollbackWorking(String profilePath) async {
  final current = await rollbackSnapshotSha(profilePath);
  if (current == null) return null;
  final snapshotRevision = await rollbackSnapshotRevisionKey(profilePath);
  final snapshot = await loadProfileRollback(profilePath);
  if (snapshot != null &&
      snapshot.meta.connectedAt != null &&
      snapshot.meta.revisionKey == snapshotRevision) {
    return RollbackWorking(
      snapshotSha256: current,
      revisionKey: snapshotRevision!,
      connectedAt: snapshot.meta.connectedAt!,
    );
  }
  final file = File(rollbackWorkingPath(profilePath));
  if (!await file.exists()) return null;
  final Object? data;
  try {
    data = jsonDecode(await file.readAsString());
  } catch (_) {
    return null;
  }
  final working = RollbackWorking.fromJson(data);
  if (working == null) return null;
  if (working.snapshotSha256 != current) return null;
  if (working.revisionKey != snapshotRevision) return null;
  return working;
}

/// Drops the working verdict when the profile goes away. The marker is moved to
/// the platform Trash (or quarantined), never permanently deleted; a move that
/// fails leaves it in place rather than losing the record.
Future<void> clearRollbackWorking(String profilePath) async {
  final path = rollbackWorkingPath(profilePath);
  if (!await File(path).exists()) return;
  await moveToTrash(path);
}

String liveWorkingPath(String profilePath) => '$profilePath.rollback.live.json';

/// Match the actual saved files as well as the database revision: a late core
/// callback must never certify bytes that were replaced during a refresh.
Future<String?> _liveDigest(String profilePath) async {
  final main = File(profilePath);
  if (!await main.exists()) return null;
  final xray = File('$profilePath.xray.txt');
  final mainHash = sha256.convert(await main.readAsBytes());
  final siblingHash = await xray.exists()
      ? sha256.convert(await xray.readAsBytes()).toString()
      : '-';
  final variants = await liveRollbackVariants(profilePath);
  if (variants.isEmpty) return '$mainHash:$siblingHash';
  final ids = variants.keys.toList()..sort();
  return '$mainHash:$siblingHash:${jsonEncode({for (final id in ids) id: sha256.convert(variants[id]!).toString()})}';
}

/// Persist the exact revision the core reported connected. The snapshot created
/// by the next refresh inherits this timestamp only if its outgoing bytes match.
Future<void> recordLiveWorking(
  String profilePath,
  Profile profile, {
  required String expectedDigest,
  DateTime? connectedAt,
}) async {
  final digest = await _liveDigest(profilePath);
  if (digest == null || digest != expectedDigest) return;
  final target = File(liveWorkingPath(profilePath));
  final staged = File('${target.path}.staging.${_token()}');
  await staged.writeAsString(
    jsonEncode({
      'revisionKey': rollbackRevisionKey(profile),
      'fileDigest': digest,
      'connectedAtMicros':
          (connectedAt ?? DateTime.now()).microsecondsSinceEpoch,
    }),
    flush: true,
  );
  await secureProfilePrivatePath(staged.path, directory: false);
  if (await target.exists()) {
    await target.rename('${target.path}.retained.${_token()}');
  }
  await staged.rename(target.path);
}

Future<String?> captureLiveWorkingDigest(String profilePath) =>
    _liveDigest(profilePath);

Future<DateTime?> readLiveWorking(String profilePath, Profile profile) async {
  final marker = File(liveWorkingPath(profilePath));
  if (!await marker.exists()) return null;
  final Object? data;
  try {
    data = jsonDecode(await marker.readAsString());
  } catch (_) {
    return null;
  }
  if (data is! Map || data['revisionKey'] != rollbackRevisionKey(profile)) {
    return null;
  }
  final at = data['connectedAtMicros'];
  if (at is! num || data['fileDigest'] != await _liveDigest(profilePath)) {
    return null;
  }
  return DateTime.fromMicrosecondsSinceEpoch(at.toInt());
}

Future<void> clearLiveWorking(String profilePath) async {
  final path = liveWorkingPath(profilePath);
  if (await File(path).exists()) await moveToTrash(path);
  final parent = File(profilePath).parent;
  if (!await parent.exists()) return;
  final prefix = '${File(profilePath).uri.pathSegments.last}.rollback.live-config.';
  await for (final entry in parent.list(followLinks: false)) {
    final name = entry.uri.pathSegments.last;
    if (!name.startsWith(prefix) || !name.endsWith('.json')) {
      continue;
    }
    if (await FileSystemEntity.type(entry.path, followLinks: false) !=
        FileSystemEntityType.file) {
      continue;
    }
    await moveToTrash(entry.path);
  }
}

/// Windows refuses `:` in a file name component (`ERROR_INVALID_NAME`, errno
/// 123), but the working-config key legitimately carries it — `simple:xray:…`.
/// The key is therefore encoded *for the file name only*: `%` and the characters
/// Windows reserves become `%XX`. Keys match `^[a-z0-9:.-]+$`, so `%` can never
/// appear in one and the mapping is injective — two keys cannot share a marker,
/// per-config isolation is untouched, and every stored or compared identifier
/// stays the original raw key.
const _markerNameEscapes = <int, String>{
  0x25: '%25', // %
  0x3C: '%3C', // <
  0x3E: '%3E', // >
  0x3A: '%3A', // :
  0x22: '%22', // "
  0x2F: '%2F', // /
  0x5C: '%5C', // backslash
  0x7C: '%7C', // |
  0x3F: '%3F', // ?
  0x2A: '%2A', // *
};

String _markerName(String key) {
  final buffer = StringBuffer();
  for (final rune in key.runes) {
    final escaped = _markerNameEscapes[rune];
    if (escaped != null) {
      buffer.write(escaped);
    } else if (rune < 0x20 || rune == 0x7f) {
      buffer.write('%${rune.toRadixString(16).toUpperCase().padLeft(2, '0')}');
    } else {
      buffer.writeCharCode(rune);
    }
  }
  return buffer.toString();
}

/// The on-disk marker for [key]. Valid on every platform by construction.
String liveConfigMarkerPath(String profilePath, String key) =>
    '$profilePath.rollback.live-config.${_markerName(key)}.json';

/// The name used before the encoding existed. Only ever readable where the
/// platform accepts `:` (never Windows); kept so an existing record is not
/// orphaned by the upgrade.
String _legacyLiveConfigMarkerPath(String profilePath, String key) =>
    '$profilePath.rollback.live-config.$key.json';

/// A core verdict for the exact file consumed by one configuration row.
/// `key` distinguishes Network, legacy Simple, and discovered variants even
/// when two modes happen to read the same main file.
Future<bool> recordLiveConfigWorking(
  String profilePath,
  String key,
  String member, {
  String? expectedSha256,
  DateTime? connectedAt,
}) async {
  if (!RegExp(r'^[a-z0-9:.-]+$').hasMatch(key)) {
    throw ArgumentError.value(key, 'key');
  }
  final path = member == 'main'
      ? profilePath
      : member == 'xray'
      ? '$profilePath.xray.txt'
      : '$profilePath.$member';
  final file = File(path);
  if (await FileSystemEntity.type(path, followLinks: false) !=
      FileSystemEntityType.file) {
    return false;
  }
  final digest = sha256.convert(await file.readAsBytes()).toString();
  if (expectedSha256 == null || digest != expectedSha256) return false;
  final marker = File(liveConfigMarkerPath(profilePath, key));
  final staged = File('${marker.path}.staging.${_token()}');
  await staged.writeAsString(
    jsonEncode({
      'member': member,
      'sha256': digest,
      'connectedAtMicros':
          (connectedAt ?? DateTime.now()).microsecondsSinceEpoch,
    }),
    flush: true,
  );
  await secureProfilePrivatePath(staged.path, directory: false);
  if (await marker.exists()) {
    await marker.rename('${marker.path}.retained.${_token()}');
  }
  await staged.rename(marker.path);
  return true;
}

Future<bool> readLiveConfigWorking(
  String profilePath,
  String key,
  String member,
) async => await readLiveConfigWorkingRecord(profilePath, key, member) != null;

/// Legacy markers have no recorded success time; never invent one for them.
Future<({String sha256, DateTime? connectedAt})?> readLiveConfigWorkingRecord(
  String profilePath,
  String key,
  String member,
) async {
  if (!RegExp(r'^[a-z0-9:.-]+$').hasMatch(key)) return null;
  var marker = File(liveConfigMarkerPath(profilePath, key));
  if (!await marker.exists()) {
    // A record written before the file-name encoding existed is still a valid
    // record on platforms that accept `:`. Read it in place; never migrate it.
    final legacy = File(_legacyLiveConfigMarkerPath(profilePath, key));
    if (!await legacy.exists()) return null;
    marker = legacy;
  }
  try {
    final data = jsonDecode(await marker.readAsString());
    final path = member == 'main'
        ? profilePath
        : member == 'xray'
        ? '$profilePath.xray.txt'
        : '$profilePath.$member';
    final file = File(path);
    if (data is! Map ||
        data['member'] != member ||
        await FileSystemEntity.type(path, followLinks: false) !=
            FileSystemEntityType.file) {
      return null;
    }
    final digest = sha256.convert(await file.readAsBytes()).toString();
    if (data['sha256'] != digest) return null;
    final at = data['connectedAtMicros'];
    return (
      sha256: digest,
      connectedAt: at is num
          ? DateTime.fromMicrosecondsSinceEpoch(at.toInt())
          : null,
    );
  } catch (_) {
    return null;
  }
}

Future<bool> hasLiveConfigWorking(String profilePath, Profile profile) async {
  final members = <String, String>{
    'network:mihomo': 'main',
    'simple:xray:legacy': 'xray',
    'simple:wireguard:legacy': 'main',
    'simple:amneziawg:legacy': 'main',
    for (final variant in profile.subscriptionVariants)
      'simple:${variant.format.name}:${variant.id}':
          variant.id == ProfileExtension.primaryXrayVariantId
              ? 'xray'
              : rollbackVariantMemberName(variant.id),
  };
  for (final entry in members.entries) {
    if (await readLiveConfigWorking(profilePath, entry.key, entry.value)) {
      return true;
    }
  }
  return false;
}
