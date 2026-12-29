import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

final _measureProcesses = <Process>{};
int _measureGeneration = 0;
int get measureProcessGeneration => _measureGeneration;

void cancelMeasureProcesses() {
  _measureGeneration++;
  for (final worker in _workers.toList()) {
    worker.retire(force: true);
  }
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

// Keep the sweep's four independent lanes: MeasureTags can only own one
// measurement instance at a time in each process. Never queue private configs.
const measureWorkerLimit = 4;
const _maxRequestBytes = 8 << 20;
final _workers = <_MeasureWorker>{};
// Older packaged binaries exit before the v1 greeting. Avoid spawning a
// second process for every batch, but retry after an in-place upgrade.
String? _unsupportedBinary;
final _sinceHandshakeFailure = Stopwatch();

/// Returns null on transport/compatibility failure, not on a failed probe.
/// The caller may use the remaining budget for the old stdin-only command.
Future<String?> tryMeasureWorker(
  File binary, {
  required Map<String, String> environment,
  required String config,
  required List<String> tags,
  required String url,
  required int timeoutMs,
  required Duration deadline,
  required int generation,
  Duration idleTimeout = const Duration(minutes: 3),
}) async {
  if (generation != _measureGeneration ||
      deadline <= Duration.zero ||
      (binary.path == _unsupportedBinary &&
          _sinceHandshakeFailure.elapsed < const Duration(minutes: 5)) ||
      tags.length > 32 ||
      config.length +
              url.length +
              tags.fold<int>(0, (n, tag) => n + tag.length) >=
          _maxRequestBytes) {
    return null;
  }
  final idle = _workers.where((w) => w.idle != null);
  var worker = idle.where((w) => w.matches(binary, environment)).firstOrNull;
  if (worker == null) {
    if (_workers.length >= measureWorkerLimit) {
      if (idle.isEmpty) return null;
      idle.first.retire();
    }
    worker = _MeasureWorker(binary, environment);
    _workers.add(worker);
  }
  worker.idle?.cancel();
  worker.idle = null; // reserve before the first await, including process start
  try {
    final answer = await worker
        .exchange(config, tags, url, timeoutMs)
        .timeout(deadline);
    if (generation != _measureGeneration) return null;
    // Also recycle busy workers periodically to bound native library caches.
    if (worker.sequence >= 64) {
      worker.retire();
    } else if (_workers.contains(worker)) {
      worker.idle = Timer(idleTimeout, worker.retire);
    }
    return answer;
  } catch (_) {
    if (worker._process != null &&
        !worker.ready &&
        generation == _measureGeneration) {
      _unsupportedBinary = binary.path;
      _sinceHandshakeFailure
        ..reset()
        ..start();
    }
    worker.retire(force: true);
    return null;
  }
}

class _MeasureWorker {
  _MeasureWorker(this.binary, this.environment);

  final File binary;
  final Map<String, String> environment;
  Process? _process;
  Future<void> _flushed = Future.value();
  late final StreamIterator<String> _lines;
  Timer? idle;
  int sequence = 0;
  bool ready = false;

  bool matches(File file, Map<String, String> env) =>
      file.path == binary.path &&
      env.length == environment.length &&
      env.entries.every((e) => environment[e.key] == e.value);

  Future<String> exchange(
    String config,
    List<String> tags,
    String url,
    int timeoutMs,
  ) async {
    final id = ++sequence;
    final request = JsonUtf8Encoder().convert({
      'id': id,
      'config': config,
      'tags': tags,
      'url': url,
      'timeoutMs': timeoutMs,
    });
    if (request.length >= _maxRequestBytes) throw const FormatException();
    if (_process == null) {
      final child = await Process.start(
        binary.path,
        ['measure-serve'],
        workingDirectory: binary.parent.path,
        environment: environment,
      );
      child.stderr.drain<void>().ignore();
      child.stdin.done.ignore();
      if (!_workers.contains(this)) {
        // A timeout or generation change raced Process.start.
        child.kill(ProcessSignal.sigkill);
        child.stdin.close().ignore();
        child.stdout.drain<void>().ignore();
        throw StateError('cancelled');
      }
      _process = child;
      _lines = StreamIterator(_replyLines(child.stdout));
      unawaited(child.exitCode.then((_) => retire()));
      // An older binary rejects the command. Do not send it any config.
      if (!await _lines.moveNext().timeout(const Duration(seconds: 1)) ||
          _lines.current != 'portal-measure-v1') {
        throw const FormatException();
      }
      ready = true;
    }
    if (!_workers.contains(this)) throw StateError('cancelled');
    final child = _process!;
    child.stdin.add(request);
    child.stdin.add(const [10]);
    _flushed = child.stdin.flush();
    await _flushed;
    if (!await _lines.moveNext()) throw const FormatException();
    final reply = jsonDecode(_lines.current);
    if (reply is! Map || reply['id'] != id) throw const FormatException();
    final result = reply['result'];
    if (result is! Map ||
        (result['rows'] is! List && result['error'] is! String)) {
      throw const FormatException();
    }
    return jsonEncode(result);
  }

  void retire({bool force = false}) {
    if (!_workers.remove(this)) return;
    idle?.cancel();
    final child = _process;
    if (child == null) return;
    if (force) child.kill(ProcessSignal.sigkill);
    // EOF is normal shutdown. If cancellation interrupted a pipe write,
    // IOSink.close must wait for flush to release its stream binding.
    _flushed.whenComplete(() => child.stdin.close()).ignore();
    _lines.cancel().ignore();
    if (!force) {
      final guard = Timer(
        const Duration(seconds: 1),
        () => child.kill(ProcessSignal.sigkill),
      );
      unawaited(child.exitCode.then((_) => guard.cancel()));
    }
  }
}

// A plain LineSplitter buffers an unbounded line if the child misbehaves.
// A second reply before another request would violate the lockstep protocol.
Stream<String> _replyLines(Stream<List<int>> source) async* {
  final buffer = BytesBuilder(copy: false);
  await for (final chunk in source) {
    if (buffer.length + chunk.length > 1 << 20) throw const FormatException();
    final end = chunk.indexOf(10);
    if (end < 0) {
      buffer.add(chunk);
      continue;
    }
    if (end != chunk.length - 1) throw const FormatException();
    buffer.add(chunk.sublist(0, end));
    yield utf8.decode(buffer.takeBytes());
  }
}
