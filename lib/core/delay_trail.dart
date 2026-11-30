/// The rules a row's trail of numbers follows, without a provider, a widget or a socket.
///
/// A trail has exactly one order — index 0 is the newest number — and two writers: the portal's
/// own sweep, and the engine reporting the records it wrote while timing its groups. Two orders
/// once lived in the same list (`begin` appended a placeholder while `record` prepended), so the
/// row drew the oldest number as the newest and spent a slot on a placeholder nobody read.
/// Keeping the rules here, as plain functions, is what lets tests pin them.
library;

/// How many numbers a row keeps: the one on screen and the two it replaced.
const int delayTrailLength = 3;

/// The number a row is ranked by: its newest reading, never its oldest.
///
/// A row with no trail has no number of its own, and its caller falls back to whatever the core
/// says — that is a display fallback, not a measurement.
int? newestDelay(List<int?>? trail) =>
    (trail == null || trail.isEmpty) ? null : trail.first;

/// A reading the trail can hold: mihomo answers `-1` for a timeout and `-2` for a failure, and
/// neither is a fast server. Anything above zero is the number; the rest is "asked, no answer".
int? delayReading(int? raw) => (raw != null && raw > 0) ? raw : null;

/// [trail] with [ms] as its newest number, the rest moving one slot left, the fourth falling off.
List<int?> pushDelayReading(List<int?> trail, int? ms) =>
    <int?>[ms, ...trail].take(delayTrailLength).toList();

/// Which trail entries are echoes of the same mihomo history record.
///
/// The engine's own tests are reported twice on the way to the app: once as the answer to the
/// request that asked for it, once as a `delay` event when the core reads the record back from
/// mihomo's history. Both are the same physical measurement, so without this a single press
/// would take two slots and the trail would read as history being doubled instead of shifted.
/// The pair of memories is symmetric because the two reports race: either can arrive first.
class DelayEchoes {
  final Map<String, Set<String>> _fromCore = {};
  final Map<String, Set<String>> _fromApp = {};

  /// The app is writing [ms] for [name].
  ///
  /// True when the core had already reported this very measurement, so the trail holds it and
  /// this write must not add a second slot. A different number is a new measurement.
  bool appWrote(String name, String? recordId) {
    if (recordId == null) return false;
    if (_fromCore[name]?.remove(recordId) == true) return true;
    (_fromApp[name] ??= {}).add(recordId);
    return false;
  }

  /// The core reported [ms] for [name].
  ///
  /// True when it is the echo of a measurement this app just wrote: the number is in the trail
  /// already, and writing it again would show one test as two.
  bool coreReported(String name, String? recordId) {
    if (recordId == null) return false;
    if (_fromApp[name]?.remove(recordId) == true) return true;
    (_fromCore[name] ??= {}).add(recordId);
    return false;
  }

  /// Forgets both memories: another profile's numbers are not these numbers.
  void clear() {
    _fromCore.clear();
    _fromApp.clear();
  }
}
