import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Runs one measurement as an owned child. A timeout always reaps the child; wrapping
/// Process.run in Future.timeout would leave the Xray process running in the background.
Future<({int exitCode, String stdout, bool timedOut})> runMeasureProcess(
  String executable,
  List<String> arguments, {
  String? workingDirectory,
  Map<String, String>? environment,
  required Duration deadline,
}) async {
  final process = await Process.start(
    executable,
    arguments,
    workingDirectory: workingDirectory,
    environment: environment,
  );
  final stdout = process.stdout.transform(utf8.decoder).join();
  final stderr = process.stderr.drain<void>();
  var timedOut = false;
  final exit = await process.exitCode.timeout(
    deadline,
    onTimeout: () async {
      timedOut = true;
      process.kill();
      return process.exitCode.timeout(
        const Duration(seconds: 1),
        onTimeout: () {
          process.kill(ProcessSignal.sigkill);
          return process.exitCode;
        },
      );
    },
  );
  final output = await stdout;
  await stderr;
  return (exitCode: exit, stdout: output, timedOut: timedOut);
}
