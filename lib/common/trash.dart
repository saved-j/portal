import 'dart:io';

import 'package:fl_clash/common/common.dart';

/// The process runner behind the trash commands, overridable in tests to
/// simulate a trash that refuses to move a path.
Future<ProcessResult> Function(String executable, List<String> arguments)
trashProcess = Process.run;

/// Moves the file or directory to platform Trash when available. macOS and
/// Linux retain the original path if their Trash refuses it; Windows and
/// Android use a reversible sibling quarantine until native recycling exists.
///
/// Returns true when it was moved and [path] no longer exists; false when it
/// could not be moved and was left in place. It never permanently deletes, and
/// a failure always retains the path, so callers can treat false as "still
/// there" rather than "gone".
Future<bool> moveToTrash(String path) async {
  if (FileSystemEntity.typeSync(path) == FileSystemEntityType.notFound) {
    return true;
  }
  if (system.isMacOS) {
    return _run('/usr/bin/trash', [path]);
  }
  if (system.isLinux) {
    if (await _run('gio', ['trash', path])) return true;
    return _run('trash-put', [path]);
  }
  return _quarantine(path);
}

Future<bool> _run(String executable, List<String> arguments) async {
  try {
    final result = await trashProcess(executable, arguments);
    return result.exitCode == 0;
  } catch (_) {
    return false;
  }
}

/// Renames the entity into a sibling `.trash` directory: atomic, reversible,
/// and never a deletion.
Future<bool> _quarantine(String path) async {
  final type = FileSystemEntity.typeSync(path);
  if (type == FileSystemEntityType.notFound) return true;
  final entity = type == FileSystemEntityType.directory
      ? Directory(path)
      : File(path);
  final quarantine = Directory(
    '${entity.parent.path}${Platform.pathSeparator}.trash',
  );
  try {
    await quarantine.create(recursive: true);
    final name = entity.uri.pathSegments.last;
    final destination =
        '${quarantine.path}${Platform.pathSeparator}$name.'
        '${DateTime.now().microsecondsSinceEpoch}';
    await entity.rename(destination);
    return true;
  } catch (_) {
    return false;
  }
}
