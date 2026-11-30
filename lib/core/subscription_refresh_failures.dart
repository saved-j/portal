import 'dart:convert';
import 'dart:io';

import 'package:fl_clash/common/print.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:path/path.dart' show basename, join;

/// Persisted per-profile background-refresh failure marks, ids only.
///
/// The mark must survive a process death (R-060 "until a successful refresh"),
/// so it is written to an app-owned file. The write is:
/// - Windows-safe: a live file that exists is retired first, because Windows
///   `File.rename` refuses to replace an existing destination;
/// - serialized: concurrent refreshes can never share a staging name or
///   interleave;
/// - crash-recoverable: a live file that is missing or corrupt falls back to
///   the newest retained candidate;
/// - never destructive: nothing is ever deleted or unlinked, and no secret —
///   url, header, key or body — is ever written.
class SubscriptionRefreshFailuresStore {
  SubscriptionRefreshFailuresStore(this.homePath);

  /// Resolves to the app-owned data directory.
  final Future<String> homePath;

  Future<void> _writing = Future.value();

  /// Test-only: when non-null, the next [write] runs it instead of touching
  /// disk, so callers can verify a persist failure is contained.
  Future<void> Function()? writeFailure;

  static const _fileName = 'subscription_refresh_failures.json';
  static int _writeSeq = 0;

  /// A token unique within the process and ordered across restarts: the fixed
  /// microsecond timestamp dominates, the zero-padded sequence breaks ties.
  String _nextToken() {
    final micros = DateTime.now().microsecondsSinceEpoch;
    final seq = _writeSeq++;
    return '$micros-${seq.toString().padLeft(6, '0')}';
  }

  static String _livePath(String home) => join(home, _fileName);
  static String _retainedPrefix(String home) => join(home, '$_fileName.retained.');

  Future<void> write(Set<int> ids) {
    final task = _writing.then((_) {
      final hook = writeFailure;
      if (hook != null) {
        writeFailure = null;
        return hook();
      }
      return _write(ids);
    });
    // A failed write must not poison the queue for later writes.
    _writing = task.then((_) {}, onError: (_) {});
    return task;
  }

  Future<void> _write(Set<int> ids) async {
    final home = await homePath;
    final live = File(_livePath(home));
    final token = _nextToken();
    final staged = File('${_livePath(home)}.staging.$token');
    final retained = File('${_retainedPrefix(home)}$token');
    await staged.parent.create(recursive: true);
    await staged.writeAsString(_encode(ids), flush: true);
    // Retire the current live file first (never delete): Windows refuses to
    // rename over an existing destination, and the retired copy is the
    // crash-recovery candidate when the promote below never happens.
    if (await live.exists()) {
      await live.rename(retained.path);
    }
    await staged.rename(live.path);
  }

  Future<Set<int>?> read() async {
    final home = await homePath;
    final fromLive = await _tryRead(File(_livePath(home)));
    if (fromLive != null) return fromLive;
    for (final retained in await _retainedCandidates(home)) {
      final recovered = await _tryRead(retained);
      if (recovered != null) return recovered;
    }
    return null;
  }

  Future<Set<int>?> _tryRead(File file) async {
    try {
      if (!await file.exists()) return null;
      final content = await file.readAsString();
      if (content.isEmpty) return null;
      final data = jsonDecode(content);
      if (data is! Map || data['version'] != 1 || data['failed'] is! List) {
        return null;
      }
      return {
        for (final id in data['failed'] as List)
          if (id is int) id,
      };
    } catch (error) {
      commonPrint.log(
        'refresh failures candidate unreadable: ${compactError(error)}',
        logLevel: LogLevel.warning,
      );
      return null;
    }
  }

  /// Try the newest retained file first, but continue to an older intact copy
  /// if that candidate is corrupt. A fresh app may not have a directory yet.
  Future<List<File>> _retainedCandidates(String home) async {
    final prefix = basename(_retainedPrefix(home));
    final dir = Directory(home);
    if (!await dir.exists()) return const [];
    final candidates = <File>[];
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is! File) continue;
      if (!basename(entity.path).startsWith(prefix)) continue;
      candidates.add(entity);
    }
    candidates.sort((a, b) => b.path.compareTo(a.path));
    return candidates;
  }

  static String _encode(Set<int> ids) => jsonEncode({
    'version': 1,
    'failed': ids.toList()..sort(),
  });
}
