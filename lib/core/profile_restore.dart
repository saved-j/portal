import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:fl_clash/models/models.dart';

import 'profile_private_path.dart';
import 'profile_rollback.dart';
import 'profile_rollback_rotation.dart';

/// A manual Restore is a transaction over two stores: the live profile files
/// (main, the xray sibling, the endpoint cache and every `.simple.<id>.txt`
/// variant) and the SQLite profile row. The two stores cannot commit
/// atomically, so the restore is made *recoverable* instead:
///
///  1. a durable intent marker is written before any live file changes;
///  2. the files are published through a journal that keeps the previous bytes
///     and retires (never deletes) every member the snapshot records as absent;
///  3. the SQLite metadata write is the commit point;
///  4. the intent is retired only after both stores are verified to be the
///     restored generation (success) or the original generation (failure).
///
/// Every abort rolls the database back first and verifies the original row
/// persisted, then rolls the files back and verifies the original bytes, and
/// only then retires the intent and finally the journal. Any failure along
/// that path keeps the intent and journal until verification. Once verified,
/// a crash after intent retirement leaves only an orphan journal to retain.
///
/// This does not promise power-loss durability (Dart offers no directory
/// fsync); it does guarantee recovery from an ordinary process crash.

/// The most variant members one restore may name. The supported client names
/// are a short fixed list, so this is far beyond what a snapshot can carry; it
/// only stops a corrupt intent from naming an unbounded set of files.
const _maxVariantMembers = 64;

const _fixedMembers = {'main', 'xray', 'endpoints.json'};

bool _isKnownMember(String member) =>
    _fixedMembers.contains(member) || rollbackVariantId(member) != null;

/// The live file path a member key names. `main` is the profile itself,
/// `xray` is the second core's sibling, everything else suffixes directly.
String _livePath(String profilePath, String member) {
  if (member == 'main') return profilePath;
  if (member == 'xray') return '$profilePath.xray.txt';
  return '$profilePath.$member';
}

int _serial = 0;
String _token() =>
    '${pid}_${DateTime.now().microsecondsSinceEpoch}_${_serial++}';
String _base(String path) => File(path).uri.pathSegments.last;
bool _safeName(String name) =>
    RegExp(r'^[A-Za-z0-9][A-Za-z0-9_.-]*$').hasMatch(name) &&
    !name.contains('..');
Future<FileSystemEntityType> _type(String path) =>
    FileSystemEntity.type(path, followLinks: false);

bool _shaOrAbsent(String value) =>
    value == 'absent' || RegExp(r'^[0-9a-f]{64}$').hasMatch(value);

Map<String, String> _stringify(Map<String, Object> identity) =>
    identity.map((key, value) => MapEntry(key, value as String));

Map<String, Object> _objectify(Map<String, String> identity) =>
    identity.map((key, value) => MapEntry(key, value));

bool _sameIdentity(Map<String, Object> a, Map<String, Object> b) =>
    a.length == b.length && a.keys.every((key) => a[key] == b[key]);

/// Renames [from] to [to] by entity type. The source must exist.
Future<void> _renameEntity(String from, String to) async {
  final type = await _type(from);
  if (type == FileSystemEntityType.notFound) {
    throw FileSystemException('rename source missing', from);
  }
  if (type == FileSystemEntityType.directory) {
    await Directory(from).rename(to);
  } else {
    await File(from).rename(to);
  }
}

/// Renames [from] over [to], first moving any existing [to] aside to a unique
/// retained name. POSIX rename would overwrite [to]; Windows refuses to, so
/// this makes the publish and rollback loops idempotent across both.
Future<void> _renameOver(String from, String to) async {
  if (await _type(to) != FileSystemEntityType.notFound) {
    await _renameEntity(to, '$to.retained.${_token()}');
  }
  await _renameEntity(from, to);
}

/// The file members a restore publishes or retires, plus the exact union of
/// member names the transaction and its recovery reconcile over. The union is
/// the fixed members plus every variant present in either the snapshot or the
/// live set, so the intent's `before` and `after` identities carry an explicit
/// `absent` token for every member that side does not hold.
class ProfileRestorePlan {
  const ProfileRestorePlan({required this.present, required this.members});

  /// Member key -> target bytes (must exist after the restore).
  final Map<String, Uint8List> present;

  /// The sorted union of member names: `main`, `xray`, `endpoints.json`, then
  /// every variant in the snapshot or the live set.
  final List<String> members;
}

typedef ConfigRestoreTarget = ({
  String snapshotSha256,
  String liveSha256,
  String configSha256,
  DateTime? connectedAt,
});

/// Eligibility is tied to the selected row, its sealed prior bytes, and the
/// current file identity. An untested row or an unchanged row has no action.
Future<ConfigRestoreTarget?> readConfigRestoreTarget(
  String profilePath,
  String key,
  String member,
) async {
  if (!_isKnownMember(member) || member == 'endpoints.json') return null;
  final configSnapshot = await loadProfileRollback(profilePath, configKey: key);
  final snapshot = configSnapshot ?? await loadProfileRollback(profilePath);
  final sha = await rollbackSnapshotSha(
    profilePath,
    configKey: configSnapshot == null ? null : key,
  );
  if (snapshot == null ||
      sha == null ||
      snapshot.meta.workingConfigs[key] != member) {
    return null;
  }
  final prior = switch (member) {
    'main' => snapshot.mainFile,
    'xray' => snapshot.xraySibling,
    _ => snapshot.variants[rollbackVariantId(member)],
  };
  if (prior == null) return null;
  final live = File(_livePath(profilePath, member));
  if (await _type(live.path) != FileSystemEntityType.file) return null;
  final now = sha256.convert(await live.readAsBytes()).toString();
  if (now == sha256.convert(prior).toString()) return null;
  return (
    snapshotSha256: sha,
    liveSha256: now,
    configSha256: sha256.convert(prior).toString(),
    connectedAt: snapshot.meta.configConnectedAt[key],
  );
}

/// Keep the legacy profile-wide snapshot while one of its rows still has a
/// pending Restore. Independent config histories are stored separately, so
/// this does not prevent a changed refresh of another row.
Future<bool> hasPendingConfigRestore(String profilePath) async {
  final snapshot = await loadProfileRollback(profilePath);
  if (snapshot == null) {
    if (await Directory('$profilePath.rollback').exists()) {
      throw StateError('invalid previous rollback snapshot');
    }
    return false;
  }
  for (final entry in snapshot.meta.workingConfigs.entries) {
    if (await readConfigRestoreTarget(profilePath, entry.key, entry.value) !=
        null) {
      return true;
    }
  }
  return false;
}

/// Derives the plan from the snapshot and the current live set. The dynamic
/// absences (a live variant the snapshot does not record, a sibling or cache
/// the snapshot records as absent) are part of the reversible transaction —
/// they are displaced into the journal, never trashed before the commit.
Future<ProfileRestorePlan> profileRestorePlan(
  ProfileRollback snapshot,
  String profilePath,
) async {
  final liveVariants = await liveRollbackVariants(profilePath);
  final present = <String, Uint8List>{
    'main': snapshot.mainFile,
    if (snapshot.xraySibling != null) 'xray': snapshot.xraySibling!,
    if (snapshot.endpoints != null) 'endpoints.json': snapshot.endpoints!,
    for (final entry in snapshot.variants.entries)
      rollbackVariantMemberName(entry.key): entry.value,
  };
  final variantIds = <String>{
    ...snapshot.variants.keys,
    ...liveVariants.keys,
  }.toList()..sort();
  final members = <String>[
    'main',
    'xray',
    'endpoints.json',
    for (final id in variantIds) rollbackVariantMemberName(id),
  ];
  return ProfileRestorePlan(present: present, members: members);
}

Map<String, Object> _snapshotIdentity(ProfileRollback snapshot) =>
    rollbackFileIdentity((
      main: snapshot.mainFile,
      xray: snapshot.xraySibling,
      endpoints: snapshot.endpoints,
    ), variants: snapshot.variants);

/// Fills [raw] out to the full union [members], recording `absent` for every
/// member the raw identity does not name. This makes a live identity and a
/// snapshot identity directly comparable.
Map<String, Object> _normalizeIdentity(
  Map<String, Object> raw,
  List<String> members,
) => {for (final member in members) member: raw[member] ?? 'absent'};

Future<Uint8List?> _readLiveSuffix(String profilePath, String suffix) async {
  final file = '$profilePath$suffix';
  final type = await _type(file);
  if (type == FileSystemEntityType.notFound) return null;
  if (type != FileSystemEntityType.file) {
    throw FileSystemException('restore member is not a regular file', file);
  }
  return File(file).readAsBytes();
}

/// The current live generation, normalized to the union [members]. A live
/// variant that is not part of the union means the files were changed by
/// something else since the intent was written, and reconciliation must fail
/// closed rather than silently omit it.
///
/// A missing main file throws because no generation is then identifiable —
/// except during recovery, where a crash may have displaced main before the
/// replacement landed. [tolerateMissingMain] permits that one case by
/// recording `absent`, which can never equal a recorded `before`/`after`
/// digest (both always carry a real main), so the mismatch drives the
/// rollback/roll-forward that repairs it. Strict verification after repair
/// never tolerates it.
Future<Map<String, Object>> _liveIdentity(
  String profilePath,
  List<String> members, {
  bool tolerateMissingMain = false,
}) async {
  final main = await _readLiveSuffix(profilePath, '');
  if (main == null && !tolerateMissingMain) {
    throw StateError('live profile main absent');
  }
  final liveVariants = await liveRollbackVariants(profilePath);
  final known = members.toSet();
  for (final id in liveVariants.keys) {
    if (known.containsAll(_fixedMembers) &&
        !known.contains(rollbackVariantMemberName(id))) {
      throw StateError('unexpected live variant during restore reconciliation');
    }
  }
  final raw = rollbackFileIdentity((
    main: main ?? Uint8List.fromList(const []),
    xray: await _readLiveSuffix(profilePath, '.xray.txt'),
    endpoints: await _readLiveSuffix(profilePath, '.endpoints.json'),
  ), variants: liveVariants);
  if (main == null) raw['main'] = 'absent';
  return _normalizeIdentity(raw, members);
}

/// The durable marker a manual restore was in flight. It carries no profile
/// secrets: file identities are SHA-256 digests (or `absent`), and the two
/// metadata digests capture the original and restored rows so recovery can
/// tell which of them (if either) is committed.
class ProfileRestoreIntent {
  const ProfileRestoreIntent({
    required this.owner,
    required this.snapshotManifestSha256,
    required this.metadataBeforeSha256,
    required this.metadataAfterSha256,
    required this.members,
    required this.before,
    required this.after,
    this.configKey,
  });

  final String owner;
  final String snapshotManifestSha256;

  /// SHA-256 of the original profile row's metadata fingerprint.
  final String metadataBeforeSha256;

  /// SHA-256 of the restored profile row's metadata fingerprint.
  final String metadataAfterSha256;

  final List<String> members;
  final Map<String, String> before;
  final Map<String, String> after;
  final String? configKey;

  Map<String, Object?> toJson() => {
    'version': 1,
    'owner': owner,
    'snapshotManifestSha256': snapshotManifestSha256,
    'metadataBeforeSha256': metadataBeforeSha256,
    'metadataAfterSha256': metadataAfterSha256,
    'members': members,
    'before': before,
    'after': after,
    if (configKey != null) 'configKey': configKey,
  };

  static ProfileRestoreIntent? fromJson(Object? data, String owner) {
    if (data is! Map || data['version'] != 1 || data['owner'] != owner) {
      return null;
    }
    final sha = data['snapshotManifestSha256'];
    final beforeSha = data['metadataBeforeSha256'];
    final afterSha = data['metadataAfterSha256'];
    final members = data['members'];
    final before = data['before'];
    final after = data['after'];
    final configKey = data['configKey'];
    if (configKey != null &&
        (configKey is! String ||
            !RegExp(r'^[a-z0-9:.-]+$').hasMatch(configKey))) {
      return null;
    }
    if (sha is! String || !RegExp(r'^[0-9a-f]{64}$').hasMatch(sha)) return null;
    if (beforeSha is! String ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(beforeSha) ||
        afterSha is! String ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(afterSha)) {
      return null;
    }
    if (members is! List ||
        members.isEmpty ||
        members.length > 3 + _maxVariantMembers ||
        members.any((m) => m is! String || !_isKnownMember(m)) ||
        members.toSet().length != members.length) {
      return null;
    }
    if (before is! Map || after is! Map) return null;
    for (final identity in [before, after]) {
      if (identity.length != members.length) return null;
      for (final member in members) {
        if (!identity.containsKey(member)) return null;
        final value = identity[member];
        if (value is! String || !_shaOrAbsent(value)) return null;
      }
    }
    return ProfileRestoreIntent(
      owner: owner,
      snapshotManifestSha256: sha,
      metadataBeforeSha256: beforeSha,
      metadataAfterSha256: afterSha,
      members: members.cast<String>(),
      before: before.map((key, value) => MapEntry('$key', value as String)),
      after: after.map((key, value) => MapEntry('$key', value as String)),
      configKey: configKey as String?,
    );
  }
}

String profileRestoreIntentPath(String profilePath) =>
    '$profilePath.restore.intent.json';

/// True when a restore intent is on disk (a previous restore is still pending
/// startup recovery). The runtime must refuse a new restore in that state.
Future<bool> hasProfileRestoreIntent(String profilePath) async =>
    await _type(profileRestoreIntentPath(profilePath)) !=
    FileSystemEntityType.notFound;

Future<void> writeProfileRestoreIntent(
  String profilePath,
  ProfileRestoreIntent intent,
) async {
  final target = File(profileRestoreIntentPath(profilePath));
  final staging = File('${target.path}.staging.${_token()}');
  try {
    await staging.writeAsString(jsonEncode(intent.toJson()), flush: true);
    await secureProfilePrivatePath(staging.path, directory: false);
    if (await target.exists()) {
      await target.rename('${target.path}.retained.${_token()}');
    }
    await staging.rename(target.path);
  } catch (_) {
    if (await staging.exists()) {
      try {
        await staging.rename('${target.path}.retained.${_token()}');
      } catch (_) {}
    }
    rethrow;
  }
}

/// Reads the intent, returning null only when it is absent. A corrupt intent
/// throws so recovery fails closed instead of guessing.
Future<ProfileRestoreIntent?> readProfileRestoreIntent(
  String profilePath,
) async {
  final file = File(profileRestoreIntentPath(profilePath));
  if (await _type(file.path) == FileSystemEntityType.notFound) return null;
  final Object? data;
  try {
    data = jsonDecode(await file.readAsString());
  } catch (_) {
    throw StateError('corrupt profile restore intent');
  }
  final intent = ProfileRestoreIntent.fromJson(data, _base(profilePath));
  if (intent == null) throw StateError('invalid profile restore intent');
  return intent;
}

/// Retires the intent by renaming it; it is never deleted.
Future<void> clearProfileRestoreIntent(String profilePath) async {
  final path = profileRestoreIntentPath(profilePath);
  if (await _type(path) == FileSystemEntityType.notFound) return;
  await File(path).rename('$path.retained.${_token()}');
}

/// Retires the journal directory; the previous and displaced bytes inside are
/// retained, never deleted.
Future<void> _retireJournal(String profilePath, Directory journal) async {
  if (await _type(journal.path) == FileSystemEntityType.notFound) return;
  await journal.rename('$profilePath.restore.retained.${_token()}');
}

/// Restores the generation the journal captured: every member is returned to
/// the bytes it had before the restore began. Partially published bytes are
/// displaced into the journal, never lost. The journal is left in place so a
/// failed rollback can be retried; the caller retires it once the files are
/// verified.
Future<void> _rollbackJournal(
  String profilePath,
  Directory journal,
  List<String> members,
) async {
  if (await _type(journal.path) == FileSystemEntityType.notFound) {
    throw StateError('restore journal missing during rollback');
  }
  for (var i = 0; i < members.length; i++) {
    final old = File('${journal.path}/old.$i');
    final absent = File('${journal.path}/absent.$i');
    if (await old.exists() == await absent.exists()) {
      throw StateError('incomplete restore journal');
    }
    final live = File(_livePath(profilePath, members[i]));
    if (await old.exists()) {
      final restore = File('${journal.path}/restore.$i');
      await old.copy(restore.path);
      await secureProfilePrivatePath(restore.path, directory: false);
      if (await live.exists()) {
        await _renameOver(live.path, '${journal.path}/interrupted.$i');
      }
      await _renameOver(restore.path, live.path);
    } else if (await live.exists()) {
      // The member was absent before the restore: displace the published bytes.
      await _renameOver(live.path, '${journal.path}/interrupted.$i');
    }
  }
}

/// The `before` identity derived from the journal itself: the exact bytes a
/// rollback would restore (`old.$i`) or the explicit absence marker
/// (`absent.$i`). This is the single source of truth the intent's `before` and
/// the rollback verification both use, so they cannot disagree even when a
/// concurrent writer changes the live files after the journal was captured.
Future<Map<String, Object>> _journalBeforeIdentity(
  Directory journal,
  List<String> members,
) async {
  final identity = <String, Object>{};
  for (var i = 0; i < members.length; i++) {
    final old = File('${journal.path}/old.$i');
    final absent = File('${journal.path}/absent.$i');
    final hasOld = await old.exists();
    final hasAbsent = await absent.exists();
    if (hasOld == hasAbsent) {
      throw StateError('incomplete restore journal');
    }
    identity[members[i]] = hasOld
        ? sha256.convert(await old.readAsBytes()).toString()
        : 'absent';
  }
  return identity;
}

/// The files and the journal for a restore that has begun publishing.
class ProfileRestoreTransaction {
  ProfileRestoreTransaction._(
    this.profilePath,
    this.journal,
    this.members,
    this.beforeFiles,
  );

  final String profilePath;
  final Directory journal;
  final List<String> members;

  /// The `before` file identity captured from the journal's `old.$i` bytes, so
  /// the rollback verification compares against exactly what the journal
  /// restores (never a separately re-read live identity).
  final Map<String, Object> beforeFiles;
  bool _journalRetired = false;

  /// Rolls the files back to the generation captured before the restore. The
  /// journal is left in place; retryable after any partial failure.
  Future<void> rollbackFiles() async {
    await _rollbackJournal(profilePath, journal, members);
  }

  /// Retires the journal (retained, never deleted). Idempotent.
  Future<void> retireJournal() async {
    if (_journalRetired) return;
    await _retireJournal(profilePath, journal);
    _journalRetired = true;
  }
}

/// Publishes the snapshot generation (present and absent members) into the
/// live set, displacing whatever is there into the journal. Idempotent: staged
/// files are rewritten and existing destinations are moved aside, so a retried
/// roll-forward converges. [members] is the recorded union, so every extra live
/// variant is removed and every snapshot variant is installed.
Future<void> _publishSnapshot(
  String profilePath,
  ProfileRollback snapshot,
  Directory journal,
  List<String> members,
) async {
  final intent = await readProfileRestoreIntent(profilePath);
  if (intent == null) throw StateError('restore intent missing');
  for (var i = 0; i < members.length; i++) {
    final name = members[i];
    final live = File(_livePath(profilePath, name));
    final targetPresent = intent.after[name] != 'absent';
    if (targetPresent) {
      final target = File('${journal.path}/target.$i');
      if (!await target.exists() ||
          sha256.convert(await target.readAsBytes()).toString() !=
              intent.after[name]) {
        throw StateError('incomplete restore journal target');
      }
      final staged = File('${journal.path}/fwd.$i');
      await target.copy(staged.path);
      await secureProfilePrivatePath(staged.path, directory: false);
      if (await live.exists()) {
        await _renameOver(live.path, '${journal.path}/displaced-fwd.$i');
      }
      await _renameOver(staged.path, live.path);
    } else if (await live.exists()) {
      await _renameOver(live.path, '${journal.path}/displaced-fwd.$i');
    }
  }
}

/// Begins the file side of the restore: journals the previous generation,
/// writes the durable intent, and publishes the snapshot generation, leaving
/// the journal pending for [ProfileRestoreTransaction.retireJournal] or
/// [ProfileRestoreTransaction.rollbackFiles].
///
/// The intent's `before` identity and the returned transaction's
/// [ProfileRestoreTransaction.beforeFiles] are both derived from the journaled
/// bytes (never a separately re-read live identity), so the rollback
/// verification always compares against exactly what the journal restores.
/// Before publishing, the live generation is re-read and must still equal that
/// journaled `before`; a concurrent change aborts the restore fail-closed
/// (journal and intent are retired, nothing is published).
///
/// [afterInstall] is called after each member is displaced/installed; it is a
/// seam for fault injection so recovery can be exercised at every boundary.
/// [afterJournal] is called once the journal is sealed but before the
/// pre-publish live check, so a test can inject a concurrent file mutation.
Future<ProfileRestoreTransaction> beginProfileRestore(
  String profilePath,
  ProfileRollback snapshot, {
  ProfileRestorePlan? plan,
  required String metadataBeforeSha256,
  required String metadataAfterSha256,
  Future<void> Function(int installed)? afterInstall,
  Future<void> Function()? afterJournal,
  String? expectedManifestSha256,
  String? configKey,
}) async {
  final owner = _base(profilePath);
  if (!_safeName(owner)) throw ArgumentError.value(profilePath, 'profilePath');
  if (await hasProfileRestoreIntent(profilePath)) {
    throw StateError('pending profile restore requires startup recovery');
  }
  final journal = Directory('$profilePath.restore.pending');
  if (await _type(journal.path) != FileSystemEntityType.notFound) {
    throw StateError('pending restore journal requires startup recovery');
  }
  final resolved = plan ?? await profileRestorePlan(snapshot, profilePath);
  final present = resolved.present;
  final members = resolved.members;
  if (members.isEmpty || members.length > 3 + _maxVariantMembers) {
    throw StateError('invalid restore member set');
  }
  if (members.toSet().length != members.length ||
      members.any((member) => !_isKnownMember(member))) {
    throw ArgumentError('unexpected restore member');
  }
  final manifestSha = await rollbackSnapshotSha(
    profilePath,
    configKey: configKey,
  );
  if (manifestSha == null) throw StateError('rollback snapshot missing');
  if (expectedManifestSha256 != null && manifestSha != expectedManifestSha256) {
    throw StateError('rollback snapshot changed before restore');
  }

  await journal.create(recursive: true);
  await secureProfilePrivatePath(journal.path, directory: true);
  late final Map<String, Object> beforeIdentity;
  try {
    for (var i = 0; i < members.length; i++) {
      final name = members[i];
      final livePath = _livePath(profilePath, name);
      final kind = await _type(livePath);
      if (kind != FileSystemEntityType.file &&
          kind != FileSystemEntityType.notFound) {
        throw FileSystemException('non-regular restore member', livePath);
      }
      if (kind == FileSystemEntityType.file) {
        final backup = await File(livePath).copy('${journal.path}/old.$i');
        await secureProfilePrivatePath(backup.path, directory: false);
        final handle = await backup.open(mode: FileMode.append);
        await handle.flush();
        await handle.close();
      } else {
        await File('${journal.path}/absent.$i').writeAsBytes([], flush: true);
      }
      if (present.containsKey(name)) {
        final staged = File('${journal.path}/new.$i');
        await staged.writeAsBytes(present[name]!, flush: true);
        await secureProfilePrivatePath(staged.path, directory: false);
        final target = await staged.copy('${journal.path}/target.$i');
        await secureProfilePrivatePath(target.path, directory: false);
        final handle = await staged.open(mode: FileMode.append);
        await handle.flush();
        await handle.close();
      }
    }
    await File('${journal.path}/members.json').writeAsString(
      jsonEncode({
        'version': 1,
        'members': [
          for (final name in members)
            {'name': name, 'targetPresent': present.containsKey(name)},
        ],
      }),
      flush: true,
    );
    await secureProfilePrivatePath(
      '${journal.path}/members.json',
      directory: false,
    );
    await afterJournal?.call();
    if (expectedManifestSha256 != null &&
        await rollbackSnapshotSha(profilePath, configKey: configKey) !=
            expectedManifestSha256) {
      throw StateError('rollback snapshot changed while journaling');
    }
    beforeIdentity = await _journalBeforeIdentity(journal, members);
    // Fail closed if a concurrent writer changed the live generation after it
    // was journaled: publishing would displace bytes the journal did not
    // capture, and a later rollback would then compare against a stale
    // "before". Abort instead of presenting a mixed generation.
    final liveAtBegin = await _liveIdentity(profilePath, members);
    if (!_sameIdentity(liveAtBegin, beforeIdentity)) {
      throw StateError('live generation changed while journaling the restore');
    }
    await writeProfileRestoreIntent(
      profilePath,
      ProfileRestoreIntent(
        owner: owner,
        snapshotManifestSha256: manifestSha,
        metadataBeforeSha256: metadataBeforeSha256,
        metadataAfterSha256: metadataAfterSha256,
        members: members,
        before: _stringify(beforeIdentity),
        after: _stringify(
          _normalizeIdentity(_snapshotIdentity(snapshot), members),
        ),
        configKey: configKey,
      ),
    );
  } catch (_) {
    await clearProfileRestoreIntent(profilePath);
    await _retireJournal(profilePath, journal);
    rethrow;
  }
  try {
    for (var i = 0; i < members.length; i++) {
      final name = members[i];
      final live = File(_livePath(profilePath, name));
      if (await live.exists()) {
        await _renameOver(live.path, '${journal.path}/displaced.$i');
      }
      if (present.containsKey(name)) {
        await _renameOver('${journal.path}/new.$i', live.path);
      }
      await afterInstall?.call(i + 1);
    }
  } catch (_) {
    // Roll the files back; the journal stays pending so a failure can be
    // retried, and the intent stays for startup recovery if we cannot finish.
    try {
      await _rollbackJournal(profilePath, journal, members);
    } catch (_) {
      // Keep the intent and journal: an incomplete rollback must be
      // recoverable, not cleared.
      rethrow;
    }
    if (!_sameIdentity(
      await _liveIdentity(profilePath, members),
      beforeIdentity,
    )) {
      throw StateError('restore file rollback did not restore original bytes');
    }
    await clearProfileRestoreIntent(profilePath);
    await _retireJournal(profilePath, journal);
    rethrow;
  }
  return ProfileRestoreTransaction._(
    profilePath,
    journal,
    members,
    beforeIdentity,
  );
}

enum RestoreMetadataState { before, after, unknown }

/// Classifies a live metadata digest against the recorded before/after
/// digests. `after` is matched first so that an identical before/after pair
/// (a file-only restore) is treated as already committed.
RestoreMetadataState _classifyMetadata(
  String? digest,
  String beforeSha,
  String afterSha,
) {
  if (digest == afterSha) return RestoreMetadataState.after;
  if (digest == beforeSha) return RestoreMetadataState.before;
  return RestoreMetadataState.unknown;
}

String _commitMarkerPath(Directory journal) =>
    '${journal.path}/metadata-committed';

Future<void> _markIdenticalMetadataCommitted(
  Directory journal,
  String manifestSha,
) async {
  final marker = File(_commitMarkerPath(journal));
  await marker.writeAsString(manifestSha, flush: true);
  await secureProfilePrivatePath(marker.path, directory: false);
}

Future<RestoreMetadataState> _classifyJournalMetadata(
  String? digest,
  ProfileRestoreIntent intent,
  Directory journal,
) async {
  if (intent.metadataBeforeSha256 != intent.metadataAfterSha256) {
    return _classifyMetadata(
      digest,
      intent.metadataBeforeSha256,
      intent.metadataAfterSha256,
    );
  }
  if (digest != intent.metadataBeforeSha256) {
    return RestoreMetadataState.unknown;
  }
  final marker = File(_commitMarkerPath(journal));
  if (!await marker.exists()) return RestoreMetadataState.before;
  if (await marker.readAsString() != intent.snapshotManifestSha256) {
    throw StateError('incomplete restore commit marker');
  }
  return RestoreMetadataState.after;
}

/// Rolls both stores back to the before generation, in the order that keeps
/// the intent recoverable at every step: undo the database and verify the
/// original row persisted, then roll the files back and verify their bytes,
/// and only then retire the intent and finally the journal. A failure before
/// verification leaves both for startup recovery.
Future<void> _rollbackToBefore(
  ProfileRestoreTransaction txn,
  String profilePath,
  Map<String, Object> beforeFiles,
  String beforeSha,
  Future<void> Function() rollbackMetadata,
  Future<String?> Function() readMetadataDigest,
) async {
  // 1. Undo the database, unless it already reads as the original row.
  var digest = await readMetadataDigest();
  if (digest != beforeSha) {
    await rollbackMetadata();
    digest = await readMetadataDigest();
    if (digest != beforeSha) {
      throw StateError(
        'restore metadata rollback did not persist the original row',
      );
    }
  }
  // 2. Roll the files back to the original bytes.
  await txn.rollbackFiles();
  // 3. Verify the files are the original generation.
  final liveNow = await _liveIdentity(profilePath, txn.members);
  if (!_sameIdentity(liveNow, beforeFiles)) {
    throw StateError(
      'restore file rollback did not restore the original bytes',
    );
  }
  // 4. Retire the intent, then the journal. An orphan journal is harmless.
  await clearProfileRestoreIntent(profilePath);
  await txn.retireJournal();
}

/// The atomic manual restore: files and metadata as one recoverable
/// transaction. Returns true only when both stores carry the restored
/// generation; on any failure the original generation is restored and the
/// intent retired, or the intent is left for startup recovery when neither
/// store can be proven consistent.
///
/// [commitMetadata] performs the SQLite write; [readMetadataDigest] reads the
/// persisted row's metadata digest (the DAO, never an optimistic cache);
/// [rollbackMetadata] rewrites the original row to undo a commit.
/// [afterJournal] forwards to [beginProfileRestore] for fault injection.
Future<bool> restoreProfileRollbackAtomic(
  String profilePath,
  ProfileRollback snapshot,
  Profile originalProfile, {
  required Future<void> Function() commitMetadata,
  required Future<String?> Function() readMetadataDigest,
  required Future<void> Function() rollbackMetadata,
  ProfileRestorePlan? planOverride,
  Profile? restoredProfile,
  String? expectedManifestSha256,
  String? configKey,
  Future<void> Function(int installed)? afterInstall,
  Future<void> Function()? afterJournal,
}) async {
  if (await hasProfileRestoreIntent(profilePath)) {
    throw StateError('pending profile restore requires startup recovery');
  }
  final plan = planOverride ?? await profileRestorePlan(snapshot, profilePath);
  final members = plan.members;
  final afterFiles = _normalizeIdentity(_snapshotIdentity(snapshot), members);
  final beforeSha = restoreMetadataDigest(originalProfile);
  final afterSha = restoredProfile == null
      ? _metadataDigestOfMeta(snapshot.meta)
      : restoreMetadataDigest(restoredProfile);

  final txn = await beginProfileRestore(
    profilePath,
    snapshot,
    plan: plan,
    metadataBeforeSha256: beforeSha,
    metadataAfterSha256: afterSha,
    expectedManifestSha256: expectedManifestSha256,
    configKey: configKey,
    afterInstall: afterInstall,
    afterJournal: afterJournal,
  );
  // The expected "before" file identity is the journaled bytes — the same
  // source the intent recorded — so a rollback verification compares against
  // exactly what the journal restores, never a separately re-read live
  // identity a concurrent refresh could have moved on.
  final beforeFiles = txn.beforeFiles;

  // Commit the metadata. A throw does not prove the commit did not land, so
  // the DAO is re-read below rather than assumed.
  var commitSucceeded = false;
  try {
    await commitMetadata();
    commitSucceeded = true;
  } catch (_) {}

  if (commitSucceeded && beforeSha == afterSha) {
    await _markIdenticalMetadataCommitted(
      txn.journal,
      (await rollbackSnapshotSha(profilePath, configKey: configKey))!,
    );
  }

  final intent = await readProfileRestoreIntent(profilePath);
  if (intent == null) throw StateError('restore intent disappeared');
  final state = await _classifyJournalMetadata(
    await readMetadataDigest(),
    intent,
    txn.journal,
  );

  switch (state) {
    case RestoreMetadataState.after:
      final filesOk = _sameIdentity(
        await _liveIdentity(profilePath, members),
        afterFiles,
      );
      if (!filesOk) {
        await _rollbackToBefore(
          txn,
          profilePath,
          beforeFiles,
          beforeSha,
          rollbackMetadata,
          readMetadataDigest,
        );
        return false;
      }
      await clearProfileRestoreIntent(profilePath);
      await txn.retireJournal();
      return true;
    case RestoreMetadataState.before:
      await _rollbackToBefore(
        txn,
        profilePath,
        beforeFiles,
        beforeSha,
        rollbackMetadata,
        readMetadataDigest,
      );
      return false;
    case RestoreMetadataState.unknown:
      throw StateError('restore metadata state is neither before nor after');
  }
}

/// Restores one file member from the sealed rollback snapshot. The expected
/// digest pins the row action to the revision it displayed; a refresh racing
/// the journal is rejected before publication. Other members are never staged
/// or renamed. The existing intent and SQLite transaction provide recovery.
Future<bool> restoreConfigRollbackAtomic(
  String profilePath,
  ProfileRollback snapshot,
  Profile originalProfile, {
  required String member,
  required String expectedLiveSha256,
  required String expectedSnapshotSha256,
  String? configKey,
  required Future<void> Function() commitMetadata,
  required Future<String?> Function() readMetadataDigest,
  required Future<void> Function() rollbackMetadata,
  Profile? restoredProfile,
  Future<void> Function(int installed)? afterInstall,
  Future<void> Function()? afterJournal,
}) async {
  if (!_isKnownMember(member) || member == 'endpoints.json') {
    throw ArgumentError.value(member, 'member');
  }
  final target = switch (member) {
    'main' => snapshot.mainFile,
    'xray' => snapshot.xraySibling,
    _ => snapshot.variants[rollbackVariantId(member)],
  };
  if (target == null) return false;
  final members = <String>[member, if (member == 'main') 'endpoints.json'];
  final present = <String, Uint8List>{
    member: target,
    if (member == 'main' && snapshot.endpoints != null)
      'endpoints.json': snapshot.endpoints!,
  };
  Future<void> checkLive() async {
    final file = File(_livePath(profilePath, member));
    if (await _type(file.path) != FileSystemEntityType.file ||
        sha256.convert(await file.readAsBytes()).toString() !=
            expectedLiveSha256) {
      throw StateError('config revision changed before restore');
    }
  }

  await checkLive();
  return restoreProfileRollbackAtomic(
    profilePath,
    snapshot,
    originalProfile,
    planOverride: ProfileRestorePlan(present: present, members: members),
    restoredProfile: restoredProfile ?? originalProfile,
    expectedManifestSha256: expectedSnapshotSha256,
    configKey: configKey,
    commitMetadata: commitMetadata,
    readMetadataDigest: readMetadataDigest,
    rollbackMetadata: rollbackMetadata,
    afterInstall: afterInstall,
    afterJournal: () async {
      await checkLive();
      await afterJournal?.call();
      await checkLive();
    },
  );
}

/// Reconciles interrupted manual restores at startup. For each pending intent
/// the current persisted row is classified as the original or the restored
/// generation; a committed restore rolls the files forward to the snapshot, an
/// uncommitted one rolls them back, and an unrecognized row stops the boot and
/// leaves the intent. Orphan journals (a crash before the intent was written)
/// are retained without touching any live file.
Future<void> recoverProfileRestoreIntents(
  String profilesPath, {
  required Future<String?> Function(String profilePath) readMetadataDigest,
}) async {
  final rootType = await _type(profilesPath);
  if (rootType != FileSystemEntityType.directory) {
    throw FileSystemException('profiles path is not a directory', profilesPath);
  }
  final root = await Directory(profilesPath).resolveSymbolicLinks();
  final entries = await Directory(root).list(followLinks: false).toList();
  final journalOwners = <String>{};
  for (final entry in entries) {
    final name = _base(entry.path);
    if (!name.endsWith('.restore.pending')) continue;
    final owner = name.substring(0, name.length - '.restore.pending'.length);
    if (!_safeName(owner)) throw StateError('invalid restore journal owner');
    journalOwners.add(owner);
  }
  for (final entry in entries) {
    final name = _base(entry.path);
    if (!name.endsWith('.restore.intent.json')) continue;
    final owner = name.substring(
      0,
      name.length - '.restore.intent.json'.length,
    );
    if (!_safeName(owner)) throw StateError('invalid restore intent owner');
    final profilePath = '$root/$owner';
    await _recoverOneRestoreIntent(profilePath, owner, readMetadataDigest);
    journalOwners.remove(owner);
  }
  // Orphan journals (no intent): a crash before the intent was written, so no
  // live file was replaced. Retain them without touching anything.
  for (final owner in journalOwners) {
    await Directory('$root/$owner.restore.pending')
        .rename('$root/$owner.restore.retained.${_token()}');
  }
}

Future<void> _recoverOneRestoreIntent(
  String profilePath,
  String owner,
  Future<String?> Function(String profilePath) readMetadataDigest,
) async {
  final intent = await readProfileRestoreIntent(profilePath);
  if (intent == null || intent.owner != owner) {
    throw StateError('restore intent owner mismatch');
  }
  final journal = Directory('$profilePath.restore.pending');
  if (await _type(journal.path) == FileSystemEntityType.notFound) {
    // Earlier releases retired the journal before retiring the intent. An
    // interrupted upgrade can therefore leave an intent beside a sealed,
    // retained journal. Reattach only the uniquely matching journal; guessing
    // at an unrelated revision could overwrite a newer live configuration.
    final candidates = <Directory>[];
    await for (final entry in File(
      profilePath,
    ).parent.list(followLinks: false)) {
      if (!entry.path.startsWith('$profilePath.restore.retained.') ||
          await _type(entry.path) != FileSystemEntityType.directory) {
        continue;
      }
      try {
        if (_sameIdentity(
          await _journalBeforeIdentity(Directory(entry.path), intent.members),
          _objectify(intent.before),
        )) {
          candidates.add(Directory(entry.path));
        }
      } on FileSystemException {
        // A partial or unreadable archived journal is not a valid candidate.
      } on StateError {
        // A missing old/absent marker cannot be safely replayed.
      }
    }
    if (candidates.length != 1) {
      throw StateError('missing or ambiguous retired restore journal');
    }
    await candidates.single.rename(journal.path);
  }
  if (await _type(journal.path) != FileSystemEntityType.directory ||
      !_sameIdentity(
        await _journalBeforeIdentity(journal, intent.members),
        _objectify(intent.before),
      )) {
    throw StateError('incomplete restore journal');
  }
  for (var i = 0; i < intent.members.length; i++) {
    final expected = intent.after[intent.members[i]];
    final target = File('${journal.path}/target.$i');
    if (expected == 'absent') {
      if (await target.exists()) throw StateError('unexpected restore target');
    } else if (!await target.exists() ||
        sha256.convert(await target.readAsBytes()).toString() != expected) {
      throw StateError('incomplete restore target');
    }
  }
  final state = await _classifyJournalMetadata(
    await readMetadataDigest(profilePath),
    intent,
    journal,
  );
  switch (state) {
    case RestoreMetadataState.after:
      // The snapshot must be the exact generation the intent recorded before
      // the files are rolled forward to it.
      final sha = await rollbackSnapshotSha(
        profilePath,
        configKey: intent.configKey,
      );
      if (sha != intent.snapshotManifestSha256) {
        throw StateError('restore snapshot manifest mismatch');
      }
      final snapshot = await loadProfileRollback(
        profilePath,
        configKey: intent.configKey,
      );
      if (snapshot == null) {
        throw StateError('committed restore missing its snapshot');
      }
      // A crash may have displaced main before its replacement landed, leaving
      // it absent. Tolerate that one case to reach the roll-forward, then
      // verify strictly below before retiring the intent.
      final liveAfter = await _liveIdentity(
        profilePath,
        intent.members,
        tolerateMissingMain: true,
      );
      if (!_sameIdentity(liveAfter, _objectify(intent.after))) {
        await _publishSnapshot(profilePath, snapshot, journal, intent.members);
      }
      break;
    case RestoreMetadataState.before:
      final liveBefore = await _liveIdentity(
        profilePath,
        intent.members,
        tolerateMissingMain: true,
      );
      if (!_sameIdentity(liveBefore, _objectify(intent.before))) {
        await _rollbackJournal(profilePath, journal, intent.members);
      }
      break;
    case RestoreMetadataState.unknown:
      throw StateError('restore metadata state is neither before nor after');
  }
  // Strict verification: the repaired files must now match the target
  // generation exactly (main present). A residual absence means the repair did
  // not land, so the intent and journal stay for the next recovery instead of
  // retiring a possibly mixed generation.
  final target = state == RestoreMetadataState.after
      ? _objectify(intent.after)
      : _objectify(intent.before);
  final liveNow = await _liveIdentity(profilePath, intent.members);
  if (!_sameIdentity(liveNow, target)) {
    throw StateError(
      'restore recovery did not converge on the target generation',
    );
  }
  await clearProfileRestoreIntent(profilePath);
  await _retireJournal(profilePath, journal);
}

/// Deterministic, generation-critical fingerprint of the metadata a restore
/// commits. The label is excluded: it is a presentation value subject to
/// deduplication, not part of the generation identity. [lastUpdateDate] is
/// compared to the second, which is all the database stores.
List<List<String>> _sortedPairs(Map<String, String> map) {
  final keys = map.keys.toList()..sort();
  return [
    for (final key in keys) [key, map[key]!],
  ];
}

int? _lastUpdateSeconds(DateTime? date) =>
    date == null ? null : date.millisecondsSinceEpoch ~/ 1000;

String _metadataFingerprintOfMeta(ProfileRollbackMeta meta) => jsonEncode({
  'url': meta.url,
  'ageSecretKey': meta.ageSecretKey,
  'sendDeviceHeaders': meta.sendDeviceHeaders,
  'autoUpdateDurationMs': meta.autoUpdateDuration.inMilliseconds,
  'lastUpdateSeconds': _lastUpdateSeconds(meta.lastUpdateDate),
  'subscriptionInfo': meta.subscriptionInfo?.toJson(),
  'providerHeaders': _sortedPairs(meta.providerHeaders),
  'subscriptionVariants': [
    for (final variant in meta.subscriptionVariants) variant.toJson(),
  ],
});

String _metadataFingerprintOfProfile(Profile profile) => jsonEncode({
  'url': profile.url,
  'ageSecretKey': profile.ageSecretKey,
  'sendDeviceHeaders': profile.sendDeviceHeaders,
  'autoUpdateDurationMs': profile.autoUpdateDuration.inMilliseconds,
  'lastUpdateSeconds': _lastUpdateSeconds(profile.lastUpdateDate),
  'subscriptionInfo': profile.subscriptionInfo?.toJson(),
  'providerHeaders': _sortedPairs(profile.providerHeaders),
  'subscriptionVariants': [
    for (final variant in profile.subscriptionVariants) variant.toJson(),
  ],
});

/// True when [profile] already carries the metadata the snapshot records — the
/// restore's metadata commit has landed.
bool restoreMetadataMatches(Profile profile, ProfileRollbackMeta meta) =>
    _metadataFingerprintOfProfile(profile) == _metadataFingerprintOfMeta(meta);

/// SHA-256 of the canonical restored-metadata fingerprint of [profile]. The
/// same digest is recorded in the intent, so recovery can certify a committed
/// row without holding the snapshot open or exposing any secret content.
String restoreMetadataDigest(Profile profile) => sha256
    .convert(utf8.encode(_metadataFingerprintOfProfile(profile)))
    .toString();

String _metadataDigestOfMeta(ProfileRollbackMeta meta) =>
    sha256.convert(utf8.encode(_metadataFingerprintOfMeta(meta))).toString();
