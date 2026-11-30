import 'dart:convert';
import 'dart:io';

import 'profile_private_path.dart';

/// A pending directory is the recovery marker for a multi-file refresh.
/// Old members remain in the retained directory after commit or recovery.
class RefreshGeneration {
  static final _busy = <String>{};

  /// The most variant members one journal may name. The supported client names
  /// are a short fixed list, so this is far beyond what a subscription can
  /// produce; it only stops a corrupt journal from naming an unbounded set of
  /// files during recovery.
  static const maxVariantMembers = 64;

  /// One variant id token: flat, no path separators that could escape the
  /// profile's directory. A dot or slash is refused before any file is moved.
  static final _variantId = RegExp(r'^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$');

  /// The three members the journal has always known.
  static bool _isFixedMember(String main, String live) =>
      live == main ||
      live == '$main.xray.txt' ||
      live == '$main.endpoints.json';

  /// A flat variant member: `<main>.simple.<id>.txt` in the same directory as
  /// [main]. The id token keeps it flat and free of traversal; a symlink at the
  /// live path is refused by the regular-file check before anything moves.
  static bool _isVariantMember(String main, String live) {
    final prefix = '$main.simple.';
    if (!live.startsWith(prefix) || !live.endsWith('.txt')) return false;
    final id = live.substring(prefix.length, live.length - '.txt'.length);
    return _variantId.hasMatch(id);
  }

  static bool _isKnownMember(String main, String live) =>
      _isFixedMember(main, live) || _isVariantMember(main, live);

  static Future<void> recover(String main) async {
    final pending = Directory('$main.refresh-pending');
    if (!await pending.exists()) return;
    if (!_busy.add(main)) throw StateError('Refresh already in progress');
    try {
      await _restore(main, pending);
    } finally {
      _busy.remove(main);
    }
  }

  static Future<void> publish(
    String main,
    List<({String live, String staged})> members, {
    Future<void> Function(int)? afterInstall,
  }) async {
    if (!_busy.add(main)) throw StateError('Refresh already in progress');
    final token = DateTime.now().microsecondsSinceEpoch;
    final preparing = Directory('$main.refresh-preparing-$token');
    final pending = Directory('$main.refresh-pending');
    try {
      if (await pending.exists()) throw StateError('Pending refresh recovery');
      await preparing.create();
      // Old profiles can contain live credentials. Protect the journal before
      // making any backup copy, then verify each file's owner-only rights.
      await secureProfilePrivatePath(preparing.path, directory: true);
      final names = <String>[];
      for (var i = 0; i < members.length; i++) {
        final member = members[i];
        if (!_isKnownMember(main, member.live)) {
          throw ArgumentError('Unexpected refresh member');
        }
        if (names.contains(member.live) ||
            !await File(member.staged).exists()) {
          throw StateError('Duplicate or missing staged member');
        }
        final stagedHandle = await File(
          member.staged,
        ).open(mode: FileMode.append);
        await stagedHandle.flush();
        await stagedHandle.close();
        names.add(member.live);
        final kind = await FileSystemEntity.type(
          member.live,
          followLinks: false,
        );
        if (kind != FileSystemEntityType.file &&
            kind != FileSystemEntityType.notFound) {
          throw FileSystemException('Non-regular refresh member', member.live);
        }
        if (kind == FileSystemEntityType.file) {
          final backup = await File(
            member.live,
          ).copy('${preparing.path}/old.$i');
          await secureProfilePrivatePath(backup.path, directory: false);
          final handle = await backup.open(mode: FileMode.append);
          await handle.flush();
          await handle.close();
        } else {
          await File(
            '${preparing.path}/absent.$i',
          ).writeAsBytes([], flush: true);
        }
      }
      await File(
        '${preparing.path}/members.json',
      ).writeAsString(jsonEncode(names), flush: true);
      await preparing.rename(pending.path);
      try {
        for (var i = 0; i < members.length; i++) {
          final live = File(members[i].live);
          if (await live.exists()) {
            await live.rename('${pending.path}/displaced.$i');
          }
          await File(members[i].staged).rename(live.path);
          await afterInstall?.call(i + 1);
        }
        await pending.rename('$main.refresh-retained-$token');
      } catch (_) {
        await _restore(main, pending);
        rethrow;
      }
    } finally {
      _busy.remove(main);
    }
  }

  static Future<void> _restore(String main, Directory pending) async {
    final names = jsonDecode(
      await File('${pending.path}/members.json').readAsString(),
    );
    if (names is! List ||
        names.isEmpty ||
        names.length > 3 + maxVariantMembers ||
        names.any((n) => n is! String || !_isKnownMember(main, n)) ||
        names.toSet().length != names.length) {
      throw StateError('Invalid refresh journal');
    }
    for (var i = 0; i < names.length; i++) {
      final old = File('${pending.path}/old.$i');
      final absent = File('${pending.path}/absent.$i');
      if (await old.exists() == await absent.exists()) {
        throw StateError('Incomplete refresh journal');
      }
    }
    for (var i = 0; i < names.length; i++) {
      final live = File(names[i] as String);
      if (await live.exists()) {
        await live.rename('${pending.path}/interrupted.$i');
      }
      final old = File('${pending.path}/old.$i');
      if (await old.exists()) {
        final restore = await old.copy('${pending.path}/restore.$i');
        await secureProfilePrivatePath(restore.path, directory: false);
        await restore.rename(live.path);
      }
    }
    await pending.rename(
      '$main.refresh-recovered-${DateTime.now().microsecondsSinceEpoch}',
    );
  }
}
