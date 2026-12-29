import 'dart:async';
import 'dart:convert';
import 'dart:io';

final _measureProcesses = <Process>{};
int _measureGeneration = 0;
int get measureProcessGeneration => _measureGeneration;

void cancelMeasureProcesses() {
  _measureGeneration++;
  for (final process in _measureProcesses) {
    process.kill(ProcessSignal.sigkill);
  }
}

/// Runs one measurement as an owned child. A timeout always reaps the child; wrapping
/// Process.run in Future.timeout would leave the Xray process running in the background.
Future<({int exitCode, String stdout, bool timedOut})> runMeasureProcess(
  String executable,
  List<String> arguments, {
  String? workingDirectory,
  Map<String, String>? environment,
  required Duration deadline,
  int? generation,
  String? input,
}) async {
  generation ??= _measureGeneration;
  if (generation != _measureGeneration) {
    return (exitCode: -1, stdout: '', timedOut: false);
  }
  final process = await Process.start(
    executable,
    arguments,
    workingDirectory: workingDirectory,
    environment: environment,
  );
  _measureProcesses.add(process);
  if (generation != _measureGeneration) process.kill(ProcessSignal.sigkill);
  unawaited(
    process.exitCode.whenComplete(() => _measureProcesses.remove(process)),
  );
  final stdout = process.stdout.transform(utf8.decoder).join();
  final stderr = process.stderr.drain<void>();
  final writing = () async {
    try {
      if (input != null) process.stdin.add(utf8.encode(input));
      await process.stdin.close();
      return true;
    } catch (_) {
      // The child may have failed validation or been cancelled while writing.
      process.kill();
      return false;
    }
  }();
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
  final sent = await writing;
  return (exitCode: sent ? exit : -1, stdout: output, timedOut: timedOut);
}
