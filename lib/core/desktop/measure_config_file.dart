import 'dart:io';

/// Moves the complete per-measurement directory to the OS Trash or Recycle Bin.
/// A failed move is an error: the caller must tell the user that the config remains.
Future<void> trashMeasureDirectory(
  String path, {
  Future<ProcessResult> Function(
    String,
    List<String>, {
    Map<String, String>? environment,
  })?
  run,
  String? platform,
}) async {
  final execute =
      run ??
      (String command, List<String> args, {Map<String, String>? environment}) =>
          Process.run(command, args, environment: environment);
  final os = platform ?? Platform.operatingSystem;
  late final ProcessResult result;
  if (os == 'macos') {
    result = await execute('/usr/bin/trash', [path]);
  } else if (os == 'windows') {
    result = await execute(
      'powershell.exe',
      [
        '-NoProfile',
        '-NonInteractive',
        '-Command',
        r'Add-Type -AssemblyName Microsoft.VisualBasic; [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteDirectory($env:PORTAL_MEASURE_TRASH_PATH, [Microsoft.VisualBasic.FileIO.UIOption]::OnlyErrorDialogs, [Microsoft.VisualBasic.FileIO.RecycleOption]::SendToRecycleBin)',
      ],
      environment: {'PORTAL_MEASURE_TRASH_PATH': path},
    );
  } else if (os == 'linux') {
    result = await execute('gio', ['trash', path]);
  } else {
    throw const MeasureCleanupException();
  }
  if (result.exitCode != 0 || await Directory(path).exists()) {
    throw const MeasureCleanupException();
  }
}

class MeasureCleanupException implements Exception {
  const MeasureCleanupException();
}

/// Owns a unique config directory and attempts to trash it on every exit path.
/// The callbacks permit tests to exercise both exits without writing credentials.
Future<T> withTemporaryMeasureConfig<T>(
  String config,
  Future<T> Function(String configPath) work, {
  Future<Directory> Function()? createDirectory,
  Future<void> Function(String path, String contents)? writeConfig,
  Future<void> Function(String path)? trashDirectory,
}) async {
  final create =
      createDirectory ??
      () => Directory.systemTemp.createTemp('portal-xray-measure-');
  final write =
      writeConfig ??
      (String path, String contents) async {
        await File(path).writeAsString(contents);
      };
  final trash = trashDirectory ?? trashMeasureDirectory;
  final directory = await create();
  try {
    final path = '${directory.path}${Platform.pathSeparator}config.json';
    await write(path, config);
    return await work(path);
  } finally {
    try {
      await trash(directory.path);
    } catch (_) {
      throw const MeasureCleanupException();
    }
  }
}
