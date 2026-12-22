import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/trash.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';

import 'profile_private_path.dart';
import 'profile_rollback_rotation.dart';
import 'refresh_generation.dart';
import 'profile_rollback_working.dart';

export 'profile_rollback_rotation.dart' show RollbackFiles;

/// One accepted version of a profile, kept beside it so the owner can step
/// back to it from the details menu.
///
/// A refresh that is about to publish a *different* config first stores the
/// version it is replacing: the main file, the second core's sibling body, the
/// endpoint cache, every `.simple.<id>.txt` variant, and the profile metadata
/// those files describe. The snapshot is never the live copy — it is staged
/// whole and swapped in only once every byte is on disk, so the previous valid
/// snapshot survives any interruption.
class ProfileRollback {
  const ProfileRollback({
    required this.mainFile,
    required this.meta,
    this.xraySibling,
    this.endpoints,
    this.variants = const {},
  });

  final Uint8List mainFile;
  final ProfileRollbackMeta meta;
  final Uint8List? xraySibling;
  final Uint8List? endpoints;

  /// The `.simple.<id>.txt` variant bodies, keyed by variant id. The primary
  /// xray variant's body is [xraySibling]; it is never listed here.
  final Map<String, Uint8List> variants;
}

/// The metadata that describes one version, without the UI-only fields a
/// rollback must not touch (selection, unfolded groups, overrides).
class ProfileRollbackMeta {
  const ProfileRollbackMeta({
    required this.label,
    required this.url,
    required this.ageSecretKey,
    required this.autoUpdateDuration,
    this.lastUpdateDate,
    this.subscriptionInfo,
    this.providerHeaders = const {},
    this.sendDeviceHeaders = true,
    this.subscriptionVariants = const [],
    this.revisionKey = '',
    this.connectedAt,
    this.workingConfigs = const {},
    this.configConnectedAt = const {},
  });

  factory ProfileRollbackMeta.fromProfile(Profile profile) =>
      ProfileRollbackMeta(
        label: profile.label,
        url: profile.url,
        ageSecretKey: profile.ageSecretKey,
        autoUpdateDuration: profile.autoUpdateDuration,
        lastUpdateDate: profile.lastUpdateDate,
        subscriptionInfo: profile.subscriptionInfo,
        providerHeaders: profile.providerHeaders,
        sendDeviceHeaders: profile.sendDeviceHeaders,
        subscriptionVariants: profile.subscriptionVariants,
        revisionKey: rollbackRevisionKey(profile),
      );

  factory ProfileRollbackMeta.fromJson(Map<String, Object?> json) {
    final info = json['subscriptionInfo'];
    final lastUpdate = json['lastUpdateDateMicros'];
    final headers = json['providerHeaders'];
    final variants = json['subscriptionVariants'];
    return ProfileRollbackMeta(
      label: '${json['label'] ?? ''}',
      url: '${json['url'] ?? ''}',
      ageSecretKey: '${json['ageSecretKey'] ?? ''}',
      autoUpdateDuration: Duration(
        milliseconds: (json['autoUpdateDurationMs'] as num?)?.toInt() ?? 0,
      ),
      lastUpdateDate: lastUpdate is num
          ? DateTime.fromMicrosecondsSinceEpoch(lastUpdate.toInt())
          : null,
      subscriptionInfo: info is Map
          ? SubscriptionInfo.fromJson(Map<String, Object?>.from(info))
          : null,
      providerHeaders: {
        if (headers is Map)
          for (final entry in headers.entries) '${entry.key}': '${entry.value}',
      },
      sendDeviceHeaders: json['sendDeviceHeaders'] is bool
          ? json['sendDeviceHeaders'] as bool
          : true,
      subscriptionVariants: variants is List
          ? [
              for (final item in variants)
                if (item is Map)
                  ?SubscriptionVariant.tryFromJson(
                    Map<String, Object?>.from(item),
                  ),
            ]
          : const [],
      revisionKey: '${json['revisionKey'] ?? ''}',
      connectedAt: json['connectedAtMicros'] is num
          ? DateTime.fromMicrosecondsSinceEpoch(
              (json['connectedAtMicros'] as num).toInt(),
            )
          : null,
      workingConfigs: {
        if (json['workingConfigs'] is Map)
          for (final entry in (json['workingConfigs'] as Map).entries)
            if (entry.key is String && entry.value is String)
              entry.key as String: entry.value as String,
      },
      configConnectedAt: {
        if (json['configConnectedAtMicros'] is Map)
          for (final entry in (json['configConnectedAtMicros'] as Map).entries)
            if (entry.key is String && entry.value is num)
              entry.key as String: DateTime.fromMicrosecondsSinceEpoch(
                (entry.value as num).toInt(),
              ),
      },
    );
  }

  final String label;
  final String url;
  final String ageSecretKey;
  final Duration autoUpdateDuration;
  final DateTime? lastUpdateDate;
  final SubscriptionInfo? subscriptionInfo;
  final Map<String, String> providerHeaders;

  /// Whether downloads carried the device id headers for the version this
  /// snapshot describes. Restored as part of the accepted generation.
  final bool sendDeviceHeaders;

  /// The Simple variants this version knew, so a restore reproduces the same
  /// variant list as the restored `.simple.<id>.txt` files.
  final List<SubscriptionVariant> subscriptionVariants;

  /// [rollbackRevisionKey] of the version this snapshot describes. A working
  /// verdict must carry the same key to count for this snapshot.
  final String revisionKey;
  final DateTime? connectedAt;

  /// Row identity -> file member, certified by a core connection.
  final Map<String, String> workingConfigs;
  final Map<String, DateTime> configConnectedAt;

  Map<String, Object?> toJson() => {
    'label': label,
    'url': url,
    'ageSecretKey': ageSecretKey,
    'autoUpdateDurationMs': autoUpdateDuration.inMilliseconds,
    'lastUpdateDateMicros': lastUpdateDate?.microsecondsSinceEpoch,
    'subscriptionInfo': subscriptionInfo?.toJson(),
    'providerHeaders': providerHeaders,
    'sendDeviceHeaders': sendDeviceHeaders,
    'subscriptionVariants': [
      for (final variant in subscriptionVariants) variant.toJson(),
    ],
    'revisionKey': revisionKey,
    'connectedAtMicros': connectedAt?.microsecondsSinceEpoch,
    'workingConfigs': workingConfigs,
    'configConnectedAtMicros': configConnectedAt.map(
      (key, at) => MapEntry(key, at.microsecondsSinceEpoch),
    ),
  };
}

Future<Directory> _stageSnapshot(
  String profilePath,
  ProfileRollback snapshot, {
  PrivatePathPolicy? privatePathPolicy,
}) async {
  final staging = Directory('$profilePath.rollback.staging.$uniqueId');
  final secure =
      privatePathPolicy ??
      (String path, bool directory) =>
          secureProfilePrivatePath(path, directory: directory);
  try {
    await secure(staging.parent.path, true);
    await staging.create(recursive: true);
    await secure(staging.path, true);
    final members = <String, List<int>>{
      'main': snapshot.mainFile,
      if (snapshot.xraySibling != null) 'xray': snapshot.xraySibling!,
      if (snapshot.endpoints != null) 'endpoints.json': snapshot.endpoints!,
      for (final entry in snapshot.variants.entries)
        rollbackVariantMemberName(entry.key): entry.value,
      'meta.json': utf8.encode(jsonEncode(snapshot.meta.toJson())),
    };
    for (final entry in members.entries) {
      final path = '${staging.path}/${entry.key}';
      await File(path).writeAsBytes(entry.value, flush: true);
      await secure(path, false);
    }
    await sealRollbackSnapshot(
      staging.path,
      File(profilePath).uri.pathSegments.last,
    );
    await secure('${staging.path}/manifest.json', false);
    return staging;
  } catch (_) {
    await moveToTrash(staging.path);
    rethrow;
  }
}

/// Keep every accepted download, including the first and identical responses.
/// These immutable receipts are independent of the core-confirmed restore slots.
/// Downloading or parsing a body never certifies it as working.
Future<void> backupProfileDownload(
  Profile profile,
  String profilePath, {
  required RollbackFiles files,
  required Map<String, Uint8List> variants,
}) async {
  final staged = await _stageSnapshot(
    profilePath,
    ProfileRollback(
      mainFile: files.main,
      xraySibling: files.xray,
      endpoints: files.endpoints,
      variants: variants,
      meta: ProfileRollbackMeta.fromProfile(profile),
    ),
  );
  await staged.rename('$profilePath.rollback.download.$uniqueId');
}

String _rollbackDirPath(String profilePath) => '$profilePath.rollback';

/// A stable private history slot for one concrete row. The hash keeps row
/// punctuation out of filesystem names and prevents keys sharing a slot.
String configRollbackDirPath(String profilePath, String key) {
  if (!RegExp(r'^[a-z0-9:.-]+$').hasMatch(key)) {
    throw ArgumentError.value(key, 'key');
  }
  return '$profilePath.rollback.config.${sha256.convert(utf8.encode(key))}';
}

/// The exact identity of a saved profile revision: every field the database
/// persists and a save stamps. A version counts "working" only for this exact
/// identity — a different url, age secret key, device-header flag or update
/// second is a different revision and must not inherit the verdict.
String rollbackRevisionKey(Profile profile) {
  final revision = profile.fileRevision;
  return jsonEncode({
    'url': revision.url,
    'ageSecretKey': revision.ageSecretKey,
    'sendDeviceHeaders': revision.sendDeviceHeaders,
    'lastUpdateSeconds': revision.lastUpdateSeconds,
  });
}

/// Stores the version [profile] describes as the rollback target, reading the
/// files from [profilePath] before they are replaced. A missing main file
/// means there was no accepted version yet, and nothing is stored.
///
/// The generation is staged in a fresh directory and swapped into place only
/// after every byte is written, so a failure at any point leaves the previous
/// snapshot — or none — exactly as it was.
///
/// [nextVariants] names the incoming `.simple.<id>.txt` bodies (id → bytes), so
/// a refresh whose only change is a variant body still produces distinguishable
/// generations instead of an "indistinguishable" failure.
Future<void> snapshotProfileRollback(
  Profile profile,
  String profilePath, {
  required RollbackFiles nextFiles,
  Map<String, Uint8List> nextVariants = const {},
  DateTime? connectedAt,
  PrivatePathPolicy? privatePathPolicy,
  String? configKey,
  String? configMember,
}) async {
  if ((configKey == null) != (configMember == null)) {
    throw ArgumentError('config key and member must be supplied together');
  }
  if (configKey != null) {
    final existing = configRollbackDirPath(profilePath, configKey);
    if (await validateRollbackSnapshot(
      existing,
      File(profilePath).uri.pathSegments.last,
    )) {
      final saved = await loadProfileRollback(
        profilePath,
        configKey: configKey,
      );
      if (saved?.meta.workingConfigs[configKey] != configMember) {
        throw StateError('config history key mismatch');
      }
      return;
    }
  }
  if (await rollbackRotationPending(profilePath)) {
    throw StateError('pending rollback rotation requires startup recovery');
  }
  final mainFile = File(profilePath);
  if (!await mainFile.exists()) return;

  final mainBytes = await mainFile.readAsBytes();
  final xray = File('$profilePath.xray.txt');
  for (final path in [xray.path, '$profilePath.endpoints.json']) {
    final type = await FileSystemEntity.type(path, followLinks: false);
    if (type != FileSystemEntityType.file &&
        type != FileSystemEntityType.notFound) {
      throw FileSystemException('rollback member is not a regular file', path);
    }
  }
  final xrayBytes = await xray.exists() ? await xray.readAsBytes() : null;
  final endpoints = File('$profilePath.endpoints.json');
  final endpointsBytes = await endpoints.exists()
      ? await endpoints.readAsBytes()
      : null;
  final liveVariants = await liveRollbackVariants(profilePath);
  final configMembers = <String, String>{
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
  final workingConfigs = <String, String>{};
  final configConnectedAt = <String, DateTime>{};
  for (final entry in configMembers.entries) {
    final working = await readLiveConfigWorkingRecord(
      profilePath,
      entry.key,
      entry.value,
    );
    final savedBytes = switch (entry.value) {
      'main' => mainBytes,
      'xray' => xrayBytes,
      _ => liveVariants[rollbackVariantId(entry.value)],
    };
    if (working != null &&
        savedBytes != null &&
        working.sha256 == sha256.convert(savedBytes).toString()) {
      workingConfigs[entry.key] = entry.value;
      if (working.connectedAt != null) {
        configConnectedAt[entry.key] = working.connectedAt!;
      }
    }
  }
  final meta = ProfileRollbackMeta(
    label: profile.label,
    url: profile.url,
    ageSecretKey: profile.ageSecretKey,
    autoUpdateDuration: profile.autoUpdateDuration,
    lastUpdateDate: profile.lastUpdateDate,
    subscriptionInfo: profile.subscriptionInfo,
    providerHeaders: profile.providerHeaders,
    sendDeviceHeaders: profile.sendDeviceHeaders,
    subscriptionVariants: profile.subscriptionVariants,
    revisionKey: rollbackRevisionKey(profile),
    connectedAt: configKey == null ? connectedAt : configConnectedAt[configKey],
    configConnectedAt: configConnectedAt,
    workingConfigs: configKey == null
        ? workingConfigs
        : {configKey: configMember!},
  );

  final staging = await _stageSnapshot(
    profilePath,
    ProfileRollback(
      mainFile: mainBytes,
      xraySibling: xrayBytes,
      endpoints: endpointsBytes,
      variants: liveVariants,
      meta: meta,
    ),
    privatePathPolicy: privatePathPolicy,
  );
  try {
    if (configKey != null) {
      if (workingConfigs[configKey] != configMember) {
        throw StateError('config was not core-connected');
      }
      final destination = configRollbackDirPath(profilePath, configKey);
      if (await FileSystemEntity.type(destination, followLinks: false) !=
          FileSystemEntityType.notFound) {
        throw StateError('config history appeared during publication');
      }
      await staging.rename(destination);
      return;
    }
    await publishRollbackRotation(
      profilePath,
      staging.path,
      before: rollbackFileIdentity((
        main: mainBytes,
        xray: xrayBytes,
        endpoints: endpointsBytes,
      ), variants: liveVariants),
      after: rollbackFileIdentity(nextFiles, variants: nextVariants),
    );
  } catch (_) {
    if (!await moveToTrash(staging.path)) {
      throw StateError(
        'rollback staging could not be quarantined: ${staging.path}',
      );
    }
    rethrow;
  }
}

/// True when a rollback target exists for this profile.
Future<bool> hasProfileRollback(String profilePath) async {
  try {
    if (await rollbackRotationPending(profilePath)) return false;
    return await validateRollbackSnapshot(
      _rollbackDirPath(profilePath),
      File(profilePath).uri.pathSegments.last,
    );
  } catch (_) {
    return false;
  }
}

/// Loads the stored version for [profilePath], or null when there is none.
Future<ProfileRollback?> loadProfileRollback(
  String profilePath, {
  String? configKey,
}) async {
  if (await rollbackRotationPending(profilePath)) return null;
  final dir = Directory(
    configKey == null
        ? _rollbackDirPath(profilePath)
        : configRollbackDirPath(profilePath, configKey),
  );
  if (!await validateRollbackSnapshot(
    dir.path,
    File(profilePath).uri.pathSegments.last,
  )) {
    return null;
  }
  final metaFile = File('${dir.path}/meta.json');
  if (!await metaFile.exists()) return null;
  final mainFile = File('${dir.path}/main');
  if (!await mainFile.exists()) return null;
  final meta = ProfileRollbackMeta.fromJson(
    Map<String, Object?>.from(jsonDecode(await metaFile.readAsString()) as Map),
  );

  Future<Uint8List?> read(String name) async {
    final file = File('${dir.path}/$name');
    if (!await file.exists()) return null;
    return file.readAsBytes();
  }

  final variants = <String, Uint8List>{};
  final entries = await dir.list(followLinks: false).toList();
  for (final entity in entries) {
    final name = File(entity.path).uri.pathSegments.last;
    final id = rollbackVariantId(name);
    if (id == null) continue;
    variants[id] = await File(entity.path).readAsBytes();
  }

  return ProfileRollback(
    mainFile: await mainFile.readAsBytes(),
    meta: meta,
    xraySibling: await read('xray'),
    endpoints: await read('endpoints.json'),
    variants: variants,
  );
}

/// Drops the stored version, when the profile itself goes away. The snapshot is
/// moved to the platform Trash (or quarantined), never permanently deleted; if
/// that fails the snapshot is retained rather than removed.
Future<void> clearProfileRollback(String profilePath) async {
  final paths = <String>[_rollbackDirPath(profilePath)];
  final parent = File(profilePath).parent;
  if (await parent.exists()) {
    final prefix = '${File(profilePath).uri.pathSegments.last}.rollback.config.';
    await for (final entry in parent.list(followLinks: false)) {
      final name = File(entry.path).uri.pathSegments.last;
      if (name.startsWith(prefix) &&
          RegExp(r'^[0-9a-f]{64}$').hasMatch(name.substring(prefix.length))) {
        paths.add(entry.path);
      }
    }
  }
  for (final path in paths) {
    if (await FileSystemEntity.type(path, followLinks: false) ==
        FileSystemEntityType.notFound) {
      continue;
    }
    if (!await moveToTrash(path)) {
      commonPrint.log(
        'rollback retained: could not move $path to the trash',
        logLevel: LogLevel.warning,
      );
    }
  }
}

/// SHA-256 of the current snapshot's manifest, or null when there is no
/// resolved, valid snapshot for [profilePath]. A pending rotation resolves to
/// nothing here: the intent is not yet an accepted generation.
Future<String?> rollbackSnapshotSha(
  String profilePath, {
  String? configKey,
}) async {
  if (await rollbackRotationPending(profilePath)) return null;
  final dir = Directory(
    configKey == null
        ? _rollbackDirPath(profilePath)
        : configRollbackDirPath(profilePath, configKey),
  );
  final owner = File(profilePath).uri.pathSegments.last;
  if (!await validateRollbackSnapshot(dir.path, owner)) return null;
  final manifest = File('${dir.path}/manifest.json');
  if (!await manifest.exists()) return null;
  return sha256.convert(await manifest.readAsBytes()).toString();
}

/// The revision key the current snapshot records, or null when none exists.
Future<String?> rollbackSnapshotRevisionKey(String profilePath) async {
  if (await rollbackSnapshotSha(profilePath) == null) return null;
  final metaFile = File('${_rollbackDirPath(profilePath)}/meta.json');
  if (!await metaFile.exists()) return null;
  final meta = ProfileRollbackMeta.fromJson(
    Map<String, Object?>.from(jsonDecode(await metaFile.readAsString()) as Map),
  );
  return meta.revisionKey;
}

/// Finalizes a just-published rotation so the snapshot is readable at once,
/// without waiting for the next startup recovery. Returns true when an intent
/// was pending and has been resolved. Only bootstrap and the coordinator call
/// this: a runtime reader must not reconcile an active refresh.
Future<bool> resolveRollbackRotation(String profilePath) async {
  if (!await rollbackRotationPending(profilePath)) return false;
  await recoverRollbackRotations(File(profilePath).parent.path);
  return true;
}

/// Restores the stored version's files to the live profile, transactionally and
/// recoverably. The main file, any present siblings and every recorded variant
/// are published through the variant-aware generation journal (crash-
/// recoverable); members the snapshot records as absent are moved to the
/// platform Trash (or quarantined), never deleted.
/// Returns the applied snapshot, or null when there is none. On any failure the
/// live files are left as they were and the error propagates.
Future<ProfileRollback?> restoreProfileRollbackFiles(
  String profilePath, {
  Future<bool> Function(String path)? quarantine,
}) async {
  final trash = quarantine ?? moveToTrash;
  await resolveRollbackRotation(profilePath);
  final snapshot = await loadProfileRollback(profilePath);
  if (snapshot == null) return null;

  final target = File(profilePath);
  final suffix = uniqueId;
  final staging = File('${target.path}.restore.$suffix.tmp');
  final stagedXray = File('${target.path}.xray.txt.restore.$suffix.tmp');
  final stagedEndpoints = File(
    '${target.path}.endpoints.json.restore.$suffix.tmp',
  );
  final stagedVariants = <String, File>{};
  try {
    await staging.safeWriteAsBytes(snapshot.mainFile);
    final members = <({String live, String staged})>[
      (live: target.path, staged: staging.path),
    ];
    if (snapshot.xraySibling != null) {
      await stagedXray.safeWriteAsBytes(snapshot.xraySibling!);
      members.add((live: '${target.path}.xray.txt', staged: stagedXray.path));
    }
    if (snapshot.endpoints != null) {
      await stagedEndpoints.safeWriteAsBytes(snapshot.endpoints!);
      members.add((
        live: '${target.path}.endpoints.json',
        staged: stagedEndpoints.path,
      ));
    }
    for (final entry in snapshot.variants.entries) {
      final live = File(
        '${target.path}.${rollbackVariantMemberName(entry.key)}',
      );
      final staged = File('${live.path}.restore.$suffix.tmp');
      await staged.safeWriteAsBytes(entry.value);
      stagedVariants[entry.key] = staged;
      members.add((live: live.path, staged: staged.path));
    }
    await RefreshGeneration.publish(target.path, members);
    // Members the snapshot records as absent are removed from the live set,
    // reversibly. A member the trash refuses is left in place rather than lost.
    if (snapshot.xraySibling == null) {
      final liveXray = File('${target.path}.xray.txt');
      if (await liveXray.exists() && !await trash(liveXray.path)) {
        throw FileSystemException(
          'could not quarantine xray sibling',
          liveXray.path,
        );
      }
    }
    if (snapshot.endpoints == null) {
      final liveEndpoints = File('${target.path}.endpoints.json');
      if (await liveEndpoints.exists() && !await trash(liveEndpoints.path)) {
        throw FileSystemException(
          'could not quarantine endpoints',
          liveEndpoints.path,
        );
      }
    }
    final recordedVariantIds = snapshot.variants.keys.toSet();
    for (final id in (await liveRollbackVariants(profilePath)).keys) {
      if (recordedVariantIds.contains(id)) continue;
      final live = File('${target.path}.${rollbackVariantMemberName(id)}');
      if (await live.exists() && !await trash(live.path)) {
        throw FileSystemException('could not quarantine variant', live.path);
      }
    }
  } catch (_) {
    for (final file in [
      staging,
      stagedXray,
      stagedEndpoints,
      ...stagedVariants.values,
    ]) {
      if (await file.exists()) {
        await trash(file.path);
      }
    }
    rethrow;
  }
  return snapshot;
}
