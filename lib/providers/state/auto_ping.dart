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
  }) =>
      AutoPingState(
        enabled: enabled ?? this.enabled,
        interval: interval ?? this.interval,
        asInSubscription: asInSubscription ?? this.asInSubscription,
      );
}

class AutoPingNotifier extends Notifier<AutoPingState> {
  Timer? _timer;
  VoidCallback? _tick;

  bool get _simple =>
      ref.read(patchClashConfigProvider.select((s) => s.mode)) == Mode.global;

  bool get _mobile => ref.read(autoPingMobileProvider);

  @override
  AutoPingState build() {
    // The mode is part of the state, not a detail of the caller: switching the portal hands the
    // control the other mode's numbers instead of carrying one mode's period into the other.
    final xray = ref.watch(patchClashConfigProvider.select((s) => s.mode)) ==
        Mode.global;
    final settings = ref.watch(appSettingProvider);
    final mobile = ref.watch(autoPingMobileProvider);
    ref.onDispose(() => _timer?.cancel());
    final stored = Duration(
      seconds: xray
          ? settings.portalPingXrayInterval
          : settings.portalPingRulesInterval,
    );
    final built = AutoPingState(
      enabled:
          xray ? settings.portalPingXrayEnabled : settings.portalPingRulesEnabled,
      interval: resolveAutoPingPeriod(stored, mobile: mobile),
      asInSubscription:
          xray ? false : settings.portalPingRulesAsInSubscription,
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
    // A timer cannot be started while the state is still being built, so the first period is
    // scheduled for the next microtask.
    if (built.enabled) {
      Future<void>.microtask(() {
        if (!ref.mounted) return;
        _restart(built.interval);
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
          : resolveAutoPingPeriod(interval, mobile: _mobile),
      asInSubscription: asInSubscription,
    );
    if (next.enabled == state.enabled &&
        next.interval == state.interval &&
        next.asInSubscription == state.asInSubscription) {
      return;
    }
    state = next;
    _persist(next);
    if (next.enabled) {
      _restart(next.interval);
    } else {
      _timer?.cancel();
      _timer = null;
    }
    commonPrint.log(
      'portal auto ping (${_simple ? 'xray' : 'engine'}): '
      '${next.enabled ? 'on' : 'off'} '
      '${next.asInSubscription ? 'as in the subscription' : '${next.interval.inSeconds} s'}',
    );
  }

  /// Turns the switch on or off; [tick] is the work one period does.
  void setEnabled(bool value, {VoidCallback? tick}) {
    if (tick != null) _tick = tick;
    apply(enabled: value);
  }

  /// The provider's own value stands; nothing is overridden. Network mode only.
  void setAsInSubscription({VoidCallback? tick}) {
    if (tick != null) _tick = tick;
    apply(enabled: true, asInSubscription: true);
  }

  /// A period of our own: this is what turns an override on.
  void setInterval(Duration interval, {VoidCallback? tick}) {
    if (tick != null) _tick = tick;
    apply(interval: interval, asInSubscription: false);
  }

  void _persist(AutoPingState value) {
    final settings = ref.read(appSettingProvider.notifier);
    if (_simple) {
      settings.update(
        (s) => s.copyWith(
          portalPingXrayEnabled: value.enabled,
          portalPingXrayInterval: value.interval.inSeconds,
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

  void _restart(Duration period) {
    _timer?.cancel();
    _timer = Timer.periodic(period, (_) => _tick?.call());
  }
}

final autoPingProvider =
    NotifierProvider<AutoPingNotifier, AutoPingState>(AutoPingNotifier.new);

/// Whether this build is the phone's, and so whether the period is bounded by the phone's floor.
///
/// The rule lives in [autoPingStopsFor] and [resolveAutoPingPeriod]; this only says which side of
/// it the app is on. A provider rather than a direct read of [system], for the same reason the
/// mode is one: a test has to be able to put the app on a phone without owning one, and the
/// dialog and the timer have to agree on the answer.
final autoPingMobileProvider = Provider<bool>((ref) => system.isMobile);

/// Default period, and the shortest one a phone runs without asking. The same order as mihomo's
/// own url-test clock, but chosen for what the owner reads, not for what a balancer needs: a
/// minute is short enough that a dead node is noticed while he is still looking at it.
const defaultAutoPingInterval = Duration(seconds: 60);
