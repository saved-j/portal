import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// File identity only. A database metadata commit is outside this protocol.
typedef RollbackFiles = ({
  Uint8List main,
  Uint8List? xray,
  Uint8List? endpoints,
});

const _fixedMembers = ['main', 'xray', 'endpoints.json', 'meta.json'];

/// The id token of a `.simple.<id>.txt` variant: flat, no path separators.
final _variantId = RegExp(r'^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$');

/// The snapshot member name a variant id is stored under.
String rollbackVariantMemberName(String id) => 'simple.$id.txt';

/// The variant id a snapshot member name names, or null when it is not one.
String? rollbackVariantId(String memberName) {
  const prefix = 'simple.';
  const suffix = '.txt';
  if (!memberName.startsWith(prefix) || !memberName.endsWith(suffix)) {
    return null;
  }
  final id = memberName.substring(
    prefix.length,
    memberName.length - suffix.length,
  );
  return _variantId.hasMatch(id) ? id : null;
}

int _serial = 0;
String _token() =>
    '${pid}_${DateTime.now().microsecondsSinceEpoch}_${_serial++}';
bool _safe(String name) =>
    RegExp(r'^[A-Za-z0-9][A-Za-z0-9_.-]*$').hasMatch(name) &&
    !name.contains('..');
String _base(String path) => File(path).uri.pathSegments.last;
Future<FileSystemEntityType> _type(String path) =>
    FileSystemEntity.type(path, followLinks: false);

Future<void> _expectType(String path, FileSystemEntityType wanted) async {
  if (await _type(path) != wanted) {
    throw FileSystemException('rollback path type mismatch', path);
  }
}

// The OS can give an app directory two names (for example on Android). Resolve
// ancestors before use, but reject a symlink at the profiles directory itself.
Future<String> _checkedRoot(String directory) async {
  await _expectType(directory, FileSystemEntityType.directory);
  return Directory(directory).resolveSymbolicLinks();
}

Future<String> _root(String profilePath) async {
  final name = _base(profilePath);
  if (!_safe(name)) throw ArgumentError.value(profilePath, 'profilePath');
  final canonical = await _checkedRoot(File(profilePath).parent.path);
  final t = await _type(profilePath);
  if (t != FileSystemEntityType.file && t != FileSystemEntityType.notFound) {
    throw FileSystemException('profile must be a regular file', profilePath);
  }
  return canonical;
}

/// A runtime reader must not reconcile an active refresh. Only bootstrap,
/// before profile consumers start, may resolve an interrupted intent.
Future<bool> rollbackRotationPending(String profilePath) async {
  final root = await _root(profilePath);
  final path = '$root/${_base(profilePath)}.rollback.rotation.json';
  final type = await _type(path);
  if (type == FileSystemEntityType.notFound) return false;
  await _expectType(path, FileSystemEntityType.file);
  return true;
}

/// The live `.simple.<id>.txt` variant files beside [profilePath], keyed by id.
/// A non-regular file in a variant slot fails closed rather than being skipped.
Future<Map<String, Uint8List>> liveRollbackVariants(String profilePath) async {
  final base = _base(profilePath);
  final prefix = '$base.simple.';
  const suffix = '.txt';
  final variants = <String, Uint8List>{};
  final entries = await File(profilePath).parent
      .list(followLinks: false)
      .toList();
  for (final entity in entries) {
    final name = _base(entity.path);
    if (!name.startsWith(prefix) || !name.endsWith(suffix)) continue;
    final id = rollbackVariantId(name.substring(base.length + 1));
    if (id == null) continue;
    await _expectType(entity.path, FileSystemEntityType.file);
    variants[id] = await File(entity.path).readAsBytes();
  }
  return variants;
}

Map<String, Object> rollbackFileIdentity(
  RollbackFiles files, {
  Map<String, Uint8List> variants = const {},
}) => {
  'main': sha256.convert(files.main).toString(),
  'xray': files.xray == null
      ? 'absent'
      : sha256.convert(files.xray!).toString(),
  'endpoints.json': files.endpoints == null
      ? 'absent'
      : sha256.convert(files.endpoints!).toString(),
  for (final MapEntry(:key, :value) in variants.entries)
    rollbackVariantMemberName(key): sha256.convert(value).toString(),
};

Future<Map<String, Object>> _liveIdentity(String path) async {
  Future<Uint8List?> read(String member) async {
    final file = member == 'main' ? path : '$path.$member';
    final t = await _type(file);
    if (t == FileSystemEntityType.notFound) return null;
    await _expectType(file, FileSystemEntityType.file);
    return File(file).readAsBytes();
  }

  final main = await read('main');
  if (main == null) throw StateError('live profile main absent');
  return rollbackFileIdentity(
    (
      main: main,
      xray: await read('xray.txt'),
      endpoints: await read('endpoints.json'),
    ),
    variants: await liveRollbackVariants(path),
  );
}

/// Seal a fully staged snapshot. Presence flags and SHA-256 cover the fixed
/// members and every staged variant member, including metadata; absence is an
/// explicit, authenticated value.
Future<void> sealRollbackSnapshot(String stage, String owner) async {
  if (!_safe(owner) || !_safe(_base(stage))) {
    throw ArgumentError('snapshot name');
  }
  await _expectType(stage, FileSystemEntityType.directory);
  final rows = <String, Object>{};
  for (final member in _fixedMembers) {
    final path = '$stage/$member';
    final type = await _type(path);
    if (type != FileSystemEntityType.file &&
        type != FileSystemEntityType.notFound) {
      throw FileSystemException('snapshot member is not regular', path);
    }
    final present = type == FileSystemEntityType.file;
    if ((member == 'main' || member == 'meta.json') && !present) {
      throw StateError('incomplete rollback snapshot');
    }
    rows[member] = {
      'present': present,
      'sha256': present
          ? sha256.convert(await File(path).readAsBytes()).toString()
          : 'absent',
    };
  }
  final entries = await Directory(stage).list(followLinks: false).toList();
  for (final entity in entries) {
    final member = _base(entity.path);
    if (rollbackVariantId(member) == null) continue;
    final type = await _type(entity.path);
    if (type != FileSystemEntityType.file) {
      throw FileSystemException('snapshot member is not regular', entity.path);
    }
    rows[member] = {
      'present': true,
      'sha256': sha256
          .convert(await File(entity.path).readAsBytes())
          .toString(),
    };
  }
  final manifest = File('$stage/manifest.json');
  await _expectType(manifest.path, FileSystemEntityType.notFound);
  await manifest.writeAsString(
    jsonEncode({'version': 1, 'owner': owner, 'members': rows}),
    flush: true,
  );
}

/// Returns false for absent snapshots; malformed and hostile snapshots throw.
Future<bool> validateRollbackSnapshot(String path, String owner) async {
  final type = await _type(path);
  if (type == FileSystemEntityType.notFound) return false;
  await _expectType(path, FileSystemEntityType.directory);
  final manifest = '$path/manifest.json';
  await _expectType(manifest, FileSystemEntityType.file);
  final data = jsonDecode(await File(manifest).readAsString());
  if (data is! Map ||
      data['version'] != 1 ||
      data['owner'] != owner ||
      data['members'] is! Map) {
    throw StateError('invalid rollback manifest');
  }
  final rows = (data['members'] as Map).cast<Object, Object>();
  final names = rows.keys.cast<String>().toList();
  if (!_fixedMembers.every((name) => rows.containsKey(name)) ||
      names.any(
        (name) =>
            !_fixedMembers.contains(name) && rollbackVariantId(name) == null,
      )) {
    throw StateError('invalid rollback members');
  }
  final entries = await Directory(path).list(followLinks: false).toList();
  for (final entity in entries) {
    final name = _base(entity.path);
    if (name == 'manifest.json') continue;
    // The directory must contain exactly the manifest-declared members: a
    // variant file left in place after sealing is not authenticated by the
    // manifest and must be rejected even though its name is well-formed.
    if (!rows.containsKey(name)) {
      throw StateError('unexpected rollback entry');
    }
  }
  for (final member in names) {
    final row = rows[member];
    if (row is! Map || row['present'] is! bool || row['sha256'] is! String) {
      throw StateError('invalid rollback member');
    }
    final type = await _type('$path/$member');
    if (type != FileSystemEntityType.file &&
        type != FileSystemEntityType.notFound) {
      throw StateError('nonregular rollback member');
    }
    final present = type == FileSystemEntityType.file;
    if (present != row['present'] ||
        ((member == 'main' || member == 'meta.json') && !present) ||
        (present
                ? sha256
                      .convert(await File('$path/$member').readAsBytes())
                      .toString()
                : 'absent') !=
            row['sha256']) {
      throw StateError('rollback snapshot integrity failure');
    }
  }
  return true;
}

Future<void> _retain(String path, String root, String owner) async {
  if (await _type(path) == FileSystemEntityType.notFound) return;
  final type = await _type(path);
  if (type != FileSystemEntityType.file &&
      type != FileSystemEntityType.directory) {
    throw FileSystemException('cannot retain hostile rollback path', path);
  }
  await FileSystemEntityRename.rename(
    path,
    '$root/$owner.rollback.retained.${_token()}',
  );
}

// Directory.rename and File.rename need different entity types.
class FileSystemEntityRename {
  static Future<void> rename(String from, String to) async {
    final type = await _type(from);
    if (type == FileSystemEntityType.directory) {
      await Directory(from).rename(to);
    } else if (type == FileSystemEntityType.file) {
      await File(from).rename(to);
    } else {
      throw FileSystemException('rollback path is not regular', from);
    }
  }
}

/// Reconciles an interrupted rotation using exact pre/post live file identity.
/// Unknown identities leave every byte in place and fail startup closed.
Future<void> recoverRollbackRotations(String profileDirectory) async {
  final root = await _checkedRoot(profileDirectory);
  final entries = await Directory(root).list(followLinks: false).toList();
  for (final entry in entries) {
    final name = _base(entry.path);
    if (!name.endsWith('.rollback.rotation.json')) continue;
    await _expectType(entry.path, FileSystemEntityType.file);
    final owner = name.substring(
      0,
      name.length - '.rollback.rotation.json'.length,
    );
    if (!_safe(owner)) throw StateError('invalid rollback rotation owner');
    final data = jsonDecode(await File(entry.path).readAsString());
    if (data is! Map ||
        data['version'] != 1 ||
        data['owner'] != owner ||
        data['stage'] is! String ||
        data['previous'] is! String ||
        data['priorPresent'] is! bool ||
        data['before'] is! Map ||
        data['after'] is! Map ||
        data['newManifestSha256'] is! String ||
        data['priorManifestSha256'] is! String) {
      throw StateError('invalid rollback rotation intent');
    }
    final stageName = data['stage'] as String;
    final previousName = data['previous'] as String;
    if (!_safe(stageName) ||
        !_safe(previousName) ||
        !stageName.startsWith('$owner.rollback.staging.') ||
        !previousName.startsWith('$owner.rollback.prev.')) {
      throw StateError('rotation path escapes profile directory');
    }
    final before = Map<String, Object>.from(data['before'] as Map);
    final after = Map<String, Object>.from(data['after'] as Map);
    for (final identity in [before, after]) {
      if (identity.isEmpty ||
          !identity.keys.toSet().containsAll([
            'main',
            'xray',
            'endpoints.json',
          ]) ||
          identity.keys.any(
            (key) =>
                key != 'main' &&
                key != 'xray' &&
                key != 'endpoints.json' &&
                rollbackVariantId(key) == null,
          ) ||
          identity.values.any(
            (value) =>
                value is! String ||
                (value != 'absent' &&
                    !RegExp(r'^[0-9a-f]{64}$').hasMatch(value)),
          )) {
        throw StateError('invalid rollback live identity');
      }
    }
    final live = await _liveIdentity('$root/$owner');
    final target = '$root/$owner.rollback';
    final previous = '$root/$previousName';
    final stage = '$root/$stageName';
    final priorPresent = data['priorPresent'] as bool;
    final newDigest = data['newManifestSha256'] as String;
    final priorDigest = data['priorManifestSha256'] as String;
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(newDigest) ||
        (priorPresent
            ? !RegExp(r'^[0-9a-f]{64}$').hasMatch(priorDigest)
            : priorDigest != 'absent')) {
      throw StateError('invalid rotation snapshot identity');
    }
    Future<String?> digestOf(String directory) async {
      if (await _type(directory) == FileSystemEntityType.notFound) return null;
      await validateRollbackSnapshot(directory, owner);
      return sha256
          .convert(await File('$directory/manifest.json').readAsBytes())
          .toString();
    }

    final targetDigest = await digestOf(target);
    final previousDigest = await digestOf(previous);
    final stageDigest = await digestOf(stage);
    if (previousDigest != null && previousDigest != priorDigest ||
        stageDigest != null && stageDigest != newDigest ||
        targetDigest != null &&
            targetDigest != priorDigest &&
            targetDigest != newDigest) {
      throw StateError('rollback rotation snapshot mismatch');
    }
    if (priorPresent &&
        await _type(previous) != FileSystemEntityType.notFound) {
      await validateRollbackSnapshot(previous, owner);
    }
    if (await _type(target) != FileSystemEntityType.notFound) {
      await validateRollbackSnapshot(target, owner);
    }
    if (await _type(stage) != FileSystemEntityType.notFound) {
      await validateRollbackSnapshot(stage, owner);
    }
    if (_same(live, before)) {
      if (priorPresent &&
          previousDigest == null &&
          targetDigest != priorDigest) {
        throw StateError('prior rollback snapshot missing');
      }
      // If target is still the prior snapshot, retain it only when a displaced
      // prior snapshot exists. Otherwise leave the original target untouched.
      if (previousDigest != null) {
        await _retain(target, root, owner);
        await Directory(previous).rename(target);
      } else if (!priorPresent) {
        await _retain(target, root, owner);
      }
      await _retain(stage, root, owner);
    } else if (_same(live, after)) {
      if (targetDigest != newDigest) {
        if (targetDigest != null || stageDigest != newDigest) {
          throw StateError('published rollback snapshot missing');
        }
        await Directory(stage).rename(target);
      }
      await _retain(previous, root, owner);
      await _retain(stage, root, owner);
    } else {
      throw StateError('rollback rotation live identity unknown');
    }
    await _retain(entry.path, root, owner);
  }
}

bool _same(Map<String, Object> a, Map<String, Object> b) =>
    a.length == b.length && a.keys.every((key) => a[key] == b[key]);

/// Stage must already be sealed and permission checked. The intent is written
/// before displacement. It remains until startup or the next snapshot resolves it.
Future<void> publishRollbackRotation(
  String profilePath,
  String stage, {
  required Map<String, Object> before,
  required Map<String, Object> after,
  Future<void> Function(int boundary)? afterBoundary,
}) async {
  final root = await _root(profilePath);
  final owner = _base(profilePath);
  if (await Directory(stage).parent.resolveSymbolicLinks() != root ||
      !_safe(_base(stage)) ||
      !_base(stage).startsWith('$owner.rollback.staging.')) {
    throw ArgumentError.value(stage, 'stage');
  }
  if (_same(before, after)) {
    throw StateError('indistinguishable rollback generations');
  }
  if (!_same(await _liveIdentity(profilePath), before)) {
    throw StateError('live generation changed before rollback rotation');
  }
  await validateRollbackSnapshot(stage, owner);
  final target = '$root/$owner.rollback';
  final priorPresent = await validateRollbackSnapshot(target, owner);
  final priorDigest = priorPresent
      ? sha256
            .convert(await File('$target/manifest.json').readAsBytes())
            .toString()
      : 'absent';
  final newDigest = sha256
      .convert(await File('$stage/manifest.json').readAsBytes())
      .toString();
  final previous = '$owner.rollback.prev.${_token()}';
  final intent = File('$root/$owner.rollback.rotation.json');
  await _expectType(intent.path, FileSystemEntityType.notFound);
  await intent.writeAsString(
    jsonEncode({
      'version': 1,
      'owner': owner,
      'stage': _base(stage),
      'previous': previous,
      'priorPresent': priorPresent,
      'before': before,
      'after': after,
      'priorManifestSha256': priorDigest,
      'newManifestSha256': newDigest,
    }),
    flush: true,
  );
  await afterBoundary?.call(0);
  if (priorPresent) await Directory(target).rename('$root/$previous');
  await afterBoundary?.call(1);
  await Directory(stage).rename(target);
  await afterBoundary?.call(2);
}
