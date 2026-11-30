part of '../state.dart';

/// Persisted per-profile background-refresh failure marks (R-060), ids only.
///
/// The mark must outlive a process death: "marks the subscription icon until a
/// successful refresh" is not satisfied if a cold launch silently clears the
/// icon. This notifier seeds itself from an app-owned file and writes back
/// through [SubscriptionRefreshFailuresStore], which serializes writes, retires
/// instead of deleting, and recovers from a retained candidate after a crash.
class SubscriptionRefreshFailuresNotifier extends Notifier<Set<int>> {
  late final Future<void> _loaded;
  late final SubscriptionRefreshFailuresStore _store;

  @override
  Set<int> build() {
    _store = SubscriptionRefreshFailuresStore(appPath.homeDirPath);
    _loaded = _load();
    return const {};
  }

  /// Completes once the persisted marks have been read (or the read failed).
  Future<void> get ready => _loaded;

  /// The store this notifier writes through, exposed for failure-path tests.
  SubscriptionRefreshFailuresStore get store => _store;

  Future<void> _load() async {
    final ids = await _store.read();
    if (ids != null && ids.isNotEmpty) {
      state = ids;
    }
  }

  Future<void> markFailed(int id) async {
    await _loaded;
    state = {...state, id};
    await _persist();
  }

  Future<void> markSucceeded(int id) async {
    await _loaded;
    state = state.difference({id});
    await _persist();
  }

  /// Called when a profile is deleted: its mark can no longer be cleared by a
  /// refresh that will never come.
  Future<void> forget(int id) async {
    await _loaded;
    if (!state.contains(id)) return;
    state = state.difference({id});
    await _persist();
  }

  Future<void> _persist() async {
    final snapshot = state;
    try {
      await _store.write(snapshot);
    } catch (error) {
      // Fail closed: the in-memory mark already moved; a failed write only
      // loses the across-restart copy, and that is logged rather than silent.
      commonPrint.log(
        'refresh failures save failed: ${compactError(error)}',
        logLevel: LogLevel.warning,
      );
    }
  }
}

final subscriptionRefreshFailuresProvider =
    NotifierProvider<SubscriptionRefreshFailuresNotifier, Set<int>>(
      SubscriptionRefreshFailuresNotifier.new,
    );
