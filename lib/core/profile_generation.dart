import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'profile_private_path.dart';

export 'profile_private_path.dart'
    show ProfileGenerationAdapter, ProfileHostPlatform;

/// Only supplied members are replaced; omitted siblings are retained.
typedef ProfileGenerationMember = ({String live, String staged});

const _pending = '.generation.pending';
final _busy = <String>{};
int _serial = 0;
String _token() =>
    '${pid}_${DateTime.now().microsecondsSinceEpoch}_${_serial++}';

Future<FileSystemEntityType> _type(String path) =>
    FileSystemEntity.type(path, followLinks: false);

Future<void> _regularOrAbsent(String path) async {
  final type = await _type(path);
  if (type != FileSystemEntityType.file &&
      type != FileSystemEntityType.notFound) {
    throw FileSystemException('generation path is not a regular file', path);
  }
}

/// Serializes publication and recovery across processes and within this isolate.
/// The application already owns its data directory. Hostile concurrent writers
/// with that owner's privileges are outside this path-validation boundary.
Future<T> _locked<T>(
  String path,
  ProfileGenerationAdapter adapter,
  Future<T> Function(String) body, {
  bool protectRoot = true,
}) async {
  if (adapter.host == ProfileHostPlatform.unsupported) {
    throw UnsupportedError('profile generation recovery: unverified platform');
  }
  final root = Directory(path);
  await root.create(recursive: true);
  final canonical = await root.resolveSymbolicLinks();
  if (protectRoot) await adapter.securePrivatePath(canonical, true);
  if (!_busy.add(canonical)) {
    throw StateError('generation operation in progress');
  }
  RandomAccessFile? lock;
  try {
    final lockPath = '$canonical/.generation.lock';
    await _regularOrAbsent(lockPath);
    lock = await File(lockPath).open(mode: FileMode.append);
    await lock.lock(FileLock.exclusive);
    return await body(canonical);
  } finally {
    await lock?.close();
    _busy.remove(canonical);
  }
}

String _name(String path) => File(path).uri.pathSegments.last;
bool _safeName(Object? value) =>
    value is String &&
    RegExp(r'^[A-Za-z0-9][A-Za-z0-9_.-]*$').hasMatch(value) &&
    !value.contains('..');

Future<void> _retain(Directory journal) async {
  await journal.rename(
    '${journal.parent.path}/.generation.retained.${_token()}',
  );
}

/// Process-death recovery, before preferences, profiles, or engines are read.
/// A pending transaction always restores the old generation. Retirement of the
/// journal is the commit point. All backups remain in local quarantine.
/// This does not promise power-loss durability (Dart lacks directory fsync).
Future<void> recoverProfileGenerations(
  String profileDirectory, {
  Future<void> Function(int renamed)? afterRecoveryRename,
  ProfileGenerationAdapter? adapter,
}) async {
  final policy = adapter ?? defaultProfileGenerationAdapter;
  await _locked(profileDirectory, policy, (root) async {
    final journals = await Directory(root).list(followLinks: false).toList();
    for (final entity in journals) {
      if (!entity.path.endsWith(_pending)) continue;
      if (await _type(entity.path) != FileSystemEntityType.directory) {
        throw StateError('invalid generation journal');
      }
      await _recover(
        Directory(entity.path),
        policy,
        afterRename: afterRecoveryRename,
      );
    }
  }, protectRoot: false);
}

Future<void> _recover(
  Directory journal,
  ProfileGenerationAdapter adapter, {
  Future<void> Function(int renamed)? afterRename,
}) async {
  var renamed = 0;
  await adapter.securePrivatePath(journal.path, true);
  final manifest = '${journal.path}/manifest.json';
  await _regularOrAbsent(manifest);
  await adapter.securePrivatePath(manifest, false);
  final data = jsonDecode(await File(manifest).readAsString());
  final profile = _name(
    journal.path,
  ).replaceFirst(RegExp(r'\.generation\.pending$'), '');
  if (!_safeName(profile) ||
      data is! Map ||
      data['version'] != 1 ||
      data['members'] is! List) {
    throw StateError('invalid generation manifest');
  }
  final rows = data['members'] as List;
  if (rows.isEmpty || rows.length > 3) throw StateError('invalid member count');
  final seen = <String>{};
  final originals = <(String, List<int>?)>[];
  // Validate the ENTIRE manifest and every source before changing any live file.
  for (var i = 0; i < rows.length; i++) {
    final row = rows[i];
    if (row is! Map ||
        !_safeName(row['live']) ||
        row['present'] is! bool ||
        !seen.add(row['live'] as String)) {
      throw StateError('invalid member');
    }
    final name = row['live'] as String;
    if (i == 0 && name != profile) throw StateError('journal owner mismatch');
    if (![
      profile,
      '$profile.xray.txt',
      '$profile.endpoints.json',
    ].contains(name)) {
      throw StateError('member does not belong to journal owner');
    }
    final live = '${journal.parent.path}/$name';
    await _regularOrAbsent(live);
    final backup = '${journal.path}/old.$i';
    await _regularOrAbsent(backup);
    if (row['present'] == true) {
      await adapter.securePrivatePath(backup, false);
    }
    final bytes = row['present'] == true
        ? await File(backup).readAsBytes()
        : null;
    if ((bytes == null && await File(backup).exists()) ||
        row['digest'] !=
            (bytes == null ? 'absent' : sha256.convert(bytes).toString())) {
      throw StateError('generation backup integrity failure');
    }
    originals.add((live, bytes));
  }
  for (final (live, bytes) in originals) {
    if (bytes == null) {
      if (await File(live).exists()) {
        await File(live).rename('${journal.path}/displaced.${_token()}');
        await afterRename?.call(++renamed);
      }
    } else {
      final restore = File('${journal.path}/restore.${_token()}');
      await restore.writeAsBytes(bytes, flush: true);
      await adapter.securePrivatePath(restore.path, false);
      // Keep displaced new bytes too; repeating recovery never consumes old.*.
      if (await File(live).exists()) {
        await File(live).rename('${journal.path}/displaced.${_token()}');
        await afterRename?.call(++renamed);
      }
      await restore.rename(live);
      await afterRename?.call(++renamed);
    }
  }
  await _retain(journal);
}

/// Rejects a refresh before it can read a partially published generation.
Future<void> ensureProfileGenerationReady(String profilePath) async {
  if (await _type('$profilePath$_pending') != FileSystemEntityType.notFound) {
    throw StateError('pending generation requires startup recovery');
  }
}

/// Publishes validated flat files. Pending recovery prevents another
/// publication. No original or obsolete file is permanently removed.
Future<void> publishProfileGeneration(
  List<ProfileGenerationMember> members, {
  required Future<bool> Function(String path) quarantine,
  Future<void> Function(int installed)? afterInstall,
  ProfileGenerationAdapter? adapter,
}) async {
  if (members.isEmpty || members.length > 3) throw ArgumentError('members');
  final policy = adapter ?? defaultProfileGenerationAdapter;
  await _locked(File(members.first.live).parent.path, policy, (root) async {
    final owner = _name(members.first.live);
    if (!_safeName(owner)) throw ArgumentError('profile name');
    final pending = Directory('$root/$owner$_pending');
    if (await _type(pending.path) != FileSystemEntityType.notFound) {
      throw StateError('pending generation requires startup recovery');
    }
    final names = <String>{};
    for (final member in members) {
      for (final path in [member.live, member.staged]) {
        if (await File(path).parent.resolveSymbolicLinks() != root ||
            !_safeName(_name(path))) {
          throw ArgumentError('non-flat member');
        }
        await _regularOrAbsent(path);
      }
      if (![
        owner,
        '$owner.xray.txt',
        '$owner.endpoints.json',
      ].contains(_name(member.live))) {
        throw ArgumentError('member does not belong to profile');
      }
      if (!names.add(_name(member.live))) {
        throw ArgumentError('duplicate member');
      }
    }
    if (members.any((m) => names.contains(_name(m.staged)))) {
      throw ArgumentError('staging aliases live member');
    }
    final preparing = Directory('$root/.generation.preparing.${_token()}');
    await preparing.create();
    await policy.securePrivatePath(preparing.path, true);
    final rows = <Map<String, Object>>[];
    for (var i = 0; i < members.length; i++) {
      final live = File(members[i].live);
      final present = await live.exists();
      final bytes = present ? await live.readAsBytes() : null;
      if (bytes != null) {
        final backup = File('${preparing.path}/old.$i');
        await backup.writeAsBytes(bytes, flush: true);
        await policy.securePrivatePath(backup.path, false);
      }
      if (!await File(members[i].staged).exists()) {
        throw StateError('missing staged member');
      }
      // Flush validated staging before any live replacement.
      final staged = await File(members[i].staged).open(mode: FileMode.append);
      await staged.flush();
      await staged.close();
      rows.add({
        'live': _name(live.path),
        'present': present,
        'digest': bytes == null ? 'absent' : sha256.convert(bytes).toString(),
      });
    }
    final manifest = File('${preparing.path}/manifest.json');
    await manifest.writeAsString(
      jsonEncode({'version': 1, 'members': rows}),
      flush: true,
    );
    await policy.securePrivatePath(manifest.path, false);
    await preparing.rename(pending.path);
    try {
      await afterInstall?.call(0);
      for (var i = 0; i < members.length; i++) {
        // Windows does not replace an existing destination with File.rename.
        // The journal is already durable before this displacement.
        if (await File(members[i].live).exists()) {
          await File(
            members[i].live,
          ).rename('${pending.path}/displaced.install.$i');
        }
        await File(members[i].staged).rename(members[i].live);
        await afterInstall?.call(i + 1);
      }
      await _retain(pending);
    } catch (_) {
      await _recover(pending, policy);
      rethrow;
    }
    // All originals remain quarantined. Caller owns unused staging cleanup.
  });
}
