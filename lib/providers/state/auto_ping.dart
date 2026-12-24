part of '../state.dart';

// The auto-ping switch, in the state layer: the setup action needs its period when it builds the
// child's document, and a view file cannot be imported from there.
//
// Two modes, two switches, two numbers. They look like one control on screen because the owner
// thinks of "the list in front of me", but nothing is shared: the engine's period is the engine's,
// the child's is the child's, and each is stored under its own key so a restart brings back the
// number that belonged to that mode.

/// One mode's auto-ping: whether it runs, how often, and who owns the number.
class AutoPingState {
  const AutoPingState({
    required this.enabled,
    required this.interval,
    this.asInSubscription = false,
  });

  final bool enabled;
  final Duration interval;

  /// "Как в подписке": the engine's own value stands and nothing is overridden.
  ///
  /// Only the network mode has such a value — a subscription carries no interval for Xray, so
  /// the switch there is the only owner of the number. Off is not the same thing as this: off
  /// means no background checks at all, this means the provider decides.
  final bool asInSubscription;

  AutoPingState copyWith({
    bool? enabled,
    Duration? interval,
    bool? asInSubscription,
  }) => AutoPingState(
    enabled: enabled ?? this.enabled,
    interval: interval ?? this.interval,
    asInSubscription: asInSubscription ?? this.asInSubscription,
  );
}

class AutoPingNotifier extends Notifier<AutoPingState> {
  // This notifier owns the settings. Mihomo uses native health checks; the Xray
  // view schedules its periodic sweeps using the resolved interval.

  bool get _simple =>
      ref.read(patchClashConfigProvider.select((s) => s.mode)) == Mode.global;

  bool get _mobile => ref.read(autoPingMobileProvider);

  @override
  AutoPingState build() {
    // The mode is part of the state, not a detail of the caller: switching the portal hands the
    // control the other mode's numbers instead of carrying one mode's period into the other.
    final xray =
        ref.watch(patchClashConfigProvider.select((s) => s.mode)) ==
        Mode.global;
    final settings = ref.watch(appSettingProvider);
    final mobile = ref.watch(autoPingMobileProvider);
    final stored = Duration(
      seconds: xray
          ? settings.portalPingXrayInterval
          : settings.portalPingRulesInterval,
    );
    final built = AutoPingState(
      enabled: xray
          ? settings.portalPingXrayEnabled
          : settings.portalPingRulesEnabled,
      interval: resolveAutoPingPeriod(stored, mobile: mobile, simple: xray),
      asInSubscription: xray ? false : settings.portalPingRulesAsInSubscription,
    );
    // A stored number this platform does not offer is moved onto one it does: on a phone that is
    // the floor, so a period chosen on the desk is never read back or run here, and elsewhere it
    // is a stop an older build offered and this one does not. The state above is what the timer
    // and the document use; the stored value follows in the next microtask, so a restart cannot
    // bring the old number back — and so a provider is not written during the build that reads it.
    if (built.interval != stored) {
      // The slot this number belongs to is decided by the mode at build time; if the owner
      // switches the portal before the microtask runs, `_persist` would land it in the other
      // mode's slot. Remember which mode built it and drop the write if that changed.
      final simple = _simple;
      Future<void>.microtask(() {
        if (!ref.mounted) return;
        if (_simple != simple) return;
        // The switch was moved in between: that write is the newer one, and it was made with the
        // same floor applied, so there is nothing left to migrate.
        if (state.interval != built.interval) return;
        _persist(built);
      });
    }
    return built;
  }

  AutoPingState get current => state;

  /// Applies one change from the dialog. The record and the stored setting move together, so a
  /// restart cannot bring back the previous number.
  void apply({bool? enabled, Duration? interval, bool? asInSubscription}) {
    final next = state.copyWith(
      enabled: enabled,
      interval: interval == null
          ? null
          : resolveAutoPingPeriod(interval, mobile: _mobile, simple: _simple),
      asInSubscription: asInSubscription,
    );
    if (next.enabled == state.enabled &&
        next.interval == state.interval &&
        next.asInSubscription == state.asInSubscription) {
      return;
    }
    state = next;
    _persist(next);
    commonPrint.log(
      'portal auto ping (${_simple ? 'xray' : 'engine'}): '
      '${next.enabled ? 'on' : 'off'} '
      '${next.asInSubscription ? 'as in the subscription' : '${next.interval.inSeconds} s'}',
    );
  }

  /// Turns the switch on or off.
  void setEnabled(bool value, {VoidCallback? tick}) {
    apply(enabled: value);
  }

  /// Toggles server replacement without stopping the independent ping schedule.
  /// An explicit AUTO request also turns pings on so a winner can be measured.
  void setAutoSelectEnabled(bool value) {
    if (!_simple) return;
    ref.read(appSettingProvider.notifier).update(
      (s) => s.copyWith(
        portalXrayAutoSelectEnabled: value,
        portalPingXrayEnabled: value || s.portalPingXrayEnabled,
        portalSortXray: value && !s.portalXrayAutoSelectEnabled
            ? PortalSort.ping.name
            : s.portalSortXray,
      ),
    );
  }

  /// The provider's own value stands; nothing is overridden. Network mode only.
  void setAsInSubscription({VoidCallback? tick}) {
    apply(enabled: true, asInSubscription: true);
  }

  /// A period of our own: this is what turns an override on.
  void setInterval(Duration interval, {VoidCallback? tick}) {
    apply(interval: interval, asInSubscription: false);
  }

  void _persist(AutoPingState value) {
    final settings = ref.read(appSettingProvider.notifier);
    if (_simple) {
      settings.update(
        (s) => s.copyWith(
          portalPingXrayEnabled: value.enabled,
          portalPingXrayInterval: value.interval.inSeconds,
          // Enabling measurements alone never changes the chosen list order.
          // Only the explicit AUTO action selects ping order.
          portalXrayAutoSelectEnabled:
              value.enabled && s.portalXrayAutoSelectEnabled,
        ),
      );
      return;
    }
    settings.update(
      (s) => s.copyWith(
        portalPingRulesEnabled: value.enabled,
        portalPingRulesInterval: value.interval.inSeconds,
        portalPingRulesAsInSubscription: value.asInSubscription,
      ),
    );
  }
}

final autoPingProvider = NotifierProvider<AutoPingNotifier, AutoPingState>(
  AutoPingNotifier.new,
);

/// Whether this build is the phone's, and so whether the period is bounded by the phone's floor.
///
/// The rule lives in [autoPingStopsFor] and [resolveAutoPingPeriod]; this only says which side of
/// it the app is on. A provider rather than a direct read of [system], for the same reason the
/// mode is one: a test has to be able to put the app on a phone without owning one, and the
/// dialog and the timer have to agree on the answer.
final autoPingMobileProvider = Provider<bool>((ref) => system.isMobile);

/// Whether this build is Android TV's: TV gets the 120 s default and never a
/// battery warning.
final autoPingTvProvider = Provider<bool>((ref) => system.isTV);

/// The fresh/default auto-ping period for this build's platform: 600 s on an
/// Android phone, 120 s on Android TV and desktop. Only a default — an
/// explicit persisted interval is never replaced by it.
final autoPingDefaultIntervalProvider = Provider<Duration>((ref) {
  final mobile = ref.watch(autoPingMobileProvider);
  final tv = ref.watch(autoPingTvProvider);
  return Duration(seconds: autoPingDefaultSeconds(mobile: mobile, tv: tv));
});

/// How often the auto-ping dialog re-reads the OS power source while open, so
/// unplugging or plugging in a laptop flips the battery warning.
const autoPingPowerPollInterval = Duration(seconds: 5);

/// Reads the OS power source for the battery warning.
typedef AutoPingPowerReader = Future<PowerStatus> Function();

/// The reader behind the battery warning; overridden in tests.
final autoPingPowerStatusProvider = Provider<AutoPingPowerReader>(
  (ref) => readPowerStatus,
);

/// The auto-ping clock a completed manual ping belongs to.
enum AutoPingCore { xray, mihomo }

/// One manual-ping lifecycle edge, broadcast to the single owner of that
/// core's auto-ping countdown (`_TcpDelaySweep` for Xray).
///
/// The start edge pauses the countdown while the manual measurement runs; the
/// completion edge restarts it for a full interval from the completion moment.
/// No second timer or service is created.
class AutoPingManualEvent {
  const AutoPingManualEvent({
    required this.seq,
    required this.core,
    required this.started,
    this.completedAtMillis,
  });

  final int seq;
  final AutoPingCore core;
  final bool started;
  final int? completedAtMillis;
}

class AutoPingManualNotifier extends Notifier<AutoPingManualEvent?> {
  int _seq = 0;

  @override
  AutoPingManualEvent? build() => null;

  void started(AutoPingCore core) {
    state = AutoPingManualEvent(seq: ++_seq, core: core, started: true);
  }

  void completed(AutoPingCore core, {int? atMillis}) {
    state = AutoPingManualEvent(
      seq: ++_seq,
      core: core,
      started: false,
      completedAtMillis: atMillis ?? DateTime.now().millisecondsSinceEpoch,
    );
  }
}

final autoPingManualProvider =
    NotifierProvider<AutoPingManualNotifier, AutoPingManualEvent?>(
      AutoPingManualNotifier.new,
    );

/// Reads the persisted completion stamp of a core's last manual ping.
///
/// Xray uses it when the widget mounts after a headless notification ping, so
/// that its one timer continues from the native completion instead of waiting
/// a fresh interval or firing on the old deadline. Overridden in tests.
final autoPingManualPingAtProvider =
    Provider<Future<int?> Function(AutoPingCore)>(
      (ref) => (core) => switch (core) {
        AutoPingCore.xray => PortalRuntime.instance.manualPingAt(
          PortalOwner.xray,
        ),
        AutoPingCore.mihomo => PortalRuntime.instance.manualPingAt(
          PortalOwner.mihomo,
        ),
      },
    );
