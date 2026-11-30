import 'dart:io';

import 'package:fl_clash/common/trash.dart';

/// Root for test temp dirs. Callers may override it (via the `SCRATCH_DIR`
/// environment variable or by assigning [scratchRoot]) so tests write nowhere
/// near the system temp dir. The default stays inside the repo's `.dart_tool`.
String scratchRoot =
    Platform.environment['SCRATCH_DIR'] ?? '.dart_tool/test_scratch';

/// A fresh directory under [scratchRoot], to be retired with [trashDir].
Directory scratchTempDir(String prefix) {
  Directory(scratchRoot).createSync(recursive: true);
  return Directory(scratchRoot).createTempSync(prefix);
}

/// Moves [dir] to Trash where available, or reversible quarantine. No test
/// permanently deletes or unlinks fixtures.
Future<void> trashDir(Directory dir) async {
  if (!dir.existsSync()) return;
  if (!await moveToTrash(dir.path)) {
    final quarantine = Directory('${dir.parent.path}/.trash');
    await quarantine.create(recursive: true);
    await dir.rename(
      '${quarantine.path}/${dir.uri.pathSegments.where((segment) => segment.isNotEmpty).last}'
      '.${DateTime.now().microsecondsSinceEpoch}',
    );
  }
}
