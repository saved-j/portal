import 'dart:io';

import 'package:fl_clash/core/desktop/xray_child.dart';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/providers/portal_window_visual.dart';
import 'package:fl_clash/views/proxies/proxies.dart';
import 'package:fl_clash/views/profiles/profiles.dart';
import 'package:fl_clash/views/navigation.dart';
import 'package:fl_clash/views/tutorial/portal_tutorial.dart';
import 'package:fl_clash/views/tutorial/tutorial_bus.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:fl_clash/common/outbound.dart';
import 'package:fl_clash/ui/haptics.dart';
import 'package:fl_clash/core/delay_trail.dart';
import 'package:fl_clash/core/sweep_ledger.dart';
import 'package:fl_clash/core/update_backoff.dart';
import 'package:fl_clash/core/auto_country_filter.dart';
import 'package:fl_clash/core/auto_node_exclusions.dart';
import 'package:fl_clash/core/xray_measure.dart';
import 'package:fl_clash/core/xray_shade_catalog.dart';
import 'package:fl_clash/core/xray_ping.dart';
import 'package:fl_clash/core/auto_ping_period.dart';
import 'package:fl_clash/core/power_status.dart';
import 'package:fl_clash/core/xray_subscription.dart';
import 'package:fl_clash/core/portal_document.dart';
import 'package:fl_clash/core/portal_feed.dart';
import 'package:fl_clash/core/subscription_health.dart';
import 'package:fl_clash/l10n/l10n.dart';
import '../profiles/subscription_facts.dart';
import '../profiles/subscription_lights.dart' show readSubscriptionHealth;
import 'package:fl_clash/plugins/portal_runtime.dart';
import 'package:fl_clash/plugins/portal_switch_timing.dart';
import 'package:fl_clash/plugins/xray.dart';
import 'package:yaml/yaml.dart';
import 'dart:async';

import '../../core/desktop/measure_process.dart';
import 'dart:convert';
import 'widgets/auto_exclusion_tutorial.dart';
import 'widgets/auto_fastest_button.dart';
import 'widgets/simple_mode_intro.dart';
import 'hero.dart' show tourScrollLocked, portalClosedAtMs, portalOpenedAtMs;
import 'portal_stage.dart';
import 'portal_visual_focus.dart';

export 'package:fl_clash/providers/state.dart'
    show PortalFiltersNotifier, portalFiltersProvider, portalGroups, portalVisibleGroups;

extension PortalSortExt on PortalSort {
  String get label => switch (this) {
    PortalSort.subscription => 'asInSubscription',
    PortalSort.ping => 'byPing',
    PortalSort.alphabet => 'byName',
  };

  PortalSort get next => switch (this) {
    PortalSort.subscription => PortalSort.ping,
    PortalSort.ping => PortalSort.alphabet,
    PortalSort.alphabet => PortalSort.subscription,
  };
}

/// The order of the server list, kept per mode.
///
/// The two modes show different servers from different builds of the same subscription, and
/// the owner wants them ordered differently: rules by ping, the simple portal as the panel
/// sent it. One stored value per mode, so switching never rewrites the other's choice.
class PortalSortNotifier extends Notifier<PortalSort> {
  bool get _simple =>
      ref.read(patchClashConfigProvider.select((s) => s.mode)) == Mode.global;

  @override
  PortalSort build() {
    // Watched, so flipping the switch re-reads the other mode's stored order.
    final mode = ref.watch(patchClashConfigProvider.select((s) => s.mode));
    final settings = ref.watch(appSettingProvider);
    final stored = mode == Mode.global
        ? settings.portalSortXray
        : settings.portalSortRules;
    return PortalSort.values.firstWhere(
      (value) => value.name == stored,
      orElse: () => PortalSort.subscription,
    );
  }

  void cycle() {
    final next = state.next;
    ref
        .read(appSettingProvider.notifier)
        .update(
          (settings) => _simple
              ? settings.copyWith(portalSortXray: next.name)
              : settings.copyWith(portalSortRules: next.name),
        );
  }
}

final portalSortProvider = NotifierProvider<PortalSortNotifier, PortalSort>(
  PortalSortNotifier.new,
);

/// A working copy while the AUTO exclusion editor is open. The saved setting is
/// not changed until OK or a confirmed Save on Back.
class AutoExclusionEditorNotifier
    extends Notifier<({int? profileId, Set<String> excluded})?> {
  @override
  ({int? profileId, Set<String> excluded})? build() => null;

  void open(List<XrayServerConfig> servers) {
    final id = ref.read(currentProfileIdProvider);
    state = (
      profileId: id,
      excluded: initialAutoExcludedNodes(
        ref.read(appSettingProvider),
        id,
        servers,
      ).toSet(),
    );
  }

  void toggle(String name) {
    final draft = state;
    if (draft == null) return;
    final next = {...draft.excluded};
    if (!next.add(name)) next.remove(name);
    state = (profileId: draft.profileId, excluded: next);
  }

  void discard() => state = null;

  void save() {
    final draft = state;
    if (draft == null) return;
    ref
        .read(appSettingProvider.notifier)
        .update(
          (settings) => withPortalAutoExcludedNodes(
            settings,
            draft.profileId,
            draft.excluded.toList()..sort(),
          ),
        );
    state = null;
  }
}

final autoExclusionEditorProvider =
    NotifierProvider<
      AutoExclusionEditorNotifier,
      ({int? profileId, Set<String> excluded})?
    >(AutoExclusionEditorNotifier.new);

/// The real plan card, also the moving anchor of the AUTO editor hint.
final portalPlanCardKey = GlobalKey();

/// The server picked in each mode, kept apart and keyed by profile.
///
/// The two lists are different builds of one subscription: the rules list names the
/// engine's servers, the simple portal names the child's, and a name picked in one means
/// nothing in the other. One stored pick for both would move the highlight onto a server
/// that is not in the list — and one stored pick for every profile moved it onto a server
/// that is not in *this* subscription at all.
///
/// The pick of the child's node is a commit, not a hope: it is written only after the child
/// acknowledged the tunnel, so what this list highlights is always what the child runs.
class PortalSelectionNotifier
    extends Notifier<({Map<String, String> rules, String xray})> {
  @override
  ({Map<String, String> rules, String xray}) build() {
    final settings = ref.watch(appSettingProvider);
    final profileId = ref.watch(currentProfileIdProvider);
    return (
      rules: portalRulePicksFor(settings, profileId),
      xray: portalXrayPickFor(settings, profileId),
    );
  }

  /// A filter's pick in the rules list, written beside the engine's own selection: the
  /// engine answers for itself, and this is what the list falls back to when it does not.
  void pickRule(String group, String proxy) {
    final profileId = ref.read(currentProfileIdProvider);
    final settings = withPortalRulePick(
      ref.read(appSettingProvider),
      profileId,
      group,
      proxy,
    );
    state = (
      rules: portalRulePicksFor(settings, profileId),
      xray: portalXrayPickFor(settings, profileId),
    );
    ref.read(appSettingProvider.notifier).update((_) => settings);
  }

  /// The Xray node the child runs, written only once the child has taken the tunnel.
  void pickXray(String proxy, {int? profileId}) {
    final profile = profileId ?? ref.read(currentProfileIdProvider);
    if (portalXrayPickFor(ref.read(appSettingProvider), profile) == proxy) {
      return;
    }
    final settings = withPortalXrayPick(
      ref.read(appSettingProvider),
      profile,
      proxy,
    );
    state = (
      rules: portalRulePicksFor(settings, profile),
      xray: portalXrayPickFor(settings, profile),
    );
    ref.read(appSettingProvider.notifier).update((_) => settings);
  }
}

final portalSelectionProvider =
    NotifierProvider<
      PortalSelectionNotifier,
      ({Map<String, String> rules, String xray})
    >(PortalSelectionNotifier.new);

/// Which group the strip shows. Null means "the first one the panel offers",
/// which survives subscription updates that reorder groups.
///
/// The highlighted chip is part of what the owner last looked at, so it is stored with the
/// picker itself (one name per mode, beside that mode's list order) and comes back after a
/// restart. It is not a pick: a group whose server was never chosen keeps the one the panel
/// arranged, and only this strip's own tap moves the highlight.
class PortalGroupNotifier extends Notifier<String?> {
  bool get _simple =>
      ref.read(patchClashConfigProvider.select((s) => s.mode)) == Mode.global;

  @override
  String? build() {
    final mode = ref.watch(patchClashConfigProvider.select((s) => s.mode));
    final settings = ref.watch(appSettingProvider);
    final profileId = ref.watch(currentProfileIdProvider);
    return portalGroupFor(settings, profileId, mode == Mode.global);
  }

  void pick(String? name) {
    state = name;
    final profileId = ref.read(currentProfileIdProvider);
    ref
        .read(appSettingProvider.notifier)
        .update(
          (settings) => withPortalGroup(settings, profileId, _simple, name),
        );
    // The porthole's mark and the strip read the profile's current group; a chip that only
    // moved its own state left the two disagreeing.
    if (name != null) {
      ref.read(proxiesActionProvider.notifier).updateCurrentGroupName(name);
    }
  }
}

final portalGroupProvider = NotifierProvider<PortalGroupNotifier, String?>(
  PortalGroupNotifier.new,
);

/// The row the user just tapped. The engine may take a moment to switch, so the
/// highlight moves at once and this clears when the group reports the same choice.
class PortalPendingNotifier extends Notifier<Map<String, String>> {
  @override
  Map<String, String> build() => const {};

  void pick(String group, String proxy) => state = {...state, group: proxy};

  void clear(String group) {
    if (!state.containsKey(group)) return;
    state = {...state}..remove(group);
  }
}

final portalPendingProvider =
    NotifierProvider<PortalPendingNotifier, Map<String, String>>(
      PortalPendingNotifier.new,
    );

/// Delays measured by this process, for the servers of the simple portal.
///
/// The engine only reports delays for the servers it holds; the child's servers are not among
/// them, so a TCP handshake from here is the only measurement those rows can have. An engine
/// row is never put in this map: its number is the engine's own, taken through the tunnel it
/// built. A missing key means "not asked yet"; a null entry means "asked, no answer" — and a
/// null is also the honest answer for a name that only resolves to the tunnel's own address.
final tcpDelayProvider =
    NotifierProvider<TcpDelayNotifier, Map<String, List<int?>>>(
      TcpDelayNotifier.new,
    );

/// The engine's rows' numbers, kept apart from the child's.
///
/// The two lists name different servers and measure them differently: the child's number is a
/// request this process dials through its node, the engine's is the engine's own URLTEST. They
/// look the same on screen and must never share storage: a name that exists in both
/// subscriptions would otherwise show the other core's number, and a switch would look like
/// nothing had been measured at all.
///
/// A trail is newest first, at most three numbers, and it has two writers that are both the
/// engine: this app's own test and the engine's own URLTEST, which reports every record it
/// writes. A report already received before this provider existed contributes one known slot.
final engineDelayProvider =
    NotifierProvider<EngineDelayNotifier, Map<String, List<int?>>>(
      EngineDelayNotifier.new,
    );

/// The engine rows' trails: the numbers this app measured and the ones the engine measured.
class EngineDelayNotifier extends Notifier<Map<String, List<int?>>> {
  final SweepLedger ledger = SweepLedger();

  /// One physical measurement is one slot, though both writers report it.
  final DelayEchoes _echoes = DelayEchoes();

  int get sweepId => ledger.id;
  Mode? get sweepMode => ledger.mode;
  int beginSweep(Mode mode) => ledger.begin(mode);
  void cancelSweep() {
    ledger.cancel();
    _echoes.clear();
    state = const {};
    ref.read(portalDelayReportsProvider.notifier).clear();
    ref.read(portalRpcDelayReportsProvider.notifier).clear();
  }

  bool isCurrentSweep(int id, Mode mode) => ledger.isCurrent(id, mode);
  bool isFresh(String name) => ledger.isFresh(name);

  @override
  Map<String, List<int?>> build() {
    ref.listen(portalDelayEpochProvider, (previous, next) {
      ledger.reset();
      _echoes.clear();
      state = _replayHistory();
    });
    ref.listen(currentProfileIdProvider, (previous, next) {
      if (previous != next) resetForProfile();
    });
    ref.listen(patchClashConfigProvider.select((s) => s.mode), (
      previous,
      next,
    ) {
      if (previous != next) cancelSweep();
    });
    // The sink keeps the last three real reports per row, even before this provider exists.
    // Replay them oldest-first so the newest-first trail shows the three that already happened,
    // without inventing any earlier readings. The snapshot read and the listen below are both
    // synchronous parts of this build, so a report cannot slip between them: whatever arrives
    // later is adopted by the listener, never dropped.
    final initial = _replayHistory();
    ref.listen(portalDelayReportsProvider, (previous, next) {
      for (final entry in next.entries) {
        if (previous?[entry.key] == entry.value) continue;
        if (entry.value.reordered case final readings?) {
          // An older slot changed. Keep the newest reading's freshness.
          state = {...state, entry.key: readings};
          continue;
        }
        _adoptCoreReport(entry.key, entry.value.delay);
      }
    });
    return initial;
  }

  /// Rebuild the trail from the sink's retained history, oldest first. A reset that empties the
  /// trail — the epoch advance a re-apply emits — re-seeds it from the measurements the engine
  /// already reported, without inventing earlier readings and without a second measurer.
  Map<String, List<int?>> _replayHistory() {
    final received = ref
        .read(portalDelayReportsProvider.notifier)
        .historySnapshot();
    final replayed = <String, List<int?>>{};
    if (ref.read(patchClashConfigProvider).mode != Mode.global) {
      for (final entry in received.entries) {
        for (final report in entry.value) {
          final reading = delayReading(report.delay.value);
          replayed[entry.key] = pushDelayReading(
            replayed[entry.key] ?? const <int?>[],
            reading,
          );
          _echoes.coreReported(entry.key, report.delay.recordId);
          ledger.record(entry.key, reading);
        }
      }
    }
    return replayed;
  }

  /// The three-slot trail of one server's measurements, newest first. A server that has
  /// never been measured has no entry.
  List<int?> historyOf(String name) => state[name] ?? const <int?>[];

  /// A measurement is about to start. The spinner is drawn over the newest slot, so nothing is
  /// written here: a placeholder in the trail reads as "asked, no answer" and costs a real slot.
  void begin(Iterable<String> names) {
    ref.read(delayBusyProvider.notifier).addAll(names);
  }

  /// A number this app measured. The engine reports the same record again when it reads
  /// mihomo's history; that echo is dropped, or — if the report came first — already held.
  void record(String name, int? ms, {String? recordId}) {
    final reading = delayReading(ms);
    if (_echoes.appWrote(name, recordId)) {
      ref.read(delayBusyProvider.notifier).remove(name);
      ledger.record(name, reading);
      return;
    }
    _write(name, reading);
  }

  /// A number the engine measured on its own, reported as a new record in its history.
  ///
  /// Written only when it is not the echo of a test this app just sent, and only into this map:
  /// the child core's rows have their own trail and never see an engine number.
  void _adoptCoreReport(String name, Delay report) {
    if (ref.read(patchClashConfigProvider).mode == Mode.global) return;
    final reading = delayReading(report.value);
    if (_echoes.coreReported(name, report.recordId)) return;
    _write(name, reading);
  }

  void _write(String name, int? ms) {
    // Newest first: the fresh measurement lands in the newest slot and the older ones move
    // left. The value (or the timeout) has arrived, so the row stops spinning.
    state = {...state, name: pushDelayReading(state[name] ?? const [], ms)};
    ref.read(delayBusyProvider.notifier).remove(name);
    ledger.record(name, ms);
  }

  void resetForProfile() {
    ledger.reset();
    _echoes.clear();
    state = const {};
    ref.read(portalDelayReportsProvider.notifier).clear();
    ref.read(portalRpcDelayReportsProvider.notifier).clear();
  }
}

class TcpDelayNotifier extends Notifier<Map<String, List<int?>>> {
  /// The sweep's bookkeeping: freshness of each row and which sweep is the newest.
  ///
  /// Kept in a pure object so the rules that were wrong twice (a cancelled sweep coming back
  /// to life, another profile's dates looking fresh) are pinned by tests instead of memory.
  final SweepLedger ledger = SweepLedger();

  /// When each row was measured, by the phone's own clock.
  Map<String, DateTime> get measuredAt => ledger.measuredAt;

  /// The newest sweep's number. It only ever grows.
  int get sweepId => ledger.id;

  /// The mode the newest sweep belongs to.
  Mode? get sweepMode => ledger.mode;

  /// Picks this sweep attempted and the child refused: a refused node is not
  /// retried within the same run, whatever later batches report for it. The
  /// same refusal also keeps the end-of-sweep AUTO pass off that node.
  final Set<String> failedPicks = {};

  /// Starts a sweep for [mode] and answers its number.
  int beginSweep(Mode mode) {
    failedPicks.clear();
    return ledger.begin(mode);
  }

  /// Supersedes whatever is running — a mode switch, a new list.
  void cancelSweep() {
    ledger.cancel();
    failedPicks.clear();
    _generation++;
  }

  /// True while [id] is still the newest sweep and the mode has not changed.
  bool isCurrentSweep(int id, Mode mode) => ledger.isCurrent(id, mode);

  /// True when [name] has a number younger than the freshness window.
  bool isFresh(String name) => ledger.isFresh(name);

  /// Bumped by every sweep, and by a profile change. An answer arriving under an older
  /// number belongs to servers the list no longer shows — usually names that repeat in the
  /// new subscription — so it is dropped instead of written under the current key.
  int _generation = 0;

  @override
  Map<String, List<int?>> build() {
    // The measurements belong to the profile: a different one is a different set of servers,
    // so the rows, their dates and the sweep in flight all go with it instead of lighting up
    // names that only look alike.
    ref.watch(currentProfileIdProvider);
    ref.listen(appSettingProvider.select((s) => s.portalPingXrayAlgorithm), (
      _,
      _,
    ) {
      resetForProfile();
      unawaited(portalRuntime.stopMeasure());
      cancelMeasureProcesses();
    });
    ref.onDispose(() => _generation++);
    return const {};
  }

  /// The three-slot trail of one server's measurements, newest first.
  List<int?> historyOf(String name) => state[name] ?? const <int?>[];

  /// A measurement is about to start. The spinner is drawn over the newest slot, so nothing is
  /// written here: a placeholder in the trail reads as "asked, no answer" and costs a real slot.
  void begin(Iterable<String> names) {
    ref.read(delayBusyProvider.notifier).addAll(names);
  }

  /// Forgets everything measured for the previous profile: its rows, their dates and the
  /// sweep that was running. A profile change is a different subscription, and a number from
  /// the old one must not look fresh under a name that only matches by accident.
  void resetForProfile() {
    ledger.reset();
    state = const {};
    failedPicks.clear();
    _generation++;
  }

  /// A native timeout is fresh. A sweep that ran out of time before getting
  /// a result for the row must leave it eligible for the next measurement.
  void record(String name, int? ms, {bool markFresh = true}) {
    // Newest first: the fresh measurement lands in the newest slot and the older ones move
    // left. The value (or the timeout) has arrived, so the row stops spinning.
    state = {...state, name: pushDelayReading(state[name] ?? const [], ms)};
    ref.read(delayBusyProvider.notifier).remove(name);
    if (markFresh) ledger.record(name, ms);
  }

  /// Revokes every sweep in flight, for a list that is gone or has been replaced.
  ///
  /// Whoever started the work can stop it being written: the workers compare the generation
  /// they started under with the current one, so an answer that arrives after the list was
  /// disposed is dropped instead of lighting up a row nobody is looking at.
  void cancel() => _generation++;
}

/// Groups the user turned into a bypass: their outbound is DIRECT, so the chip can
/// simply go grey. The name people know for that state is 'не идёт через портал'.
class PortalBypassNotifier extends Notifier<Map<String, String?>> {
  @override
  Map<String, String?> build() {
    // The buffer is per (profile, mode): a group name belongs to one subscription's
    // routing rules, so a profile or mode switch must not leave the previous profile's
    // grey tiles sitting on the new one's filters.
    ref.watch(currentProfileIdProvider);
    ref.watch(patchClashConfigProvider.select((state) => state.mode));
    return const {};
  }

  /// Drops the remembered state without touching the proxy — used when the user picks a
  /// portal by hand for a filter that was out of the portal from the start.
  void forget(String name) {
    if (!state.containsKey(name)) return;
    state = {...state}..remove(name);
  }

  /// The press answers in the UI at once; the engine is told afterwards and its answer
  /// is not waited for. A chip that greys only when the core confirms reads as a dead
  /// control, and the user's job is not to watch the tunnel.
  void toggle(WidgetRef ref, Group group) {
    final selected =
        ref.read(selectedProxyNameProvider(group.name)) ?? group.now ?? '';
    final pending = ref.read(portalPendingProvider)[group.name] != null;
    final bypassed =
        state.containsKey(group.name) ||
        (_isBuiltinOutbound(selected) && !pending);
    if (bypassed) {
      activate(ref, group);
    } else {
      deactivate(ref, group);
    }
  }

  /// A single tap: bring the filter into the portal, undoing a bypass. A filter already
  /// on is left as it is — the tap never switches it off.
  void activate(WidgetRef ref, Group group) {
    // Use the same resolved selection as the list power action and its display.
    // The raw core snapshot can lag behind a saved DIRECT choice.
    final selected =
        ref.read(selectedProxyNameProvider(group.name)) ?? group.now ?? '';
    String? effective;
    if (state.containsKey(group.name)) {
      // The remembered server, unless it is gone or built-in: then the same rule as a fresh
      // default-DIRECT tap applies, so a dead tap never strands the filter in a bad state.
      final restore = state[group.name];
      effective = _usableIn(restore, group)
          ? restore
          : _priorOrFallbackFor(ref, group);
    } else if (_isBuiltinOutbound(selected)) {
      effective = _priorOrFallbackFor(ref, group);
    }
    // The bypass ends either way: the tap brings the filter back into the portal.
    state = {...state}..remove(group.name);
    if (effective == null) return;
    commonPrint.log('bypass activate: ${group.name} effective=$effective');
    // The optimistic pick and the engine's selectedMap carry the highlight and the route; the
    // tile activation is NOT an explicit pick, so the fallback (or the restored server) must
    // never overwrite the last server the owner chose by hand.
    ref.read(portalPendingProvider.notifier).pick(group.name, effective);
    final action = ref.read(proxiesActionProvider.notifier);
    if (ref.read(runTimeProvider) == null) {
      action.storeSelection(groupName: group.name, proxyName: effective);
      return;
    }
    action.changeProxy(groupName: group.name, proxyName: effective);
  }

  /// A long press: take the filter out of the portal (DIRECT). A filter already off is
  /// left as it is — the press never switches it back on.
  void deactivate(WidgetRef ref, Group group) {
    if (state.containsKey(group.name)) return;
    // Bypass routes to the engine's own built-in, whatever the panel calls it.
    final target =
        group.all
            .where((proxy) => _isBuiltinOutbound(proxy.name))
            .map((proxy) => proxy.name)
            .firstOrNull ??
        'DIRECT';
    // A prior optimistic activation no longer owns this filter once the user
    // chooses DIRECT. Leaving it pending makes the next screen read OFF as ON.
    ref.read(portalPendingProvider.notifier).clear(group.name);
    state = {...state, group.name: group.now};
    commonPrint.log(
      'bypass deactivate: ${group.name} now=${group.now} target=$target',
    );
    final action = ref.read(proxiesActionProvider.notifier);
    if (ref.read(runTimeProvider) == null) {
      action.storeSelection(groupName: group.name, proxyName: target);
      return;
    }
    action.changeProxy(groupName: group.name, proxyName: target);
  }
}

final portalBypassProvider =
    NotifierProvider<PortalBypassNotifier, Map<String, String?>>(
      PortalBypassNotifier.new,
    );

/// How the filter chips are drawn. Default 1 is 'icon + name'.
///
/// The choice is stored with the rest of the settings, not held in memory: a view the owner
/// picked must survive a restart, otherwise every launch quietly answers a question he has
/// already answered.
class PortalDisplayNotifier extends Notifier<int> {
  @override
  int build() =>
      ref.watch(appSettingProvider.select((s) => s.portalDisplay.clamp(0, 2)));

  void cycle() {
    final next = (state + 1) % 3;
    ref
        .read(appSettingProvider.notifier)
        .update((settings) => settings.copyWith(portalDisplay: next));
  }
}

final portalDisplayProvider = NotifierProvider<PortalDisplayNotifier, int>(
  PortalDisplayNotifier.new,
);

/// The strip's visual filter focus: the last chip or card the owner tapped.
///
/// Purely visual — it frames the matching visible corner card even when its
/// traffic is idle, switches the card's rate to the split ↑/↓ form and takes
/// the group icon out of the portal centre. It never moves the route or the
/// server-list selection: that stays [portalGroupProvider]'s job. Tapping
/// blank space clears only this.
class PortalFilterFocusNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void select(String name) => state = name;

  void clear() => state = null;
}

final portalFilterFocusProvider =
    NotifierProvider<PortalFilterFocusNotifier, String?>(
      PortalFilterFocusNotifier.new,
    );

/// Card taps request strip movement separately from visual focus so tapping
/// the same focused card again can still reveal its chip after a manual drag.
class PortalCardChipScrollNotifier extends Notifier<(String, int)?> {
  @override
  (String, int)? build() => null;

  void request(String name) => state = (name, (state?.$2 ?? 0) + 1);
}

final portalCardChipScrollProvider =
    NotifierProvider<PortalCardChipScrollNotifier, (String, int)?>(
      PortalCardChipScrollNotifier.new,
    );

/// Tap regions that belong to the filter-focus interaction: the strip, the
/// corner filter cards and the card detail panel.
///
/// Taps on any of them are interactive, not blank, so the strip's
/// outside-tap handler must not clear the visual focus there. A shared group
/// makes the three regions behave as one surface for [TapRegion], without
/// touching the gesture arena or swallowing the tap's own action.
const String portalFilterFocusTapGroup = 'portal-filter-focus-region';

/// What is actually crossing the wire right now: how many connections are open, and how
/// fast the wire moves, taken from the engine's own answers. Nothing here is inferred or
/// animated for show.
typedef PortalLive = ({int connections, int down, int up});

/// The rate comes from the traffic sample, not from the connection list.
///
/// The engine's connection snapshot carries cumulative totals per connection and no rate at
/// all — `downloadSpeed`/`uploadSpeed` on a tracked connection are read here and written
/// nowhere in the app, so summing them answered a hard zero however fast the wire moved.
/// The engine does report a rate, once a second, in the traffic sample the speed widgets
/// already draw from; that is the same number the tray title shows, so the portal and the
/// cards now agree instead of one of them standing still.
final portalLiveProvider = Provider<PortalLive>((ref) {
  final connections = ref.watch(
    requestsProvider.select((state) => state.length),
  );
  final sample = ref.watch(
    trafficsProvider.select((state) => state.list.safeLast(const Traffic())),
  );
  return (
    connections: connections,
    down: sample.down.round(),
    up: sample.up.round(),
  );
});

/// The engine's built-in outbounds sometimes arrive decorated ('DIRECT 🇷🇺',
/// 'Direct '), so the check is on the leading word, not on an exact match.
bool _isBuiltinOutbound(String name) => isBuiltinOutboundName(name);

/// The server a default-DIRECT tile moves onto when it is tapped.
///
/// A valid prior explicit pick wins; otherwise the filter's saved fallback (assigned when the
/// configuration first loaded) is used; when a refresh dropped both, the fallback is recomputed
/// from the filter's current members. The fallback is a separate slot, never the pick itself.
String? _priorOrFallbackFor(WidgetRef ref, Group group) {
  final profileId = ref.read(currentProfileIdProvider);
  final settings = ref.read(appSettingProvider);
  final explicit = portalRulePickFor(settings, profileId, group.name);
  if (_usableIn(explicit, group)) return explicit;
  final fallback = portalRuleFallbackFor(settings, profileId, group.name);
  if (_usableIn(fallback, group)) return fallback;
  return portalFallbackFor(group);
}

/// A name is usable when it is real, not a built-in, and still a member of this filter's list.
bool _usableIn(String? name, Group group) {
  if (name == null || name.isEmpty || _isBuiltinOutbound(name)) return false;
  return group.all.any((member) => member.name == name);
}

/// The name of the one group the simple portal draws when no engine serves one.
const portalSimpleGroupName = portalRowsGroupName;

/// Both feeds' counts, as a provider, so a control redraws the moment one moves.
///
/// The ledger itself is a plain [PortalFeeds] on purpose: the fetch path (a model, no widget,
/// no container) has to be able to count an attempt, and a failed download must be counted
/// whether or not the dashboard is open.
class PortalFeedsNotifier extends Notifier<Map<PortalFeed, FeedStrikes>> {
  @override
  Map<PortalFeed, FeedStrikes> build() {
    void onChange() => state = portalFeeds.snapshot;
    portalFeeds.addListener(onChange);
    ref.onDispose(() => portalFeeds.removeListener(onChange));
    return portalFeeds.snapshot;
  }
}

final portalFeedsProvider =
    NotifierProvider<PortalFeedsNotifier, Map<PortalFeed, FeedStrikes>>(
      PortalFeedsNotifier.new,
    );

/// One mode's answer, as the controls read it.
typedef ModeAvailability = ({
  bool available,
  FeedStrikes strikes,
  String reason,
});

/// The two refusals a subscription itself can carry. They travel as codes, not as sentences:
/// the provider has no `context`, and a sentence would then be frozen in one language.
const _noRulesCode = 'portal-no-rules';
const _noNodesCode = 'portal-no-nodes';
const _formatPendingCode = 'portal-format-pending';
const _networkSubscriptionNeededCode = 'portal-network-subscription-required';

/// Read the saved document belonging to this mode's chosen subscription, not the active
/// mode's profile. Until a slot is assigned, it cannot borrow the previous core's file.
final selectedModeHealthProvider = FutureProvider.autoDispose
    .family<FormatHealth, Mode>((ref, mode) async {
      final slots = ref.watch(portalProfileSlotsProvider);
      final profileId = mode == Mode.rule
          ? slots.networkProfileId
          : mode == Mode.global
          ? slots.simpleProfileId
          : null;
      if (profileId == null) {
        return const FormatHealth(0, FormatProblem.missing);
      }
      if (mode == Mode.global && slots.simpleProfileFormat == null) {
        return const FormatHealth(0, FormatProblem.unsupported);
      }
      final profile = ref.watch(
        profilesProvider.select((profiles) => profiles.getProfile(profileId)),
      );
      if (profile == null) return const FormatHealth(0, FormatProblem.missing);
      if (mode == Mode.global &&
          slots.simpleProfileFormat == SimplePortalFormat.xray) {
        // The selected Simple variant's own saved document, never the primary one:
        // a chosen secondary that is absent or corrupt must not read as usable.
        final variant = profile.simpleVariantFor(slots.simpleProfileVariantId);
        if (variant != null) {
          return xrayHealth(await profile.readVariantFormat(variant));
        }
        return profile.subscriptionVariants.isEmpty
            ? xrayHealth(await profile.readXrayFormat())
            : const FormatHealth(0, FormatProblem.missing);
      }
      final health = await readSubscriptionHealth(profile);
      if (mode == Mode.global &&
          slots.simpleProfileFormat != SimplePortalFormat.xray) {
        final chosenId = slots.simpleProfileVariantId;
        if (chosenId != null) {
          final matching = profile.subscriptionVariants.where(
            (variant) =>
                variant.id == chosenId &&
                variant.format == slots.simpleProfileFormat,
          );
          if (matching.isEmpty) {
            return const FormatHealth(0, FormatProblem.missing);
          }
          return wireGuardHealth(
            await profile.readVariantFormat(matching.first),
          );
        }
        // Legacy WG/AWG runs from the main profile. A discovered variant must not
        // silently borrow that file when its explicit selection disappears.
        if (profile.subscriptionVariants.any(
          (variant) => variant.format != SimplePortalFormat.xray,
        )) {
          return const FormatHealth(0, FormatProblem.missing);
        }
        final file = File(await appPath.getProfilePath(profile.id.toString()));
        return wireGuardHealth(
          await file.exists() ? await file.readAsString() : null,
        );
      }
      return mode == Mode.rule ? health.mihomo : health.xray;
    });

String _selectedFormatReason(FormatHealth? health, {required bool simple}) {
  if (health == null) return _formatPendingCode;
  if (health.usable) return '';
  return switch (health.problem) {
    FormatProblem.noRules => _noRulesCode,
    FormatProblem.noNodes ||
    FormatProblem.missing => simple ? _noNodesCode : _noRulesCode,
    FormatProblem.unsupported => 'portal-format-unsupported',
    _ => 'portal-format-invalid',
  };
}

/// A mode is available only when its own selected subscription has a usable document.
/// An old file or node cache cannot stand in for an empty independent slot.
final portalAvailabilityProvider =
    Provider<({ModeAvailability engine, ModeAvailability xray})>((ref) {
      final slots = ref.watch(portalProfileSlotsProvider);
      final networkHealth = slots.networkProfileId == null
          ? null
          : ref.watch(selectedModeHealthProvider(Mode.rule)).value;
      final simpleHealth =
          slots.simpleProfileId == null || slots.simpleProfileFormat == null
          ? null
          : ref.watch(selectedModeHealthProvider(Mode.global)).value;
      return (
        engine: (
          available:
              slots.networkProfileId != null && networkHealth?.usable == true,
          strikes: const FeedStrikes(),
          reason: slots.networkProfileId == null
              ? _networkSubscriptionNeededCode
              : _selectedFormatReason(networkHealth, simple: false),
        ),
        xray: (
          available:
              slots.simpleProfileId != null &&
              slots.simpleProfileFormat != null &&
              simpleHealth?.usable == true,
          strikes: const FeedStrikes(),
          reason: _selectedFormatReason(simpleHealth, simple: true),
        ),
      );
    });

/// A refusal's reason, with the count in the reader's own language.
///
/// The count is the fact the owner can act on ("it failed three times"), and the detail is
/// the last failure's own words (`http 502`), which is what a support question needs.
/// A refusal in the reader's language: the provider speaks in codes, the screen in words.
String _reasonText(AppLocalizations l10n, String reason) => switch (reason) {
  _noRulesCode => l10n.portalNoRules,
  _networkSubscriptionNeededCode => l10n.networkSubscriptionNeeded,
  _noNodesCode => l10n.portalNoNodes,
  _formatPendingCode => l10n.loading,
  'portal-format-unsupported' => l10n.subscriptionFormatUnsupported,
  'portal-format-invalid' => l10n.subscriptionFormatInvalid,
  _ => reason,
};

String _availabilityReason(
  AppLocalizations l10n,
  ModeAvailability availability,
) {
  final strikes = availability.strikes;
  if (!strikes.blocked) return _reasonText(l10n, availability.reason);
  // A download that failed is a network fact, not a broken file. The owner is told what
  // happened, that the portal keeps working on the file it has, and when the next attempt
  // comes — instead of a count of failures that reads like damage.
  final next = (strikes.at ?? DateTime.now()).add(
    updateBackoffAfter(strikes.failures),
  );
  return updateFailureNote(
    failures: strikes.failures,
    nextAttempt: next,
    l: l10n,
    reason: availability.reason.isEmpty ? strikes.reason : availability.reason,
  );
}

/// The rows this mode draws, from the owner that answers or from the mode's own source.
///
/// The two modes read one subscription in two formats, and each mode reads only its own:
///
/// * the simple portal's `live` answer is the child's servers, and only while the child holds
///   the tunnel; its fallback is the same servers read from the profile, named `servers`;
/// * the network mode's `live` answer is the engine's groups, and only while the engine holds
///   the tunnel; with the portal closed it falls back to the engine's last own answer for this
///   profile and then the profile's engine-format `proxies:`.
///
/// A group held from the other mode is dropped before it is drawn, and a `live` group whose
/// owner is not this mode's is not an answer.
PortalShown _portalShown(
  WidgetRef ref, {
  required bool simple,
  required List<Group> groups,
  required String? groupName,
  OwnedGroup? heldEngine,
  OwnedGroup? heldChild,
  void Function(OwnedGroup)? remember,
}) {
  final status = ref.watch(portalStatusProvider);
  final profileKey = '${ref.watch(currentProfileIdProvider) ?? ''}';
  final mode = simple ? RowsOwner.child : RowsOwner.engine;
  final answer = simple ? ref.watch(xrayServersProvider) : null;
  final servers = answer != null && !answer.isLoading
      ? answer.value ?? const <XrayServerConfig>[]
      : const <XrayServerConfig>[];
  // WireGuard also runs on the engine, but its document is the selected
  // Simple variant. A Network group/cache is not a fallback for that file.
  final wireGuard = !simple && ref.watch(selectedWireGuardProvider);
  final cachedRows = simple || wireGuard
      ? const <PortalRow>[]
      : (ref.watch(portalEngineRowsProvider)['$profileKey:$groupName'] ??
            const <PortalRow>[]);
  final savedRows = simple || wireGuard
      ? const <PortalRow>[]
      : (ref.watch(portalSavedRowsProvider)['$profileKey:$groupName'] ??
            const <PortalRow>[]);
  final hidden = simple || wireGuard
      ? const <String>{}
      : ref.watch(portalFiltersProvider).hidden;
  // The unscoped boot cache represents the first group, which may be off.
  // Wait for the named projection instead of flashing its rows on restart.
  if (hidden.isNotEmpty && groupName == null) {
    return (group: null, source: 'none', owner: mode);
  }
  final profile = simple ? null : ref.watch(profilePortalRowsProvider);
  final profileRows =
      (wireGuard || hidden.isNotEmpty) && profile?.isLoading == true
      ? const <PortalRow>[]
      : profile?.value ?? const <PortalRow>[];
  // Each mode reads its own cache and no other: the child's remembered servers for the simple
  // portal, the engine's remembered groups for the network mode.
  final childCacheRows = simple
      ? (ref.watch(portalChildRowsProvider)[portalChildRowsKey(
              ref.watch(currentProfileIdProvider),
              ref.watch(portalProfileSlotsProvider),
            )] ??
            const <PortalRow>[])
      : const <PortalRow>[];
  // Whose rows are on offer: only a core that is reading the tunnel now answers for itself.
  // A live answer is the named group and nothing else. Substituting another group here is how
  // a pick went to the wrong filter: the chip said one name while the rows belonged to
  // another, and the tap carried that other name to the engine.
  final engineLive =
      !simple && status.active && status.owner == PortalOwner.mihomo
      ? (groupName == null
            ? groups.firstOrNull
            : groups.where((g) => g.name == groupName).firstOrNull)
      : null;
  final childLive =
      simple &&
          status.active &&
          status.owner == PortalOwner.xray &&
          servers.isNotEmpty
      ? portalGroupOfServers(servers)
      : null;
  final live = engineLive != null
      ? (group: engineLive, owner: RowsOwner.engine)
      : childLive != null
      ? (group: childLive, owner: RowsOwner.child)
      : null;
  final shown = portalShownRows(
    mode: mode,
    live: live,
    held: simple
        ? heldChild
        : !wireGuard && heldEngine?.group.name == groupName
        ? heldEngine
        : null,
    fallbacks: simple
        ? [
            (
              'childcache',
              portalGroupOfRows(childCacheRows).all.isEmpty
                  ? null
                  : portalGroupOfRows(childCacheRows),
            ),
            (
              'servers',
              portalFallbackGroup(
                simple: true,
                servers: servers,
                engineRows: const [],
              ),
            ),
          ]
        : [
            // The subscription is the answer until the engine itself speaks: a closed
            // portal has no groups, and the cached rows may belong to the other core or to
            // an older profile. Only when the document has nothing to show does the last
            // engine answer stand in — never before it.
            // Only a file that really is a mihomo config may feed the network list. An Xray
            // subscription sitting in the same profile is a different document entirely, and
            // reading it here is how the wrong config reached the wrong mode.
            // The selected filter's own members from the engine's last answer: the flat
            // `proxies:` file is the main group only, and a filter chosen while the portal is
            // closed must show its own servers, not the main group's.
            (
              'cache',
              portalFallbackGroup(
                simple: false,
                servers: const [],
                engineRows: cachedRows,
              ),
            ),
            (
              'profile',
              portalFallbackGroup(
                simple: false,
                servers: const [],
                engineRows: profileRows,
              ),
            ),
            (
              'saved',
              portalFallbackGroup(
                simple: false,
                servers: const [],
                engineRows: savedRows,
              ),
            ),
          ],
    remember: remember,
  );
  if (hidden.isNotEmpty && shown.group != null) {
    return (
      group: portalVisibleMembers(shown.group!, hidden),
      source: shown.source,
      owner: shown.owner,
    );
  }
  final items = shown.group?.all ?? const <Proxy>[];
  final mark = '${mode.name}|${shown.source}|${items.length}';
  if (mark != _portalListMark) {
    _portalListMark = mark;
    final names = items.take(10).map((item) => item.name).join(' | ');
    commonPrint.log(
      'portal list: mode=${simple ? 'global' : 'rule'} owner=${status.owner?.name} '
      'source=${shown.source} rows=${items.length} names=$names',
    );
  }
  return shown;
}

String _portalListMark = '';

/// What the subscription's engine-format file actually answered.
///
/// Three states, because a corrupt file and an absent one are different problems: the first
/// is a download the owner can fix by updating the profile, the second is a panel that does
/// not serve this format at all. Collapsing both into `false` — which a blanket `catch (_)`
/// did — hid the first behind the second.
enum EngineFormatStatus {
  /// The file reads and carries a config.
  ok,

  /// The file is there but could not be read: a corrupt or half-written download.
  parseFailed,

  /// No such file, or nothing in it: this panel does not serve the engine's format.
  empty,
}

/// What the check found, and why it is not usable when it is not.
typedef EngineFormatCheck = ({EngineFormatStatus status, String reason});

/// The first thing that makes [document] unusable as the rules list, or null.
///
/// The size of the file says nothing about its shape: a 200-byte error page downloaded in
/// place of the config is larger than 32 bytes and reads as "ok" to a length check, and the
/// switch then opens a portal with no rules in it. The minimum shape is a proxy source
/// (`proxies` or `proxy-providers`) and a rules key; anything else is a file this mode
/// cannot use, and the reason names which half is missing.
String? engineFormatProblem(Object? document) {
  if (document is! Map) return 'the file is not a mapping';
  final proxies = document['proxies'];
  final providers = document['proxy-providers'];
  final hasProxies = proxies is List && proxies.isNotEmpty;
  final hasProviders = providers is Map && providers.isNotEmpty;
  if (!hasProxies && !hasProviders) {
    return 'no proxies or proxy-providers';
  }
  final rules = document['rules'];
  final subRules = document['sub-rules'];
  if (rules is! List && subRules is! List) return 'no rules';
  return null;
}

/// Whether the current subscription carries a config the rules mode can use.
///
/// The "Сеть порталов" switch is meaningless without one: rules live in that YAML, and a
/// subscription the panel only serves for Xray has nothing to route. Unknown counts as
/// available so the switch does not flicker off while the file is being checked.
final engineFormatStatusProvider = FutureProvider.autoDispose<EngineFormatCheck>((
  ref,
) async {
  final profile = ref.watch(currentProfileProvider);
  if (profile == null) {
    return (status: EngineFormatStatus.empty, reason: 'no profile is selected');
  }
  try {
    final file = await profile.file;
    if (!await file.exists()) {
      return (status: EngineFormatStatus.empty, reason: 'the file is missing');
    }
    final text = await file.readAsString();
    if (text.trim().isEmpty) {
      return (status: EngineFormatStatus.empty, reason: 'the file is empty');
    }
    // Parsed, not measured: a downloaded error page has a size and no config.
    final problem = engineFormatProblem(loadYaml(text));
    if (problem != null) {
      commonPrint.log(
        'engine format is not a config: $problem',
        logLevel: LogLevel.warning,
      );
      return (status: EngineFormatStatus.parseFailed, reason: problem);
    }
    return (status: EngineFormatStatus.ok, reason: '');
  } catch (error) {
    // The reason goes to the log that already carries the core's own faults: a corrupt
    // subscription is a fact about the download, and it must not read as "no rules here".
    final reason = compactError(error);
    commonPrint.log(
      'engine format read failed: $reason',
      logLevel: LogLevel.warning,
    );
    return (status: EngineFormatStatus.parseFailed, reason: reason);
  }
});

/// Puts the portal into the simple mode.
///
/// Only the mode moves here: in this mode the tunnel is the Xray child's, made by the
/// service when the portal starts, and there is no engine config to build and no proxy of
/// the engine's to point anywhere. The child itself is started by the run that follows, on
/// the node this list shows, and only reports success once it has acknowledged the tunnel.
///
/// The answer is the mode's own: a mode that is not offered, or a take-over the owner
/// declined, comes back as a cancellation the transaction can report instead of a step it
/// assumes happened.
Future<PortalCoreResult> _enterSimplePortal(WidgetRef ref) async {
  return ref.read(setupActionProvider.notifier).pickMode(Mode.global);
}

/// The mode selector's label size at the default text scale.
const double _modeLabelSize = 14;

/// Each label line needs room beside both rounded ends of its segment.
/// The 44dp minimum pill height gives a 22dp cap radius; half that radius
/// keeps the top line away from the curved edge without multiplying text width.
const double _modeCellTextInset = 11;

/// The owner's extra space above the measured two-line text and rounded ends.
/// The row's hard ceiling still wins on narrow screens without moving actions.
const double _modeSelectorComfort = 1.25;

/// The segmented control's own horizontal padding, four logical pixels a side.
const double _modeSelectorPadding = 8;

/// The gap between the selector and the globe that follows it.
const double _modeActionGap = 4;

/// The widest of [labels] at [size], as the segmented control draws them: the
/// emphasized subheadline under the owner's text scaler, measured over two
/// lines so a wrapped label reports its widest line, not the sum of both.
double _widestModeLabel(
  BuildContext context,
  List<String> labels,
  double size,
) {
  final style = AppTextStyle.subheadline
      .of(context, emphasized: true)
      .apply(fontSizeFactor: size / AppTextStyle.subheadline.size);
  final direction = Directionality.of(context);
  final textScaler = MediaQuery.textScalerOf(context);
  var widest = 0.0;
  for (final label in labels) {
    final painter = TextPainter(
      text: TextSpan(text: label, style: style),
      textDirection: direction,
      textScaler: textScaler,
      maxLines: 2,
      textAlign: TextAlign.center,
    )..layout();
    if (painter.maxIntrinsicWidth > widest) {
      widest = painter.maxIntrinsicWidth;
    }
    painter.dispose();
  }
  return widest;
}

/// The width and type size the mode selector takes for [labels].
///
/// Each of the two segments needs its wider rendered line plus clear space on
/// both sides; add the control's own padding once. The action buttons remain
/// at the right edge, so a narrow phone caps the width. The normal font stays
/// intact; only oversized accessibility text may need to fit that hard cap.
({double width, double labelSize}) _measureModeSelector(
  BuildContext context, {
  required List<String> labels,
  required double rowWidth,
  required int actions,
}) {
  double widthFor(double size) =>
      (_widestModeLabel(context, labels, size) * 2 +
          _modeSelectorPadding +
          4 * _modeCellTextInset) *
      _modeSelectorComfort;

  const labelSize = _modeLabelSize;
  final width = widthFor(labelSize);
  final available =
      rowWidth - actions * kMinInteractiveDimension - _modeActionGap;
  if (available.isFinite && width > available && available > 0) {
    // When the glyphs themselves still fit, keep the normal type and give
    // them the entire available share rather than shrinking their letters.
    // Only an oversized text scale that exceeds even that share can shrink.
    final normalContent =
        _widestModeLabel(context, labels, labelSize) * 2 + _modeSelectorPadding;
    if (normalContent <= available) {
      return (width: available, labelSize: labelSize);
    }
    // Width is linear in the type size at a fixed text scale: solve for the
    // point size that keeps rounded-cap clearance under the row's hard cap.
    final perPoint = _widestModeLabel(context, labels, 1) * 2;
    final fitted = available > 0 && perPoint > 0
        ? (available - _modeSelectorPadding - 4 * _modeCellTextInset) / perPoint
        : 1.0;
    final shrunk = fitted.clamp(1.0, _modeLabelSize).toDouble();
    var shrunkWidth = widthFor(shrunk);
    if (shrunkWidth > available) shrunkWidth = available;
    return (width: shrunkWidth, labelSize: shrunk);
  }
  return (width: width, labelSize: labelSize);
}

/// A manual request for the simple portal's intro: the Settings tutorial item
/// in the simple mode, and any future replay entry. Bumped instead of flagged
/// so two requests in a row still open it. The mode switch listens and shows
/// the intro over the dashboard — the one place its targets live.
final simpleIntroRequests = ValueNotifier<int>(0);

/// Target segment currently waiting for the old core to stop and the new one to start.
final portalModeSwitchTarget = ValueNotifier<Mode?>(null);

/// Mode control with the two list controls beside it: sorting and the delay test.
class PortalModeSwitch extends ConsumerStatefulWidget {
  const PortalModeSwitch({super.key});

  @override
  ConsumerState<PortalModeSwitch> createState() => _PortalModeSwitchState();
}

class _PortalModeSwitchState extends ConsumerState<PortalModeSwitch>
    with PortalVisualGateAware<PortalModeSwitch> {
  final GlobalKey _autoIntroKey = GlobalKey();
  OverlayEntry? _simpleIntroEntry;
  OverlayEntry? _autoEditorEntry;
  PortalOverlayPauseToken? _simpleIntroPause;
  PortalOverlayPauseToken? _autoEditorPause;
  final GlobalKey<AutoExclusionTutorialState> _autoEditorKey = GlobalKey();
  LocalHistoryEntry? _editorHistory;
  bool _closingEditor = false;
  AutoExclusionEditorNotifier? _editorController;
  bool _introQueued = false;
  bool _introDismissedInSession = false;
  bool _pendingSimpleIntroRequest = false;

  @override
  void initState() {
    super.initState();
    _seenProfileId = ref.read(currentProfileIdProvider);
    simpleIntroRequests.addListener(_onSimpleIntroRequest);
  }

  /// A replay request arrived from a page the owner left for the dashboard
  /// (Settings → Tutorial): show after the frame so the mode switch is laid
  /// out and measurable.
  void _onSimpleIntroRequest() {
    if (!mounted) return;
    if (!portalGateOpen) {
      _pendingSimpleIntroRequest = true;
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && portalGateOpen) _maybeShowSimpleIntro(force: true);
    });
  }

  Rect? _introRect(GlobalKey key) {
    final box = key.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  void _dismissSimpleIntro({bool markSeen = true}) {
    final entry = _simpleIntroEntry;
    _simpleIntroEntry = null;
    final pause = _simpleIntroPause;
    _simpleIntroPause = null;
    pause?.release();
    if (entry?.mounted ?? false) entry!.remove();
    entry?.dispose();
    if (!markSeen || !mounted || _introDismissedInSession) return;
    _introDismissedInSession = true;
    ref
        .read(appSettingProvider.notifier)
        .update((settings) => settings.copyWith(portalSimpleIntroSeen: true));
  }

  void _maybeShowSimpleIntro({bool force = false}) {
    _introQueued = false;
    if (!mounted || !portalGateOpen || tourIsShowing) return;
    // The tour temporarily selects Simple to teach the network switch. Its
    // separate Simple intro must not open over that first lesson.
    // TV has neither the general touch tour nor the Simple-mode touch intro.
    // Keep this guard here as well as at the automatic entry: a replay request
    // must not open it on a television either.
    if (!mounted || system.isTV || _simpleIntroEntry != null) {
      return;
    }
    if (!force && _introDismissedInSession) return;
    final settings = ref.read(appSettingProvider);
    final mode = ref.read(patchClashConfigProvider).mode;
    final availability = ref.read(portalAvailabilityProvider);
    final slots = ref.read(portalProfileSlotsProvider);
    if ((!force && settings.portalSimpleIntroSeen) ||
        mode != Mode.global ||
        slots.simpleProfileFormat != SimplePortalFormat.xray ||
        !availability.xray.available ||
        tourScrollLocked.value ||
        portalModeSwitching.value) {
      return;
    }
    final lightning = _introRect(tutorialKeys[TutorialTarget.autoPing]!);
    final auto = _introRect(_autoIntroKey);
    if (lightning == null || auto == null) return;
    final overlay = Overlay.of(context, rootOverlay: true);
    final pause = PortalOverlayPause.instance.acquire();
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => PortalOverlayPauseBoundary(
        token: pause,
        child: SimpleModeIntro(
          body: context.appLocalizations.portalSimpleIntro,
          lightningRect:
              _introRect(tutorialKeys[TutorialTarget.autoPing]!) ?? lightning,
          autoRect: _introRect(_autoIntroKey) ?? auto,
          // The dashboard is one scrollable page; the intro re-measures on
          // every scroll so its markers stay on the real controls.
          scrollListenable: Scrollable.maybeOf(context)?.position,
          onScrollChanged: () {
            if (entry.mounted) entry.markNeedsBuild();
          },
          onClose: _dismissSimpleIntro,
        ),
      ),
    );
    _simpleIntroPause = pause;
    _simpleIntroEntry = entry;
    overlay.insert(entry);
  }

  void _closeAutoEditor({required bool save}) {
    final entry = _autoEditorEntry;
    _autoEditorEntry = null;
    final pause = _autoEditorPause;
    _autoEditorPause = null;
    pause?.release();
    _closingEditor = true;
    _editorHistory?.remove();
    _editorHistory = null;
    _closingEditor = false;
    if (save) {
      _editorController?.save();
      final servers =
          ref.read(xrayServersProvider).value ?? const <XrayServerConfig>[];
      unawaited(_syncXrayShadeCatalog(ref.read, servers: servers));
    } else {
      _editorController?.discard();
    }
    _editorController = null;
    if (entry?.mounted ?? false) entry!.remove();
    entry?.dispose();
  }

  void _addEditorHistory() {
    final route = ModalRoute.of(context);
    if (route == null) return;
    late final LocalHistoryEntry history;
    history = LocalHistoryEntry(
      onRemove: () {
        if (identical(_editorHistory, history)) _editorHistory = null;
        if (_closingEditor || !mounted || _autoEditorEntry == null) return;
        // Navigator is locked while removing local history during Back. Ask
        // only after that pop frame has finished.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || _autoEditorEntry == null) return;
          final editor = _autoEditorKey.currentState;
          if (editor == null) return;
          unawaited(
            editor.confirmExit().then((closed) {
              if (!closed && mounted && _autoEditorEntry != null) {
                _addEditorHistory();
              }
            }),
          );
        });
      },
    );
    _editorHistory = history;
    route.addLocalHistoryEntry(history);
  }

  void _openAutoEditor() {
    if (_autoEditorEntry != null || !mounted) return;
    final servers =
        ref.read(xrayServersProvider).value ?? const <XrayServerConfig>[];
    _editorController = ref.read(autoExclusionEditorProvider.notifier);
    _editorController!.open(servers);
    final overlay = Overlay.of(context, rootOverlay: true);
    final pause = PortalOverlayPause.instance.acquire();
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => PortalOverlayPauseBoundary(
        token: pause,
        child: AutoExclusionTutorial(
          key: _autoEditorKey,
          hint: context.appLocalizations.portalAutoExcludeHint,
          anchorKey: portalPlanCardKey,
          serverListKey: tutorialKeys[TutorialTarget.autoPingColumn],
          okLabel: context.appLocalizations.portalAutoExcludeOk,
          onSave: () => _closeAutoEditor(save: true),
          onDiscard: () => _closeAutoEditor(save: false),
        ),
      ),
    );
    _autoEditorPause = pause;
    _autoEditorEntry = entry;
    overlay.insert(entry);
    _addEditorHistory();
  }

  @override
  void dispose() {
    simpleIntroRequests.removeListener(_onSimpleIntroRequest);
    _dismissSimpleIntro(markSeen: false);
    // The provider container may already be unmounted here; only detach the
    // visual entry. The next editor open resets its working copy.
    final editor = _autoEditorEntry;
    _autoEditorEntry = null;
    final editorPause = _autoEditorPause;
    _autoEditorPause = null;
    editorPause?.release();
    _closingEditor = true;
    _editorHistory?.remove();
    _editorHistory = null;
    if (editor?.mounted ?? false) editor!.remove();
    editor?.dispose();
    _editorController = null;
    super.dispose();
  }

  /// The last engine group this control drew, kept across a switch.
  ///
  /// A state field, not a provider: the list is rebuilt many times a frame and the memory has
  /// to outlive the rebuild without writing a provider during it. It is per owner — the
  /// engine's last group is not a row of the simple portal, and the child's is not a row of
  /// the network mode.
  OwnedGroup? _heldEngine;

  OwnedGroup? _heldChild;
  String? _heldVariant;

  int? _seenProfileId;

  @override
  void onPortalVisualResumed() {
    if (!mounted) return;
    if (_pendingSimpleIntroRequest) {
      _pendingSimpleIntroRequest = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && portalGateOpen) _maybeShowSimpleIntro(force: true);
      });
    }
    final profile = ref.read(currentProfileIdProvider);
    if (profile == _seenProfileId) return;
    _seenProfileId = profile;
    setState(() {
      _heldEngine = null;
      _heldChild = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(currentProfileIdProvider, (previous, next) {
      if (!portalGateOpen) return;
      if (previous == next) return;
      _seenProfileId = next;
      _heldEngine = null;
      _heldChild = null;
    });
    final theme = Theme.of(context);
    final mode = ref.watch(patchClashConfigProvider.select((s) => s.mode));
    final modes = ref.watch(availableModesProvider);
    final groups = ref.watch(portalDashboardGroupsProvider);
    final groupName = ref.watch(portalActiveGroupProvider);
    final simple = mode == Mode.global;
    final network = mode == Mode.rule;
    final childFormat =
        simple &&
        ref.watch(portalProfileSlotsProvider).simpleProfileFormat ==
            SimplePortalFormat.xray;
    // The owner that answers now wins; until it does, this mode's own rows do.
    final variant = ref
        .watch(portalProfileSlotsProvider)
        .simpleProfileVariantId;
    final shown = _portalShown(
      ref,
      simple: childFormat,
      groups: groups,
      groupName: groupName,
      heldEngine: _heldEngine,
      heldChild: _heldVariant == variant ? _heldChild : null,
      remember: (value) {
        if (value.owner == RowsOwner.engine) {
          _heldEngine = mode == Mode.rule ? value : null;
        } else {
          _heldVariant = variant;
          _heldChild = value;
        }
      },
    );
    final group = shown.group;
    final space = PortalSpaceScope.of(context);
    final autoPing = ref.watch(autoPingProvider);
    // Both modes answer through one provider: what is on disk, and how many times in a row
    // this run has failed to fetch it. Each control speaks only for its own mode, and the
    // stricter answer wins.
    final availability = ref.watch(portalAvailabilityProvider);
    final engineAvailable = availability.engine.available;
    final xrayAvailable = availability.xray.available;
    final engineReason = engineAvailable
        ? ''
        : availability.engine.reason == _networkSubscriptionNeededCode
        ? context.appLocalizations.networkSubscriptionNeeded
        : context.appLocalizations.engineFormatUnusable(
            _availabilityReason(context.appLocalizations, availability.engine),
          );
    final xrayReason = xrayAvailable
        ? ''
        : context.appLocalizations.portalModeUnavailable(
            _availabilityReason(context.appLocalizations, availability.xray),
          );
    // Both dark is its own sentence: it names both reasons once, instead of leaving the
    // owner to work out why neither side of the switch moves.
    final bothUnavailable = !engineAvailable && !xrayAvailable;
    final shownReason = bothUnavailable
        ? context.appLocalizations.portalModesUnavailable(
            [
              availability.engine.reason,
              availability.xray.reason,
            ].where((reason) => reason.isNotEmpty).join(' · '),
          )
        : (simple ? engineReason : xrayReason);
    final nativeTesting = !simple && ref.watch(nativeForceCountProvider) > 0;
    final testing =
        nativeTesting ||
        (group != null &&
            ref.watch(
              delayTestingGroupsProvider.select((s) => s.contains(group.name)),
            ));
    if (modes.length < 2) return const SizedBox.shrink();
    if (simple &&
        !system.isTV &&
        !ref.watch(appSettingProvider.select((s) => s.portalSimpleIntroSeen)) &&
        !_introQueued &&
        _simpleIntroEntry == null) {
      _introQueued = true;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _maybeShowSimpleIntro(),
      );
    } else if (!simple && _simpleIntroEntry != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _dismissSimpleIntro(markSeen: false);
      });
    }
    void switchRules(bool network) {
      if (network == (mode == Mode.rule)) return;
      final slots = ref.read(portalProfileSlotsProvider);
      final missingProfile = network
          ? slots.networkProfileId == null
          : slots.simpleProfileId == null;
      if (missingProfile && !(tourSimulatesSimple.value && !network)) {
        final l10n = context.appLocalizations;
        unawaited(() async {
          final accepted = await dialogs.showMessage(
            context: context,
            message: TextSpan(text: l10n.portalModeProfileMissing),
            cancelText: l10n.portalModeProfileMissingCancel,
            confirmText: l10n.portalModeProfileMissingAssign,
          );
          if (accepted != true || !context.mounted) return;
          unawaited(
            openRootDestination(
              context,
              ref,
              PageLabel.profiles,
              (_) => const ProfilesView(),
            ),
          );
        }());
        return;
      }
      // Neither side can be entered: the control still shows the
      // current mode, and its tooltip carries both reasons.
      if (bothUnavailable) return;
      // One side alive: the direction that is not offered refuses
      // with its own reason instead of moving and snapping back.
      if (!tourSimulatesSimple.value &&
          (network ? !engineAvailable : !xrayAvailable)) {
        HapticFeedback.vibrate();
        dialogs.showNotifier(
          network ? engineReason : xrayReason,
          level: MessageLevel.warning,
        );
        return;
      }
      HapticFeedback.selectionClick();
      // During the tour the simple side may not exist: flipping
      // the mode visually is the whole lesson, and only turning
      // the network on is its action.
      if (tourSimulatesSimple.value && !network) {
        ref
            .read(patchClashConfigProvider.notifier)
            .update((state) => state.copyWith(mode: Mode.global));
        return;
      }
      TutorialBus.fire(TutorialEvent.modeChanged);
      // The portal underneath either comes up on the other core
      // or comes back exactly as it was.
      unawaited(_switchPortal(ref, toSimple: !network));
    }

    final modeActions = <Widget>[
      // Each mode's action sits against the selector: the network's
      // Portals page, or automatic server selection for the child.
      if (network) ...[
        const SizedBox(width: _modeActionGap),
        IconButton(
          key: tutorialKeys[TutorialTarget.globe],
          tooltip: context.appLocalizations.proxies,
          onPressed: () => _openPortals(context, ref, filters: false),
          onLongPress: () => _openPortals(context, ref, filters: true),
          icon: const GlyphIcon(AppGlyphs.globe, size: 20),
        ),
      ] else if (simple) ...[
        const SizedBox(width: _modeActionGap),
        SizedBox(
          key: _autoIntroKey,
          child: KeyedSubtree(
            key: const ValueKey('portal-auto-exclusions-hold'),
            child: AutoFastestButton(
              key: const ValueKey('portal-xray-auto'),
              width: 48,
              activeColor: space ? theme.colorScheme.primary : null,
              inactiveColor: space ? theme.colorScheme.onSurfaceVariant : null,
              primaryLabel: context.appLocalizations.portalAutoFastest
                  .split('\n')
                  .first,
              secondaryLabel: context.appLocalizations.portalAutoFastest
                  .split('\n')
                  .last,
              semanticLabel: context.appLocalizations.portalAutoFastest
                  .replaceAll('\n', ' '),
              enabled: ref.watch(
                appSettingProvider.select((s) => s.portalXrayAutoSelectEnabled),
              ),
              onTap: () {
                HapticFeedback.selectionClick();
                final auto = ref.read(autoPingProvider.notifier);
                final active = ref
                    .read(appSettingProvider)
                    .portalXrayAutoSelectEnabled;
                final pingWasEnabled = auto.current.enabled;
                auto.setAutoSelectEnabled(!active);
                if (!pingWasEnabled && !active) {
                  _reapplyXrayAutoPing(ref);
                }
              },
              onLongPressStart: (_) {
                HapticFeedback.heavyImpact();
                _dismissSimpleIntro();
                _openAutoEditor();
              },
            ),
          ),
        ),
      ],
    ];
    final delayActions = <Widget>[
      Builder(
        builder: (context) {
          // Turning auto-ping on is a request for the core to time its own nodes, not a
          // request for this screen to do it: the period is written into the document and
          // the core measures by itself. Nothing here raises or lowers a tunnel.

          return GestureDetector(
            key: const ValueKey('portal-test-all'),
            // A long press sets the period in both modes: the number of requests a
            // minute is a decision about the phone's battery, so it is the owner's to make.
            // In the network mode it is the engine's url-test override; in the simple
            // portal it is the child document's observatory interval (and its on/off).
            onLongPress: () {
              HapticFeedback.heavyImpact();
              if (simple) _dismissSimpleIntro();
              unawaited(_showAutoPingPeriod(context, ref));
            },
            // Long and short presses are both owned here; the button inside only paints.
            behavior: HitTestBehavior.opaque,
            child: IconButton(
              key: tutorialKeys[TutorialTarget.autoPing],
              // No tooltip: a Tooltip opens on long press by default, which swallowed the
              // gesture this button exists for — the period menu answered nothing because the
              // tooltip took the press first. The label stays for screen readers.
              tooltip: null,
              // A delay test says which servers answer, so it must not depend on the portal
              // being open: the test wakes the engine for its duration and closes it again.
              // A tap is the switch: on, the list keeps refreshing itself; off, the numbers
              // grow stale and nothing is spent in the background.
              onPressed: () {
                HapticFeedback.mediumImpact();
                // In the network mode the engine times its nodes by itself — a
                // `url-test` group with an interval is not something the owner can turn
                // off, only time differently. So the tap opens the period menu; there is
                // no off state to toggle into.
                // One press, one meaning in both modes: measure every server in front of
                // the owner. In the simple portal the child measures in its own slot and
                // no tunnel is touched; in the network mode the engine answers for its own
                // nodes. The period menu stays on the long press.
                final simple =
                    ref.read(patchClashConfigProvider).mode == Mode.global;
                if (simple) {
                  // The list the screen is drawing, not a fresh fetch: the provider is
                  // awaited so a press works even before the list has finished loading —
                  // reading `.value` here was null on a cold screen and the press did
                  // nothing at all.
                  unawaited(
                    ref.read(xrayBestAfterPingProvider)(
                      onRequest: () =>
                          TutorialBus.fire(TutorialEvent.pingAllStarted),
                    ),
                  );
                  return;
                }
                unawaited(forceMihomoUrlTest(ref.read));
                return;
              },
              icon: testing
                  ? CommonCircleLoading(
                      size: 16,
                      color: theme.colorScheme.primary,
                    )
                  : GlyphIcon(
                      AppGlyphs.bolt,
                      size: 18,
                      // Lit while the list keeps measuring itself. In the network mode
                      // the engine always times its nodes, so the bolt is always lit
                      // there: it opens the period menu, it is not an off switch.
                      color: (autoPing.enabled || mode != Mode.global)
                          ? (space
                                ? theme.colorScheme.primary
                                : const Color(0xFF00F5A0))
                          : theme.colorScheme.onSurfaceVariant.withValues(
                              alpha: space ? 1 : 0.4,
                            ),
                    ),
            ),
          );
        },
      ),
      if (system.isTV)
        IconButton(
          key: const ValueKey('tv-auto-ping-period'),
          tooltip: context.appLocalizations.autoPingPeriod,
          onPressed: () {
            HapticFeedback.heavyImpact();
            unawaited(_showAutoPingPeriod(context, ref));
          },
          icon: const GlyphIcon(AppGlyphs.wrench, size: 18),
        ),
    ];
    // The two names the control shows, each broken after its first word: a phone
    // reads two short lines, and the measurement below lays out exactly these.
    final labels = [
      context.appLocalizations.modeSimple.replaceFirst(RegExp(r'\s+'), '\n'),
      context.appLocalizations.modeNetwork.replaceFirst(RegExp(r'\s+'), '\n'),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            // One measurement for the whole bar: the selector follows its own
            // labels, the globe follows the selector because it opens the mode's
            // own page, and sorting and the bolt keep the right edge.
            final split = network && !system.isTV && constraints.maxWidth < 336;
            final selector = _measureModeSelector(
              context,
              labels: labels,
              rowWidth: constraints.hasBoundedWidth
                  ? constraints.maxWidth
                  : double.infinity,
              actions: split ? 0 : (system.isTV ? 4 : 3),
            );
            final control = SizedBox(
              width: selector.width,
              child: Tooltip(
                message: bothUnavailable
                    ? shownReason
                    : (simple ? engineReason : xrayReason),
                child: ValueListenableBuilder<Mode?>(
                  valueListenable: portalModeSwitchTarget,
                  builder: (context, pending, _) => SegmentedControl<bool>(
                    key: tutorialKeys[TutorialTarget.modeSwitch],
                    labelFontSize: selector.labelSize,
                    segments: [(false, labels[0]), (true, labels[1])],
                    value: mode == Mode.rule,
                    pendingValue: pending == null
                        ? null
                        : pending == Mode.rule,
                    onChanged: switchRules,
                  ),
                ),
              ),
            );
            final actions = <Widget>[
              ...modeActions,
              if (!split) const Spacer(),
              const _PortalSortButton(),
              ...delayActions,
            ];
            if (split) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  control,
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    // The initial gap separates inline actions from the selector.
                    children: actions.skip(1).toList(),
                  ),
                ],
              );
            }
            return Row(children: [control, ...actions]);
          },
        ),
        // One line, not a tooltip: a phone has to say why a control does not move without
        // being long-pressed first. Two lines at most, so a long reason cannot push the list
        // off the dashboard.
        if (ref.watch(delayRunMessageProvider).isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Замер: ${ref.watch(delayRunMessageProvider)}',
              style: AppTextStyle.caption2.of(context).copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
      ],
    );
  }
}

void _openPortals(BuildContext context, WidgetRef ref, {required bool filters}) {
  if (tourIsShowing && !tutorialMayOpenPortals(filters: filters)) return;
  HapticFeedback.selectionClick();
  ref.read(portalFilterModeProvider.notifier).setEditing(filters);
  tutorialScreenPushed(closeRootDestination(context, ref, PageLabel.proxies));
  unawaited(
    openRootDestination(
      context,
      ref,
      PageLabel.proxies,
      (_) => const ProxiesView(),
    ).whenComplete(() {
      // A pushed Portals route can close without changing the sidebar label.
      if (context.mounted) {
        ref.read(portalFilterModeProvider.notifier).setEditing(false);
      }
      tutorialScreenPopped();
    }),
  );
}

class _PortalSortButton extends ConsumerWidget {
  const _PortalSortButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sort = ref.watch(portalSortProvider);
    return IconButton(
      tooltip: context.appLocalizations.sortTooltip(
        sortLabelFor(context, sort),
      ),
      onPressed: () {
        HapticFeedback.selectionClick();
        ref.read(portalSortProvider.notifier).cycle();
      },
      icon: GlyphIcon(switch (sort) {
        PortalSort.subscription => AppGlyphs.rules,
        PortalSort.ping => AppGlyphs.sort,
        PortalSort.alphabet => AppGlyphs.textShort,
      }, size: 18),
    );
  }
}

/// The working screen's server list: a group strip with arrows (network mode only),
/// a tinted row for the chosen server, name left and delay right.
class PortalServerList extends ConsumerStatefulWidget {
  const PortalServerList({super.key, this.showFilterStrip = true, this.sliver = false});
  final bool sliver;

  /// Wide dashboard pins this strip above the vertically scrolling rows.
  final bool showFilterStrip;

  @override
  ConsumerState<PortalServerList> createState() => _PortalServerListState();
}

class PortalFilterStrip extends ConsumerWidget {
  const PortalFilterStrip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final focus = ref.watch(portalFilterFocusProvider);
    Widget clearOutside(Widget child) => TapRegion(
      groupId: portalFilterFocusTapGroup,
      enabled: focus != null,
      onTapOutside: (_) {
        if (ref.read(portalFilterFocusProvider) == null) return;
        ref.read(portalFilterFocusProvider.notifier).clear();
      },
      child: child,
    );
    if (ref.watch(patchClashConfigProvider.select((s) => s.mode)) ==
        Mode.global) {
      return clearOutside(const SizedBox.shrink());
    }
    final engine = ref.watch(groupsProvider);
    final groups = engine.isNotEmpty
        ? engine
        : (ref.watch(profilePortalGroupsProvider).value ?? const <Group>[]);
    if (groups.isEmpty) return clearOutside(const SizedBox.shrink());
    return const _FilterStripEnter(child: _GroupStrip());
  }
}

class _PortalServerListState extends ConsumerState<PortalServerList>
    with PortalVisualGateAware<PortalServerList> {
  /// The last group this list drew, per owner. A switch empties both sources for a moment and
  /// an empty list there is the flicker the owner saw; the owner is part of the memory.
  OwnedGroup? _heldEngine;

  OwnedGroup? _heldChild;
  String? _heldVariant;

  int? _seenProfileId;
  Mode? _seenMode;

  @override
  void initState() {
    super.initState();
    _seenProfileId = ref.read(currentProfileIdProvider);
    _seenMode = ref.read(patchClashConfigProvider).mode;
  }

  void _rememberServers(List<XrayServerConfig> servers) {
    if (servers.isEmpty) return;
    ref
        .read(portalChildRowsProvider.notifier)
        .remember(
          profileId: portalChildRowsKey(
            ref.read(currentProfileIdProvider),
            ref.read(portalProfileSlotsProvider),
          ),
          servers: servers,
        );
  }

  void _rememberGroups(List<Group> groups) {
    if (groups.isEmpty || ref.read(selectedWireGuardProvider)) return;
    final profileId = '${ref.read(currentProfileIdProvider) ?? ''}';
    final notifier = ref.read(portalEngineRowsProvider.notifier);
    for (final group in groups) {
      notifier.remember(profileId: profileId, group: group);
    }
  }

  @override
  void onPortalVisualResumed() {
    if (!mounted) return;
    final profile = ref.read(currentProfileIdProvider);
    if (profile != _seenProfileId) {
      _seenProfileId = profile;
      _heldEngine = null;
      _heldChild = null;
      ref.read(tcpDelayProvider.notifier).resetForProfile();
    }
    final mode = ref.read(patchClashConfigProvider).mode;
    if (mode != _seenMode) {
      _seenMode = mode;
      ref.read(tcpDelayProvider.notifier).cancelSweep();
      commonPrint.log('portal test: sweep cancelled, mode is now ${mode.name}');
    }
    final answer = ref.read(xrayServersProvider);
    if (!answer.isLoading) _rememberServers(answer.value ?? const []);
    _rememberGroups(ref.read(groupsProvider));
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mode = ref.watch(patchClashConfigProvider.select((s) => s.mode));
    final simple = mode == Mode.global;
    final childFormat =
        simple &&
        ref.watch(portalProfileSlotsProvider).simpleProfileFormat ==
            SimplePortalFormat.xray;
    final groups = ref.watch(portalDashboardGroupsProvider);
    final groupName = ref.watch(portalActiveGroupProvider);
    // The engine's own answer is kept while it is still in hand: with the portal closed there
    // are no groups to ask, and 'Сеть порталов' must then draw the engine's names instead of
    // the portal's. The listen is not a write during the build — it fires when the engine
    // publishes, which is when there is something worth keeping.
    // Any switch of mode stops the sweep that belonged to the other list: the numbers it was
    // about to write are the servers of a list nobody is looking at any more.
    ref.listen(patchClashConfigProvider.select((s) => s.mode), (
      previous,
      next,
    ) {
      if (!portalGateOpen) return;
      if (previous == next) return;
      _seenMode = next;
      // A bump, not a reset: the sweep that was running must not take the next number and
      // believe it is current again.
      ref.read(tcpDelayProvider.notifier).cancelSweep();
      commonPrint.log('portal test: sweep cancelled, mode is now ${next.name}');
    });
    ref.listen(currentProfileIdProvider, (previous, next) {
      if (!portalGateOpen) return;
      if (previous == next) return;
      _seenProfileId = next;
      // Held groups belong to the old subscription even when they have the right core.
      _heldEngine = null;
      _heldChild = null;
      ref.read(tcpDelayProvider.notifier).resetForProfile();
    });
    ref.listen(xrayServersProvider, (previous, next) {
      if (!portalGateOpen || next.isLoading) return;
      final servers = next.value;
      if (servers == null || servers.isEmpty) return;
      _rememberServers(servers);
      // Nothing to start here: `_TcpDelaySweep` owns the launch measurement, from a lifecycle
      // method, and the button asks for a fresh one.
    });
    ref.listen(groupsProvider, (previous, next) {
      if (!portalGateOpen) return;
      if (next.isEmpty) return;
      // This listener is the engine's own feed (`groupsProvider` answers only from the engine),
      // so what it writes is engine rows by construction — no conditions needed, and none that
      // could delay a cache a mode switch wants to draw from immediately. Every group is
      // remembered under its own name, so a filter chosen while the portal is closed still
      // finds its own members instead of the main group's.
      _rememberGroups(next);
    });
    // The simple portal is driven by the child, whose build of the same subscription names
    // its own servers; the network mode draws the engine's. Each mode's rows come from its
    // own source, and from no other.
    final xrayServers = childFormat
        ? (ref.watch(xrayServersProvider).value ?? const <XrayServerConfig>[])
        : const <XrayServerConfig>[];
    final variant = ref
        .watch(portalProfileSlotsProvider)
        .simpleProfileVariantId;
    final shown = _portalShown(
      ref,
      simple: childFormat,
      groups: groups,
      groupName: groupName,
      heldEngine: _heldEngine,
      heldChild: _heldVariant == variant ? _heldChild : null,
      remember: (value) {
        if (value.owner == RowsOwner.engine) {
          _heldEngine = mode == Mode.rule ? value : null;
        } else {
          _heldVariant = variant;
          _heldChild = value;
        }
      },
    );
    final group = shown.group;
    if (group != null && group.all.isNotEmpty) {
      // The tap → rows on screen, for the transitions file. The clock writes one line per tap
      // and answers nothing afterwards, so a list rebuilt every frame costs one comparison.
      portalSwitchClock.listPopulated(
        source: shown.source,
        rows: group.all.length,
        mode: simple ? 'global' : 'rule',
        owner: shown.owner.label,
        names: group.all.map((proxy) => proxy.name),
      );
    }
    if (group == null) {
      final empty = Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          context.appLocalizations.proxyGroupEmpty,
          style: AppTextStyle.subheadline.of(context).copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      );
      return widget.sliver ? SliverToBoxAdapter(child: empty) : empty;
    }
    final sort = ref.watch(portalSortProvider);
    final pending = ref.watch(portalPendingProvider)[group.name];
    if (pending != null && group.now == pending) {
      // Applied for real: drop the optimistic marker on the next frame.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(portalPendingProvider.notifier).clear(group.name);
      });
    }
    // Two picks, one list each: the engine's own selection lights the rules list, and the
    // child's stored node lights the simple portal. The engine's answer belongs to another
    // build of the subscription, so it must not move the highlight on this one.
    final bypassedGroup = ref
        .watch(portalBypassProvider)
        .containsKey(group.name);
    final chosenName = ref.watch(selectedProxyNameProvider(group.name));
    final selection = ref.watch(portalSelectionProvider);
    final xrayPick = selection.xray;
    final rulesPick = selection.rules[group.name];
    final xrayPicked = xrayServers.any((server) => server.name == xrayPick)
        ? xrayPick
        : null;
    // While the child's own list has not arrived, the rows on screen are still the ones its
    // stored pick names — so the highlight stays on the node that was confirmed, and it
    // moves only when a new pick has been acknowledged.
    final heldXrayPick =
        simple &&
        xrayPick.isNotEmpty &&
        group.all.any((p) => p.name == xrayPick);
    final selectedName = bypassedGroup
        ? null
        : xrayServers.isNotEmpty
        ? xrayPicked
        : heldXrayPick
        ? xrayPick
        : (pending ?? chosenName ?? rulesPick);
    // Measure once when the list arrives: a portal whose servers all read "—" until you
    // press something looks broken, and a closed portal is no reason not to know. Only the
    // simple portal is measured here: those are the servers no engine holds. In the network
    // mode the delay is the engine's own, taken through the tunnel it built — a TCP handshake
    // from this process to an engine node's name resolves through the running engine to its
    // fake-IP, and timing that measures the phone's own listener, not the node.
    final xrayServerByName = {
      for (final server in xrayServers) server.name: server,
    };
    final members = xrayServers.isNotEmpty
        ? [
            for (final server in xrayServers)
              Proxy(
                name: server.name,
                // The row shows this as the protocol badge: it comes from the server's own
                // configuration, not from the fact that Xray is the core running it.
                type: server.protocol,
                // The panel's note, not the line built for a label: that one repeats the
                // name and falls back to the transport, neither of which is a comment.
                serverDescription: server.description,
              ),
          ]
        : [
            for (final proxy in group.all)
              if (!_isBuiltinOutbound(proxy.name)) proxy,
          ];
    switch (sort) {
      case PortalSort.subscription:
        // The panel's order is the order it wants: leave it exactly as delivered.
        break;
      case PortalSort.alphabet:
        members.sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
      case PortalSort.ping:
        // Ranked once per server, before the comparison. A comparator runs O(n log n)
        // times and each call used to subscribe to another provider, so the order depended
        // on which family member happened to be created first — and the subscriptions
        // outlived the sort.
        final xrayDelays = ref.watch(tcpDelayProvider);
        final engineDelays = ref.watch(engineDelayProvider);
        final ranks = <String, int>{};
        for (final proxy in members) {
          // The newest number, not the oldest: a trail is newest first, and ranking by its last
          // slot sorted every row by the measurement it was about to forget.
          final value = xrayServerByName.containsKey(proxy.name)
              ? newestDelay(xrayDelays[proxy.name])
              : engineDelays.containsKey(proxy.name)
              ? newestDelay(engineDelays[proxy.name])
              : ref.read(delayProvider(proxyName: proxy.name));
          // -1 is mihomo's timeout marker, not a fast server.
          ranks[proxy.name] = value == null || value <= 0 ? 1 << 30 : value;
        }
        members.sort(
          (a, b) =>
              (ranks[a.name] ?? 1 << 30).compareTo(ranks[b.name] ?? 1 << 30),
        );
    }
    Key rowKey(Proxy proxy) => ValueKey('${simple ? 'xray' : 'engine'}:${proxy.name}');
    Widget row(int index) {
      final proxy = members[index];
      return _ServerEnter(
        key: rowKey(proxy),
        index: index,
        child: _ServerRow(
          group: group,
          proxy: proxy,
          selected: selectedName == proxy.name,
          xrayServer: xrayServerByName[proxy.name],
        ),
      );
    }
    final prefix = <Widget>[
        if (childFormat && ref.watch(autoPingProvider).enabled)
          _TcpDelaySweep(
            key: ValueKey((
              ref.watch(currentProfileIdProvider),
              ref.watch(
                appSettingProvider.select((s) => s.portalPingXrayAlgorithm),
              ),
            )),
            servers: xrayServers,
          ),
        // The filter strip belongs to the engine's rules. In the simple portal the list is
        // the second core's own servers, so there are no filters to show. The strip (and its
        // editor button) stays for a single tile too: one tile still needs its editor reachable.
        if (widget.showFilterStrip &&
            !simple &&
            xrayServers.isEmpty &&
            groups.isNotEmpty)
          const _FilterStripEnter(child: _GroupStrip()),
    ];
    if (!widget.sliver) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [...prefix, for (var i = 0; i < members.length; i++) row(i)],
      );
    }
    late final indices = {
      for (var i = 0; i < members.length; i++) rowKey(members[i]): i,
    };
    return SliverMainAxisGroup(slivers: [
      if (prefix.isNotEmpty)
        SliverToBoxAdapter(child: Column(children: prefix)),
      SliverList(delegate: SliverChildBuilderDelegate(
        (_, i) => row(i),
        childCount: members.length,
        findChildIndexCallback: (key) => indices[key],
      )),
    ]);
  }
}

/// Saved rows are ready before the first frame; delaying every row after the first
/// hides an already populated list while the page is starting (and can leave
/// animations muted until the visual gate opens). Paint all rows immediately.
const serverEnterEnabled = false;

/// The filter strip's arrival: it slides down from above as it appears, the same beat the rows
/// below come in on. The strip is the network mode's own control — its entrance is what shows
/// the owner that switching the mode turned a new control on.
class _FilterStripEnter extends StatefulWidget {
  const _FilterStripEnter({required this.child});

  final Widget child;

  @override
  State<_FilterStripEnter> createState() => _FilterStripEnterState();
}

class _FilterStripEnterState extends State<_FilterStripEnter> {
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _shown = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSlide(
      offset: _shown ? Offset.zero : const Offset(0, -0.35),
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      child: AnimatedOpacity(
        opacity: _shown ? 1 : 0,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// A row's arrival: nothing, then a short fade and a 10 pt rise, one row after the previous.
class _ServerEnter extends StatefulWidget {
  const _ServerEnter({super.key, required this.index, required this.child});

  final int index;
  final Widget child;

  /// 18 ms a row, and no row waits longer than a fifth of a second: a long subscription should
  /// not take a second to appear.
  static Duration delayFor(int index) {
    final ms = (index * 18).clamp(0, 200);
    return Duration(milliseconds: ms);
  }

  @override
  State<_ServerEnter> createState() => _ServerEnterState();
}

class _ServerEnterState extends State<_ServerEnter> {
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    // OFF FOR THIS RELEASE: the rows arrive at once. The wave is the code below, kept and not
    // run — a list that fades in row by row looked like the app thinking on every switch.
    if (!serverEnterEnabled) {
      _shown = true;
      return;
    }
    final delay = _ServerEnter.delayFor(widget.index);
    if (delay == Duration.zero) {
      _shown = true;
      return;
    }
    Future<void>.delayed(delay, () {
      if (mounted) setState(() => _shown = true);
    });
  }

  @override
  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: _shown ? 1 : 0,
      duration: const Duration(milliseconds: 170),
      curve: Curves.easeOut,
      child: AnimatedSlide(
        offset: _shown ? Offset.zero : const Offset(0, -0.08),
        duration: const Duration(milliseconds: 170),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

/// Starts the child on one server of the simple portal's list.
///
/// The tap is a restart of the child alone: its configuration names the node, the tunnel it
/// reads stays exactly where the service put it, and no proxy in any engine changes. The
/// plugin stops the previous process before starting the next, so this is also the correct
/// call while the child is already running.
///
/// The answer is the child's: `ok` only when it acknowledged the tunnel, and its own last
/// line otherwise. A refused node leaves nothing of the previous one alive, so the caller
/// must put the previous pick back — this function only reports what happened.
Future<PortalRuntimeAnswer> _restartChildOn(
  Ref ref,
  XrayServerConfig server,
) async {
  // The tap is one entry of the same transaction the mode switch takes: the coordinator
  // keeps the tunnel, replaces the core that reads it, and moves the generation so an
  // acknowledgement from the core it just replaced cannot be mistaken for this one's.
  //
  // The document is the whole list with this node selected, never this node alone: the core
  // must keep timing the others for the list to have numbers at all.
  final servers = [
    for (final item
        in ref.read(xrayServersProvider).value ?? const <XrayServerConfig>[])
      if (item.port > 0) item,
  ];
  final document = servers.any((item) => item.name == server.name)
      ? portalRestartChildDocument(
          servers,
          selected: server.name,
          probeUrl: ref.read(appSettingProvider).testUrl,
          pingAlgorithm: ref.read(appSettingProvider).portalPingXrayAlgorithm,
          probeInterval: ref.read(autoPingProvider).enabled
              ? ref.read(autoPingProvider).interval
              : null,
        )
      : jsonEncode(server.config);
  await _syncXrayShadeCatalog(ref.read, servers: servers);
  final started = await ref
      .read(setupActionProvider.notifier)
      .startPortalChild(document);
  if (started.ok) {
    commonPrint.log('xray is reading the tunnel on ${server.name}');
    return started;
  }
  commonPrint.log(
    'xray restart on ${server.name} failed: ${started.reason}',
    logLevel: LogLevel.warning,
  );
  return started;
}

/// Starts the child for a row the owner tapped, and says what happened when it refuses.
///
/// The pick is written only after the child answered — a name stored before the start is a
/// pick the child never ran, which is what made a refused selection look applied. A refused
/// node is not left standing alone either: the node that was confirmed before it is started
/// again, and the reason is reported either way.
Future<void> _startFromList(Ref ref, XrayServerConfig server) async {
  final profileId = ref.read(currentProfileIdProvider);
  final previous = ref.read(portalSelectionProvider).xray;
  // A closed portal has no child to restart, but the tap still chooses the node the next open
  // runs: storing the pick is the whole action, and the list highlights it immediately because
  // the highlight reads the same stored pick.
  if (ref.read(runTimeProvider) == null) {
    ref
        .read(portalSelectionProvider.notifier)
        .pickXray(server.name, profileId: profileId);
    commonPrint.log('portal will open on ${server.name}');
    return;
  }
  final started = await _restartChildOn(ref, server);
  if (!ref.mounted ||
      ref.read(currentProfileIdProvider) != profileId ||
      ref.read(patchClashConfigProvider).mode != Mode.global) {
    return;
  }
  if (started.ok) {
    ref
        .read(portalSelectionProvider.notifier)
        .pickXray(server.name, profileId: profileId);
    return;
  }
  final restored = await _restoreXrayNode(ref, previous);
  if (!restored && system.isDesktop && ref.read(isStartProvider)) {
    await ref.read(setupActionProvider.notifier).setRunning(false);
  }
  _reportPortalFailure(
    restored
        ? started.reason
        : '${started.reason}; the previous node did not come back either',
  );
}

Future<void> _syncXrayShadeCatalog(
  ProviderReader read, {
  List<XrayServerConfig>? servers,
}) async {
  if (!system.isAndroid) return;
  final list =
      servers ?? read(xrayServersProvider).value ?? const <XrayServerConfig>[];
  if (list.isEmpty) return;
  final settings = read(appSettingProvider);
  final auto = read(autoPingProvider);
  final exclusions = portalAutoExclusion(
    settings,
    read(currentProfileIdProvider),
  );
  await portalRuntime.setXrayCatalog(
    xrayShadeCatalog(
      list,
      profileId: read(currentProfileIdProvider),
      probeInterval: auto.enabled ? auto.interval : null,
      probeUrl: settings.testUrl,
      pingAlgorithm: settings.portalPingXrayAlgorithm,
      excluded: exclusions.countries,
      excludedNames: exclusions.servers,
    ),
  );
}

/// Starts the node that was confirmed before a refused one, so the portal keeps carrying.
Future<bool> _restoreXrayNode(Ref ref, String name) async {
  if (name.isEmpty) return false;
  final servers =
      ref.read(xrayServersProvider).value ?? const <XrayServerConfig>[];
  final server = xrayServerFor(servers, name);
  if (server == null) return false;
  final restored = await _restartChildOn(ref, server);
  return restored.ok;
}

// The selection transaction outlives the AUTO widget: turning AUTO off during
// a core restart must still commit the node the child actually acknowledged.
final xrayServerSelectionProvider =
    Provider<Future<void> Function(XrayServerConfig)>(
      (ref) =>
          (server) => _startFromList(ref, server),
    );

/// A manual bolt press always requests fresh measurements, even with AUTO off.
/// The answer says what the run actually produced: a press whose sweep
/// measured no valid row at all is a failure, not a silent success.
final xrayManualSweepProvider =
    Provider<
      Future<XraySweepOutcome> Function(
        List<XrayServerConfig>, {
        void Function()? onRequest,
      })
    >(
      (ref) =>
          (servers, {onRequest}) => testDelayWithChild(
            ref.read,
            servers,
            wasRunning: ref.read(portalStatusProvider).active,
            force: true,
            onRequest: onRequest,
          ),
    );

/// Shared by the dashboard and Android's Flutter action. Only this press's
/// results can win; a profile, mode or manual selection change cancels the pick.
final xrayBestAfterPingProvider =
    Provider<Future<void> Function({void Function()? onRequest})>((ref) {
      Future<void>? pending;
      Future<void> run({void Function()? onRequest}) async {
        final read = ref.read;
        final profile = read(currentProfileIdProvider);
        final selected = read(portalSelectionProvider).xray;
        final algorithm = read(appSettingProvider).portalPingXrayAlgorithm;
        bool current() =>
            ref.mounted &&
            !portalModeSwitching.value &&
            read(patchClashConfigProvider).mode == Mode.global &&
            read(currentProfileIdProvider) == profile &&
            read(portalSelectionProvider).xray == selected &&
            read(appSettingProvider).portalPingXrayAlgorithm == algorithm;
        if (!current()) return;
        // The shade can ask while no dashboard listens to this auto-disposed list.
        final source = ref.listen(xrayServersProvider, (_, _) {});
        try {
          final list = read(xrayServersProvider.future);
          final servers = await list;
          if (!current() ||
              !identical(read(xrayServersProvider.future), list) ||
              servers.isEmpty) {
            return;
          }
          final before = read(tcpDelayProvider);
          final manual = read(autoPingManualProvider.notifier);
          manual.started(AutoPingCore.xray);
          try {
            final outcome = await read(xrayManualSweepProvider)(
              servers,
              onRequest: onRequest,
            );
            if (!current() ||
                !identical(read(xrayServersProvider.future), list)) {
              return;
            }
            // A sweep that measured no valid row at all — every batch failed
            // or every row was dead — is a failure, not a silent success: the
            // shade must not keep a stale number. A cancelled or superseded
            // run is not a failure and reports nothing.
            if (!outcome.cancelled && outcome.measured == 0) {
              await _reportShadeXrayTestFailed();
              return;
            }
            final after = read(tcpDelayProvider);
            await _pickBestXray(
              read,
              servers,
              candidates: {
                for (final name in after.keys)
                  if (!identical(before[name], after[name])) name,
              },
            );
            // The shade's number is the dashboard's number: whatever node the
            // sweep settled on, its fresh trail value is what the notification
            // shows — the same measurement, never a second probe.
            final selectedName = read(portalSelectionProvider).xray;
            if (selectedName.isNotEmpty) {
              final selectedMs = newestDelay(after[selectedName]);
              if (selectedMs != null && selectedMs > 0) {
                await _reportShadeXrayLatency(
                  read,
                  leaf: selectedName,
                  ms: selectedMs,
                );
              }
            }
          } finally {
            if (ref.mounted) {
              manual.completed(AutoPingCore.xray);
            }
            unawaited(PortalRuntime.instance.noteManualPing(PortalOwner.xray));
          }
        } finally {
          source.close();
        }
      }

      return ({onRequest}) => pending ??= run(
        onRequest: onRequest,
      ).whenComplete(() => pending = null);
    });

Future<void> _pickBestXray(
  ProviderReader read,
  List<XrayServerConfig> servers, {
  Set<String>? candidates,
}) async {
  final selected = read(portalSelectionProvider).xray;
  final excluded = portalAutoExclusion(
    read(appSettingProvider),
    read(currentProfileIdProvider),
  );
  final delays = read(tcpDelayProvider);
  final notifier = read(tcpDelayProvider.notifier);
  XrayServerConfig? best;
  int? fastest;
  final names = <String, int>{};
  for (final server in servers) {
    names.update(server.name, (count) => count + 1, ifAbsent: () => 1);
  }
  for (final server in servers) {
    if (excluded.countries.contains(serverCountryCode(server)) ||
        excluded.servers.contains(server.name)) {
      continue;
    }
    // A node the child already refused in this sweep is not asked again: the
    // same stale answer is the only thing a retry can produce.
    if (notifier.failedPicks.contains(server.name)) continue;
    final ms = newestDelay(delays[server.name]);
    if (ms == null || ms <= 0) continue;
    if (candidates != null
        ? !candidates.contains(server.name)
        : !notifier.isFresh(server.name)) {
      continue;
    }
    if (names[server.name] != 1) continue;
    if (fastest == null ||
        ms < fastest ||
        (ms == fastest && server.name == selected)) {
      best = server;
      fastest = ms;
    }
  }
  if (best == null || best.name == selected) return;
  // AUTO changes to a *faster* server: a fresh candidate that is not faster
  // than the number the selected node already holds is not a reason to move.
  final selectedMs = newestDelay(delays[selected]);
  if (selectedMs != null && selectedMs > 0 && fastest! >= selectedMs) return;
  await read(xrayServerSelectionProvider)(best);
  if (read(portalSelectionProvider).xray == best.name) {
    // The shade's number is the same measurement the dashboard's trail holds
    // for the node now selected: one value, written once, no second measure.
    await _reportShadeXrayLatency(read, leaf: best.name, ms: fastest!);
  }
}

/// The failure as a sentence, in the app's own log and on the screen.
void _reportPortalFailure(String reason) {
  commonPrint.log('portal did not start: $reason', logLevel: LogLevel.error);
  dialogs.showNotifier(
    currentAppLocalizations.portalStartFailed(reason),
    level: MessageLevel.error,
  );
}

/// Starts the launch measurement after the subscription arrives. The core owns
/// periodic checks; this callback also lets the list lifecycle be tested offline.
final xrayStartupSweepProvider =
    Provider<Future<void> Function(List<XrayServerConfig>)>(
      (ref) => (servers) async {
        await testDelayWithChild(
          ref.read,
          servers,
          wasRunning:
              portalRuntime.status.value.active &&
              portalRuntime.status.value.owner == PortalOwner.xray,
        );
      },
    );

/// A scheduled sweep must honour even intervals shorter than the cache's
/// freshness window. The child observatory is used instead while it is running.
final xrayIntervalSweepProvider =
    Provider<Future<void> Function(List<XrayServerConfig>)>(
      (ref) => (servers) async {
        await testDelayWithChild(
          ref.read,
          servers,
          wasRunning: ref.read(runTimeProvider) != null,
          force: true,
        );
      },
    );

final xrayObservatoryReaderProvider =
    Provider<Future<({bool ok, String message, String rows})> Function()>(
      (ref) => system.isDesktop
          ? DesktopXrayChild.observatory
          : PortalRuntime.instance.observatory,
    );

class _TcpDelaySweep extends ConsumerStatefulWidget {
  const _TcpDelaySweep({super.key, required this.servers});

  final List<XrayServerConfig> servers;

  @override
  ConsumerState<_TcpDelaySweep> createState() => _TcpDelaySweepState();
}

class _TcpDelaySweepState extends ConsumerState<_TcpDelaySweep>
    with WidgetsBindingObserver {
  bool _background = false;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final hidden = state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached;
    if (_background == hidden) return;
    _background = hidden;
    if (hidden && _starting) {
      _generation++;
      _started = false;
    }
    _scheduleAuto();
    if (!hidden) _queueStart();
  }

  /// What the last read said, so the log carries changes instead of a pulse.
  String _lastObservatoryNote = '';
  DateTime? _lastObservatoryRead;
  Future<Set<String>>? _observatoryRead;
  bool _starting = false;
  bool _started = false;
  Timer? _autoTimer;
  bool _manualInFlight = false;
  int _generation = 0;
  final _observatoryRecords = <String, String>{};

  /// Tags the core reported that this list cannot name, reported once each.
  final Set<String> _unknownTags = <String>{};

  @override
  void initState() {
    super.initState();
    portalModeSwitching.addListener(_modeSwitchChanged);
    WidgetsBinding.instance.addObserver(this);
    final state = WidgetsBinding.instance.lifecycleState;
    if (state != null) didChangeAppLifecycleState(state);
    _scheduleAuto();
    unawaited(_scheduleStoredManualCompletion());
    _queueStart();
  }

  @override
  void didUpdateWidget(covariant _TcpDelaySweep oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.servers, widget.servers)) {
      _generation++;
      _started = false;
    }
    _queueStart();
  }

  void _modeSwitchChanged() {
    _generation++;
    _started = false;
    _queueStart();
  }

  /// One authoritative auto-ping deadline for the Xray list: the timer is
  /// cancelled and restarted, never duplicated. A manual ping pauses it for its
  /// duration and then restarts the full interval from its completion.
  void _scheduleAuto({Duration? delay}) {
    _autoTimer?.cancel();
    _autoTimer = null;
    if (_background) return;
    final auto = ref.read(autoPingProvider);
    if (!auto.enabled || _manualInFlight) return;
    _autoTimer = Timer(delay ?? auto.interval, _onAutoDue);
  }

  void _onAutoDue() {
    _autoTimer = null;
    if (!mounted) return;
    _start(interval: true);
    final auto = ref.read(autoPingProvider);
    if (auto.enabled && !_manualInFlight) {
      _scheduleAuto();
    }
  }

  /// A headless notification ping may have completed before this widget was
  /// built; continue its countdown instead of ignoring it.
  Future<void> _scheduleStoredManualCompletion() async {
    final at = await ref.read(autoPingManualPingAtProvider)(AutoPingCore.xray);
    if (!mounted || at == null || _manualInFlight) return;
    final auto = ref.read(autoPingProvider);
    if (!auto.enabled) return;
    final elapsed = DateTime.now().millisecondsSinceEpoch - at;
    if (elapsed < 0) return;
    final remaining = auto.interval.inMilliseconds - elapsed;
    if (remaining <= 0) return;
    _scheduleAuto(delay: Duration(milliseconds: remaining));
  }

  void _queueStart() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _start();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _autoTimer?.cancel();
    portalModeSwitching.removeListener(_modeSwitchChanged);
    super.dispose();
  }

  /// Import the core's current measurements, or measure the list while closed.
  /// Only a completed, still-current round may change the selected server.
  Future<void> _readOrSweep({required bool interval}) async {
    final profile = ref.read(currentProfileIdProvider);
    final algorithm = ref.read(appSettingProvider).portalPingXrayAlgorithm;
    final generation = _generation;
    bool current() =>
        mounted &&
        generation == _generation &&
        !portalModeSwitching.value &&
        ref.read(autoPingProvider).enabled &&
        ref.read(patchClashConfigProvider).mode == Mode.global &&
        ref.read(currentProfileIdProvider) == profile &&
        ref.read(appSettingProvider).portalPingXrayAlgorithm == algorithm;

    final before = ref.read(tcpDelayProvider);
    final observed = await _readObservatory();
    if (!current()) return;
    final delay = ref.read(tcpDelayProvider.notifier);
    delay.ledger.markStarted(
      Mode.global,
      widget.servers.map((server) => server.name).join('\u0000'),
    );
    if (!interval || observed.isEmpty) {
      // A partial observer answer must not suppress the startup sweep.
      // At launch, only unmeasured rows are requested; each interval is fresh.
      await ref.read(
        interval ? xrayIntervalSweepProvider : xrayStartupSweepProvider,
      )(widget.servers);
    }
    if (!current()) return;
    final after = ref.read(tcpDelayProvider);
    // The shade's number is the dashboard's number: a fresh reading this
    // automatic interval produced for the node still selected is reported
    // through the same native channel the manual path uses — the same
    // measurement session, never a second probe. A cancelled, dead or
    // unasked row reports nothing: no fresh number exists to write, and an
    // automatic sweep is never a shade failure.
    if (interval) {
      final selectedName = ref.read(portalSelectionProvider).xray;
      if (selectedName.isNotEmpty &&
          !identical(before[selectedName], after[selectedName])) {
        final selectedMs = newestDelay(after[selectedName]);
        if (selectedMs != null && selectedMs > 0) {
          await _reportShadeXrayLatency(
            ref.read,
            leaf: selectedName,
            ms: selectedMs,
          );
        }
      }
    }
    if (!ref.read(appSettingProvider).portalXrayAutoSelectEnabled) return;
    await _pickBest(
      candidates: interval
          ? {
              ...observed,
              for (final name in after.keys)
                if (!identical(before[name], after[name])) name,
            }
          : null,
    );
  }

  Future<void> _pickBest({Set<String>? candidates}) =>
      _pickBestXray(ref.read, widget.servers, candidates: candidates);

  Future<Set<String>> _readObservatory() => _observatoryRead ??=
      _importObservatory().whenComplete(() => _observatoryRead = null);

  /// Writes what the child core has already timed into the Xray map.
  ///
  /// A row with no delay yet is skipped, not written as a dash: the core says "not measured
  /// yet" for a node it has not reached, and blanking a number it did produce would be a lie
  /// about the node, not about the clock.
  Future<Set<String>> _importObservatory() async {
    if (portalModeSwitching.value ||
        ref.read(patchClashConfigProvider).mode != Mode.global) {
      return const {};
    }
    if (!ref.read(autoPingProvider).enabled) return const {};
    final generation = _generation;
    final profile = ref.read(currentProfileIdProvider);
    final algorithm = ref.read(appSettingProvider).portalPingXrayAlgorithm;
    final answer = await ref.read(xrayObservatoryReaderProvider)();
    if (!mounted ||
        generation != _generation ||
        !ref.read(autoPingProvider).enabled ||
        portalModeSwitching.value ||
        ref.read(patchClashConfigProvider).mode != Mode.global ||
        ref.read(currentProfileIdProvider) != profile ||
        ref.read(appSettingProvider).portalPingXrayAlgorithm != algorithm) {
      return const {};
    }
    if (!answer.ok || answer.rows.isEmpty) return const {};
    List<Map<Object?, Object?>> rows;
    try {
      final decoded = jsonDecode(answer.rows);
      if (decoded is! Map) return const {};
      if (!matchesXrayPingAlgorithm(decoded['algorithm'], algorithm)) {
        return const {};
      }
      final list = decoded['rows'];
      if (list is! List) return const {};
      rows = [
        for (final item in list)
          if (item is Map) item.cast<Object?, Object?>(),
      ];
    } catch (_) {
      return const {};
    }
    final notifier = ref.read(tcpDelayProvider.notifier);
    var written = 0;
    var alive = 0;
    final readings = <String, int?>{};
    final freshNames = <String>{};
    for (final row in rows) {
      final tag = '${row['tag'] ?? ''}';
      final record = '${row['record-id'] ?? ''}';
      if (algorithm != PingAlgorithm.native &&
          (record.isEmpty || record == '0')) {
        continue;
      }
      final key = '$profile/${algorithm.name}/$tag';
      final fresh =
          algorithm == PingAlgorithm.native ||
          _observatoryRecords[key] != record;
      final delay = row['delay'];
      final isAlive = row['alive'] == true;
      if (isAlive) alive++;
      // A node the core has not reached yet has no delay; writing a dash for it would report
      // the clock as if it were the node's.
      if (delay is! num ||
          (algorithm == PingAlgorithm.native && delay < 0 && record == '0')) {
        continue;
      }
      final name = portalNameForTag(widget.servers, tag);
      if (name == null) {
        // A tag the app cannot name is a row that will never show a number: report it once,
        // with the first name the list does know, instead of leaving the list quietly short.
        if (_unknownTags.add(tag)) {
          final first = widget.servers.isEmpty ? '' : widget.servers.first.name;
          commonPrint.log(
            'portal observatory: tag $tag is not in the list '
            '(${widget.servers.length} servers, first $first)',
          );
        }
        continue;
      }
      _observatoryRecords[key] = record;
      if (fresh) freshNames.add(name);
      final ms = isAlive && delay >= 0 ? delay.round() : null;
      final previous = readings[name];
      if (!readings.containsKey(name) ||
          (ms != null && (previous == null || ms < previous))) {
        readings[name] = ms;
      }
    }
    for (final name in freshNames) {
      notifier.record(name, readings[name]);
      written++;
    }
    // One line per change, not one per read: the read runs every five seconds and would
    // drown the log it is meant to explain.
    final note = 'rows=${rows.length} alive=$alive written=$written';
    if (note != _lastObservatoryNote) {
      _lastObservatoryNote = note;
      commonPrint.log('portal observatory: $note');
    }
    return readings.keys.toSet();
  }

  void _start({bool interval = false}) {
    if (_background || _starting ||
        (!interval && _started) ||
        portalModeSwitching.value ||
        !ref.read(autoPingProvider).enabled ||
        ref.read(patchClashConfigProvider).mode != Mode.global) {
      return;
    }
    final names = [for (final server in widget.servers) server.name];
    if (names.isEmpty) return;
    final ledger = ref.read(tcpDelayProvider.notifier).ledger;
    final key = names.join('\u0000');
    final cached = !interval && !ledger.shouldStart(Mode.global, key);
    _started = true;
    _starting = true;
    final select = ref.read(appSettingProvider).portalXrayAutoSelectEnabled;
    unawaited(
      (cached
              ? (select ? _pickBest() : Future<void>.value())
              : _readOrSweep(interval: interval))
          .catchError((Object error, StackTrace stack) {
            commonPrint.log(
              'portal AUTO failed: $error',
              logLevel: LogLevel.warning,
            );
          })
          .whenComplete(() {
            _starting = false;
            if (mounted && !_started) _queueStart();
          }),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(autoPingManualProvider, (previous, next) {
      if (next == null || previous?.seq == next.seq) return;
      if (next.core != AutoPingCore.xray) return;
      if (next.started) {
        _manualInFlight = true;
        _autoTimer?.cancel();
        _autoTimer = null;
        return;
      }
      _manualInFlight = false;
      _scheduleAuto();
    });
    ref.listen(autoPingProvider, (previous, next) {
      if (previous?.enabled == next.enabled &&
          previous?.interval == next.interval) {
        return;
      }
      _generation++;
      _scheduleAuto();
    });
    ref.listen(runTimeProvider, (_, next) {
      if (next == null) return;
      final now = DateTime.now();
      if (_lastObservatoryRead != null &&
          now.difference(_lastObservatoryRead!) < const Duration(seconds: 5)) {
        return;
      }
      _lastObservatoryRead = now;
      if (!_starting) unawaited(_readObservatory());
    });
    return const SizedBox.shrink();
  }
}

/// Waits until the engine reports a running proxy, so the first test is not queued into a
/// core that has not applied its config yet.

/// One dashboard press requests Mihomo's own full provider health check. The
/// native delay watcher owns every result; this call never writes a delay or
/// changes the tunnel's running state.
Future<void> forceMihomoUrlTest(ProviderReader read) async {
  if (read(patchClashConfigProvider).mode != Mode.rule) return;
  final message = read(delayRunMessageProvider.notifier);
  final progress = read(nativeForceCountProvider.notifier);
  message.set('');
  progress.begin();
  try {
    // The tour advances when transport sends the request, not on a stale result.
    if (!await read(coreHandlerProvider).forceNativeUrlTest(
      onSent: () => TutorialBus.fire(TutorialEvent.pingAllStarted),
    )) {
      message.set(currentAppLocalizations.delayFailed);
    }
  } catch (error) {
    commonPrint.log(
      'native URLTest request failed: $error',
      logLevel: LogLevel.warning,
    );
    message.set(currentAppLocalizations.delayFailed);
  } finally {
    progress.finish();
  }
}

/// A delay sweep must never overlap another: a measurement started over one in flight
/// cancels the first one's dials and restarts the core, so the numbers never land. Every
/// legacy shade/child sweep waits its turn on this tail.
Future<void> _sweepTail = Future.value();

Future<T> _exclusiveSweep<T>(Future<T> Function() body) {
  final turn = _sweepTail.then((_) => body());
  // A failed turn must not poison the tail for the one behind it.
  _sweepTail = turn.then((_) {}, onError: (_) {});
  return turn;
}

/// What one child sweep produced: how many rows got a real number, whether
/// the run was cancelled, and the last failure text. A bolt that measured
/// nothing at all is a failure, not a silent success — the caller decides
/// how to surface it, and cancellation is never reported as one.
typedef XraySweepOutcome = ({int measured, bool cancelled, String failure});

/// The shade's failed-Test line, written from the same run that just ended:
/// the stale latency must not keep looking fresh. Desktop builds have no
/// native notification and drop the write.
Future<void> _reportShadeXrayTestFailed() async {
  if (!system.isAndroid) return;
  await portalRuntime.reportXrayTestFailed();
}

/// Replaces the shared sweep and pick queues with fresh ones.
///
/// Tests need this between runs: a turn that completed in a previous test's
/// fake-async zone never schedules callbacks registered from this test's
/// zone, so every later sweep would queue behind a tail that cannot move.
/// Production never resets it — the queues live for the process, and the
/// event loop that completes one turn is the one that serves the next.
void resetSweepQueuesForTesting() {
  _sweepTail = Future.value();
  _pickTail = Future.value();
}

/// Writes the shade's latency line from the same measurement the dashboard's
/// trail holds: the selected node's number, never a second probe. Desktop
/// builds have no native notification and drop the write.
Future<void> _reportShadeXrayLatency(
  ProviderReader read, {
  required String leaf,
  required int ms,
}) async {
  if (!system.isAndroid) return;
  await portalRuntime.reportXrayLatency(latency: ms, leaf: leaf);
}

/// AUTO switches on a batch the moment its numbers land, before the sweep
/// finishes — the owner's rule. Picks are serialized on one tail so two
/// batches can never restart the child over each other, and every pick is
/// gated by the sweep's own fence: a run that was cancelled meanwhile picks
/// nothing.
Future<void> _pickTail = Future.value();

Future<void> _progressiveXrayPick(
  ProviderReader read,
  List<XrayServerConfig> servers,
  Set<String> candidates,
  bool Function() currentSweep,
) {
  final turn = _pickTail.then((_) async {
    if (!currentSweep()) return;
    final settings = read(appSettingProvider);
    if (!settings.portalXrayAutoSelectEnabled) return;
    final selected = read(portalSelectionProvider).xray;
    final excluded = portalAutoExclusion(
      settings,
      read(currentProfileIdProvider),
    );
    final delay = read(tcpDelayProvider.notifier);
    final delays = read(tcpDelayProvider);
    XrayServerConfig? best;
    int? fastest;
    for (final server in servers) {
      if (!candidates.contains(server.name)) continue;
      if (excluded.countries.contains(serverCountryCode(server)) ||
          excluded.servers.contains(server.name)) {
        continue;
      }
      if (delay.failedPicks.contains(server.name)) continue;
      final ms = newestDelay(delays[server.name]);
      if (ms == null || ms <= 0) continue;
      if (fastest == null ||
          ms < fastest ||
          (ms == fastest && server.name == selected)) {
        best = server;
        fastest = ms;
      }
    }
    if (best == null || best.name == selected) return;
    // AUTO changes to a *faster* server: an equal or higher number than the
    // selected node's own reading is a tie or a downgrade, never a switch.
    final selectedMs = newestDelay(delays[selected]);
    if (selectedMs != null && selectedMs > 0 && fastest! >= selectedMs) return;
    await read(xrayServerSelectionProvider)(best);
    if (!currentSweep()) return;
    if (read(portalSelectionProvider).xray != best.name) {
      // The child refused (and the previous node was restored): this run must
      // not keep retrying a server the core just refused.
      delay.failedPicks.add(best.name);
      commonPrint.log(
        'portal AUTO: pick ${best.name} was refused; not retried this run',
        logLevel: LogLevel.warning,
      );
      return;
    }
    await _reportShadeXrayLatency(read, leaf: best.name, ms: fastest!);
  });
  _pickTail = turn.then((_) {}, onError: (_) {});
  return turn;
}

/// Only the applied Mihomo core measures network-mode rows. A single row
/// calls its native URLTest; a filter uses Mihomo's native group URLTest; a list
/// opening requests one native provider check, never a host-side node sweep.
/// The core's physical history records are the only source of three-slot values.
Future<void> testDelayWithEngine(
  ProviderReader read,
  List<Proxy> proxies, {
  String? testUrl,
  bool force = false,
}) async {
  if (proxies.isEmpty || read(patchClashConfigProvider).mode != Mode.rule) {
    return;
  }
  final delay = read(engineDelayProvider.notifier);
  final pending = [
    for (final proxy in proxies)
      if (delay.ledger.needsMeasurement(proxy.name, force: force)) proxy,
  ];
  if (pending.isEmpty) return;
  final names = {for (final proxy in pending) proxy.name};
  read(delayBusyProvider.notifier).addAll(names);
  final profileId = read(currentProfileIdProvider);
  try {
    final core = read(coreHandlerProvider);
    if (pending.length != 1) {
      if (!await core.forceNativeUrlTest()) {
        read(
          delayRunMessageProvider.notifier,
        ).set(currentAppLocalizations.delayFailed);
      }
      return;
    }
    final proxy = pending.single;
    if (read(groupsProvider).getGroup(proxy.name) != null) {
      // The core determines this filter's members and preserves a manual pin.
      final result = await core.forceNativeUrlTestGroup(proxy.name);
      if (!result.measured) {
        read(
          delayRunMessageProvider.notifier,
        ).set(currentAppLocalizations.delayFailed);
      }
      return;
    }
    final url = read(realTestUrlProvider(testUrl));
    final measured = await core.getDelay(
      url,
      proxy.name,
      Duration(milliseconds: read(appSettingProvider).delayTestTimeout),
    );
    if (measured == null ||
        measured.recordId == null ||
        measured.recordId!.isEmpty) {
      read(
        delayRunMessageProvider.notifier,
      ).set(currentAppLocalizations.delayFailed);
      return;
    }
    // An RPC reply and the asynchronous history watcher may describe the same
    // physical record. The scope/record-ID sink deduplicates that echo.
    if (read(currentProfileIdProvider) != profileId ||
        read(patchClashConfigProvider).mode != Mode.rule) {
      return;
    }
    if (read(portalDelayReportsProvider.notifier).report(measured)) {
      read(proxiesActionProvider.notifier).setDelay(measured);
    }
  } catch (error) {
    commonPrint.log(
      'native Mihomo delay request failed: $error',
      logLevel: LogLevel.warning,
    );
    read(
      delayRunMessageProvider.notifier,
    ).set(currentAppLocalizations.delayFailed);
  } finally {
    read(delayBusyProvider.notifier).removeAll(names);
  }
}

/// and the core is told to stop.
Future<XraySweepOutcome> testDelayWithChild(
  ProviderReader read,
  List<XrayServerConfig> servers, {
  required bool wasRunning,
  bool force = false,
  void Function()? onRequest,
  Stopwatch Function() createStopwatch = Stopwatch.new,
  bool allowAutoPick = true,
  bool Function()? stillAuthorized,
  void Function(int?)? onMeasurement,
}) {
  const none = (measured: 0, cancelled: false, failure: '');
  if (read(patchClashConfigProvider).mode != Mode.global) {
    return Future.value(none);
  }
  if (servers.isEmpty) {
    commonPrint.log(
      'portal test: the simple portal has no servers to measure '
      '(profile carries none)',
      logLevel: LogLevel.warning,
    );
    read(delayRunMessageProvider.notifier).set('в подписке нет серверов Xray');
    return Future.value(none);
  }
  if (system.isDesktop &&
      servers.length > 1 &&
      servers.any((s) => xrayBalancerTag(s.config) != null)) {
    // A balancer is measured through its members, which the measurement document now carries
    // beside the ordinary nodes: one instance for the whole press, not one per balancer.
    commonPrint.log(
      'portal test: ${servers.where((s) => xrayBalancerTag(s.config) != null).length} '
      'balancer(s) measured in the same document as the rest of the list',
    );
  }
  final algorithm = read(appSettingProvider).portalPingXrayAlgorithm;
  final requestMode = read(patchClashConfigProvider).mode;
  final requestProfile = read(currentProfileIdProvider);
  final measure = measureConfig(servers);
  if (measure.entries.isEmpty) {
    commonPrint.log(
      'portal test: the simple portal has servers but no measurable addresses',
      logLevel: LogLevel.warning,
    );
    return Future.value((measured: 0, cancelled: false, failure: 'no measurable addresses'));
  }
  final delay = read(tcpDelayProvider.notifier);
  final requestGeneration = delay.sweepId;
  // Rows measured less than a minute ago are not asked again: a mode switch is a reason to
  // fill the gaps, not to spend the phone's traffic on numbers that are still true.
  // A press of the test button measures everything in front of the owner: the two-minute
  // window is for the automatic sweep at launch and after a switch, not for a deliberate press.
  final pending = [
    for (final entry in measure.entries)
      if (delay.ledger.needsMeasurement(entry.name, force: force)) entry,
  ];
  if (pending.isEmpty) {
    commonPrint.log(
      'portal test: every row was measured within '
      '${_delayFreshness.inMinutes} minutes, nothing to do',
    );
    return Future.value(none);
  }
  // The rows that are about to be asked show a turning indicator, not a dash: an empty number
  // reads as "no answer", and these have not been asked yet. Marked at the press so the
  // spinner shows even while the queue drains ahead of it.
  read(
    delayBusyProvider.notifier,
  ).addAll([for (final entry in pending) entry.name]);
  return _exclusiveSweep(() async {
    if (stillAuthorized?.call() == false ||
        delay.sweepId != requestGeneration ||
        read(patchClashConfigProvider).mode != requestMode ||
        read(currentProfileIdProvider) != requestProfile ||
        read(appSettingProvider).portalPingXrayAlgorithm != algorithm) {
      read(delayBusyProvider.notifier).removeAll(pending.map((e) => e.name));
      return (measured: 0, cancelled: true, failure: 'cancelled');
    }
    final url = xrayPingUrl(
      algorithm,
      read(appSettingProvider).testUrl,
      (jsonDecode(measure.config) as Map)['outbounds'] as List,
    );
    final watch = createStopwatch()..start();
    final sweep = delay.beginSweep(Mode.global);
    var returnedTags = 0;
    var measured = 0;
    final counted = <String>{};
    // A group row owns several tags and may straddle two requests; the row keeps the best
    // answer it has seen in the whole sweep, not the last one.
    final tally = <String, int?>{};
    var failure = '';
    // One desktop process gets one four-dial round. Four processes run concurrently, so a
    // stalled round cannot erase completed batches and 26 rows take roughly two rounds.
    // A host can only be one platform: the Android override used by tests must not leave
    // the desktop branch live beside it, or real child-process futures pollute the sweep.
    final desktop = system.isDesktop && !system.isAndroid;
    final chunkWidth = desktop ? _sweepChunkDesktop : _sweepChunk;
    final parallelWidth = chunkWidth * (desktop ? _sweepDesktopProcesses : 1);
    final desktopAnswers =
        <int, Future<({bool ok, String message, String rows})>>{};
    var nextDesktopIndex = 0;
    final visible = _visibleServerNames(read);

    bool current() =>
        delay.isCurrentSweep(sweep, Mode.global) &&
        read(patchClashConfigProvider).mode == requestMode &&
        read(currentProfileIdProvider) == requestProfile &&
        read(appSettingProvider).portalPingXrayAlgorithm == algorithm;

    // A batch or sweep timeout is a missing answer for each outstanding row.
    // Never erase a faster member already returned for a split balancer.
    void unanswered(Iterable<String> names) {
      for (final name in names) {
        if (tally.containsKey(name)) continue;
        tally[name] = null;
        delay.record(name, null, markFresh: false);
      }
    }

    // A progressive AUTO restart can still be in flight at the deadline.
    // Settle the rows on time without detaching the restart or releasing the
    // measurement slot to the next sweep before cleanup.
    void expire() {
      if (!current() || returnedTags == pending.length) return;
      failure = 'deadline';
      unanswered(pending.map((entry) => entry.name));
    }

    // The sweep now owns the turn and is about to dispatch the first measurement request.
    // Whoever asked to be told on a real request (the tour's bolt) is told here, once the
    // queue has drained to this sweep — never while a previous sweep still occupies the core.
    onRequest?.call();
    read(delayRunMessageProvider.notifier).set('');
    final deadline = Timer(_sweepDeadline - watch.elapsed, expire);
    bool shouldStop() {
      if (!current()) {
        failure = 'cancelled';
        return true;
      }
      if (!deadline.isActive) return true;
      if (watch.elapsed < _sweepDeadline) return false;
      expire();
      return true;
    }

    try {
      for (var index = 0; index < pending.length; index += chunkWidth) {
        if (shouldStop()) break;
        final chunk = pending.skip(index).take(chunkWidth).toList();
        final budget = xraySweepBudget(
          algorithm,
          remaining: _sweepDeadline - watch.elapsed,
          batches:
              (pending.length - index + parallelWidth - 1) ~/ parallelWidth,
          rounds: (chunk.length + _sweepWorkers - 1) ~/ _sweepWorkers,
          maxTimeoutMs: _sweepTimeoutMs,
          minimum: Duration(seconds: desktop ? 12 : 45),
        );
        if (desktop) {
          while (desktopAnswers.length < _sweepDesktopProcesses &&
              nextDesktopIndex < pending.length) {
            final start = nextDesktopIndex;
            final batch = pending.skip(start).take(chunkWidth).toList();
            desktopAnswers[start] = DesktopXrayChild.measure(
              config: measure.config,
              tags: [for (final entry in batch) entry.tag],
              url: url,
              timeoutMs: budget.timeoutMs,
              processDeadline: budget.deadline,
            );
            nextDesktopIndex += chunkWidth;
          }
        }
        // The same sweep, asked of whichever core owns it: the phone runs it inside the app,
        // a desktop runs it in the child's own binary under the `measure` subcommand. One
        // implementation, one set of numbers.
        // The native call is bounded here as well: a measurement that never answers must not leave
        // the rows spinning for ever — the owner has to see either a number or a reason.
        final answer = system.isAndroid
            ? await portalRuntime
                  .startMeasure(
                    config: measure.config,
                    tags: jsonEncode([for (final entry in chunk) entry.tag]),
                    url: url,
                    timeoutMs: budget.timeoutMs,
                    limit: _sweepWorkers,
                  )
                  .timeout(
                    budget.deadline,
                    onTimeout: () => (
                      ok: false,
                      message:
                          'ядро не ответило за ${budget.deadline.inMilliseconds} мс',
                      rows: '',
                    ),
                  )
            : await desktopAnswers.remove(index)!;
        if (shouldStop()) break;
        if (!answer.ok) {
          failure = answer.message;
          commonPrint.log(
            'portal test: batch failed: $failure',
            logLevel: LogLevel.warning,
          );
          unanswered(chunk.map((entry) => entry.name));
          continue;
        }
        final rowError = measuredError(answer.rows);
        if (rowError.isNotEmpty) failure = rowError;
        final rows = parseMeasured(answer.rows);
        final byName = bestMeasured(chunk, rows);
        final byTag = {for (final row in rows) row.tag: row};
        for (final entry in chunk) {
          final row = byTag[entry.tag];
          if (row == null) continue;
          returnedTags++;
          if (row.delay == null && row.error.isNotEmpty) {
            commonPrint.log('portal delay ${entry.name}: ${row.error}');
          }
        }
        mergeBest(tally, byName);
        unanswered(chunk.map((entry) => entry.name));
        for (final name in byName.keys) {
          final value = tally[name];
          onMeasurement?.call(value);
          delay.record(name, value);
          if (value != null && counted.add(name)) measured++;
        }
        // AUTO switches the moment a batch names a faster eligible node —
        // before the sweep finishes, never waiting for the last row. The pick
        // is gated by the same sweep/mode/profile/algorithm fence the loop
        // itself checks, and serialized so two batches cannot restart the
        // child over each other.
        if (allowAutoPick &&
            read(appSettingProvider).portalXrayAutoSelectEnabled) {
          final freshWinners = {
            for (final name in byName.keys)
              if (tally[name] != null) name,
          };
          if (freshWinners.isNotEmpty) {
            await _progressiveXrayPick(read, servers, freshWinners, current);
          }
        }
      }
    } finally {
      deadline.cancel();
      // A cancellation can happen with other desktop rounds already running. Their owned
      // processes finish or are killed by measure's deadline before the sweep is released.
      await Future.wait(desktopAnswers.values);
      // Always: a spinner that outlives the run is a lie about work in progress.
      read(
        delayBusyProvider.notifier,
      ).removeAll([for (final entry in pending) entry.name]);
      await portalRuntime.stopMeasure();
      if (!current()) {
        failure = 'cancelled';
      } else if (measured == 0 && failure.isNotEmpty) {
        read(delayRunMessageProvider.notifier).set(failure);
      }
      // Nothing to clear: the identifier only grows, so a sweep that has been superseded can
      // never look current again.
      watch.stop();
      final coverage =
          'rows=${pending.length}/${measure.entries.length} measured=$measured '
          'visible=${visible.length} returned_tags=$returnedTags';
      commonPrint.log(
        'portal test: sweep $coverage kept_open=${wasRunning ? 'yes' : 'no'} '
        'duration_ms=${watch.elapsedMilliseconds}'
        '${failure.isEmpty ? '' : ' error=$failure'}',
      );
      unawaited(
        portalRuntime.noteTest(
          mode: 'global',
          raised: 'none',
          durationMs: watch.elapsedMilliseconds,
          stoppedAfter: false,
          detail: '$coverage${failure.isEmpty ? '' : ' error=$failure'}',
        ),
      );
    }
    // The run's own answer: how many rows got a number, whether it was
    // cancelled, and the last failure. A caller whose sweep measured nothing
    // at all reads this as a failure instead of guessing from the trail.
    return (
      measured: measured,
      cancelled: failure == 'cancelled',
      failure: failure,
    );
  });
}

/// The auto-ping period, chosen by the owner.
///
/// Short periods are a real cost on a VPN app — every node is asked in every period, and the
/// battery is the price — so the choices are bounded, and the sentence under them says why the
/// short ones are the expensive ones. Thirty seconds asks first on phones and in Simple/Xray
/// on either platform, so the dialog gets the owner's answer before it writes anything.
Future<void> _showAutoPingPeriod(BuildContext context, WidgetRef ref) async {
  final l10n = context.appLocalizations;
  final auto = ref.read(autoPingProvider.notifier);
  final beforePeriod = auto.current;
  final settings = ref.read(appSettingProvider);
  final simple =
      ref.read(patchClashConfigProvider.select((s) => s.mode)) == Mode.global;
  final beforeAlgorithm = simple
      ? settings.portalPingXrayAlgorithm
      : PingAlgorithm.native;
  // The mode and platform select the same stops used to resolve the stored period.
  final mobile = ref.read(autoPingMobileProvider);
  final tv = ref.read(autoPingTvProvider);
  final defaultInterval = Duration(
    seconds: autoPingDefaultSeconds(mobile: mobile, tv: tv),
  );
  final stops = autoPingStopsFor(mobile: mobile, simple: simple);
  // What "as in the subscription" would mean, read from the profile itself. That number is the
  // provider's, not ours: it is not one of the stops, it is not rounded to one, and the phone's
  // floor does not touch it — the groups that carry it are mihomo's, and the switch is only an
  // override of them.
  final subscriptionInterval = simple
      ? null
      : ref.read(subscriptionPingIntervalProvider).value;
  TutorialBus.fire(TutorialEvent.pingPeriodOpened);
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => _AutoPingPeriodDialog(
      simple: simple,
      mobile: mobile,
      tv: tv,
      stops: stops,
      defaultInterval: defaultInterval,
      subscriptionInterval: subscriptionInterval,
      initial: auto.current,
      algorithm: beforeAlgorithm,
      onAlgorithmChanged: (algorithm) {
        if (!simple) return;
        ref.read(tcpDelayProvider.notifier).cancelSweep();
        cancelMeasureProcesses();
        unawaited(portalRuntime.stopMeasure());
        ref
            .read(appSettingProvider.notifier)
            .update((s) => s.copyWith(portalPingXrayAlgorithm: algorithm));
      },
      onChanged: auto.apply,
      hints: (hold: l10n.autoPingHoldHint, battery: l10n.autoPingPeriodNote),
      onClose: () => Navigator.of(dialogContext).pop(),
    ),
  );
  TutorialBus.fire(TutorialEvent.pingPeriodClosed);
  if (!context.mounted) return;
  final currentPeriod = auto.current;
  final changed =
      beforeAlgorithm !=
          (simple
              ? ref.read(appSettingProvider).portalPingXrayAlgorithm
              : PingAlgorithm.native) ||
      beforePeriod.enabled != currentPeriod.enabled ||
      beforePeriod.interval != currentPeriod.interval ||
      beforePeriod.asInSubscription != currentPeriod.asInSubscription;
  if (!changed) return;

  if (!simple) {
    // RULES+OFF still keeps Mihomo warm without a TUN. An active core must
    // receive the new in-memory profile now, not at the next mode switch.
    if (!ref.read(initProvider) || ref.read(groupsProvider).isEmpty) return;
    try {
      final applied = await ref
          .read(setupActionProvider.notifier)
          .applyProfile(force: true);
      if (!applied) {
        ref.read(delayRunMessageProvider.notifier).set(l10n.delayFailed);
      }
    } catch (error) {
      commonPrint.log(
        'native interval reapply failed: $error',
        logLevel: LogLevel.warning,
      );
      ref.read(delayRunMessageProvider.notifier).set(l10n.delayFailed);
    }
    return;
  }
  _reapplyXrayAutoPing(ref);
}

void _reapplyXrayAutoPing(WidgetRef ref) {
  // Both the AUTO button and the interval dialog update the running child.
  final status = ref.read(portalStatusProvider);
  if ((status.active && status.owner == PortalOwner.xray) ||
      (system.isDesktop && DesktopXrayChild.running)) {
    unawaited(ref.read(setupActionProvider.notifier).reapplyPortalDocument());
  }
}

/// The period dialog: one slider with stops, one button for the subscription's own value.
///
/// A list of rows asked the owner to read a line per stop to answer one question; the slider
/// answers it where his thumb already is, and the value under it says what he chose. The
/// network mode adds "По умолчанию": pressed, it hands the number back to the subscription and
/// the slider goes grey, because then the number is not his to move until he moves it again.
///
/// The stops are handed in so the dialog and state use the same list for the mode and platform.
class _AutoPingPeriodDialog extends ConsumerStatefulWidget {
  const _AutoPingPeriodDialog({
    required this.simple,
    required this.algorithm,
    required this.onAlgorithmChanged,
    required this.mobile,
    required this.tv,
    required this.stops,
    required this.defaultInterval,
    required this.subscriptionInterval,
    required this.initial,
    required this.onChanged,
    required this.hints,
    required this.onClose,
  });

  final bool simple;
  final PingAlgorithm algorithm;
  final ValueChanged<PingAlgorithm> onAlgorithmChanged;

  /// Whether this is the phone's dialog, and so whether its shortest stop asks first.
  final bool mobile;

  /// Whether this is Android TV's dialog: 120 s default, never a battery warning.
  final bool tv;

  /// Off, then the periods this platform offers, shortest first.
  ///
  /// Zero is not on the scale — "as often as never" is the off stop, not a number a core would be
  /// asked to check every zero seconds.
  final List<Duration> stops;

  /// This platform's fresh/default period (phone 600 s, TV/desktop 120 s).
  final Duration defaultInterval;
  final Duration? subscriptionInterval;
  final AutoPingState initial;
  final void Function({
    bool? enabled,
    Duration? interval,
    bool? asInSubscription,
  })
  onChanged;
  final ({String hold, String battery}) hints;
  final VoidCallback onClose;

  @override
  ConsumerState<_AutoPingPeriodDialog> createState() =>
      _AutoPingPeriodDialogState();
}

class _AutoPingPeriodDialogState extends ConsumerState<_AutoPingPeriodDialog>
    with WidgetsBindingObserver {
  late PingAlgorithm _algorithm = widget.algorithm;
  late bool _enabled = widget.initial.enabled;
  late bool _default = widget.initial.asInSubscription && !widget.simple;
  late Duration _interval = widget.initial.interval;

  /// A question is on screen; further drags wait for its answer.
  bool _confirming = false;

  /// The OS's last answer about the power source. Unknown until the first
  /// read and never guessed: an unknown state is not treated as on battery.
  PowerStatus _power = const PowerStatus.unknown();
  Timer? _powerTimer;

  /// Whether the battery sentence and the 30-second question apply right now:
  /// phone yes, Android TV and stationary desktop no, laptop only on battery.
  bool get _batteryWarning => autoPingShowsBatteryWarning(
    mobile: widget.mobile,
    tv: widget.tv,
    hasBattery: _power.hasBattery,
    onBattery: _power.onBattery,
  );

  bool get _powerPollVisible {
    final visual = ref.read(portalWindowVisualProvider);
    if (!visual.visible) return false;
    if (isDesktopTargetPlatform) return true;
    return WidgetsBinding.instance.lifecycleState ==
            AppLifecycleState.resumed &&
        visual.focused;
  }

  void _syncPowerPoll() {
    if (!mounted) return;
    if (!_powerPollVisible) {
      _powerTimer?.cancel();
      _powerTimer = null;
      return;
    }
    if (_powerTimer != null) return;
    unawaited(_refreshPower());
    _powerTimer = Timer.periodic(autoPingPowerPollInterval, (_) {
      if (mounted && _powerPollVisible) unawaited(_refreshPower());
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ref.listenManual(portalWindowVisualProvider, (_, _) => _syncPowerPoll());
    _syncPowerPoll();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _syncPowerPoll();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _powerTimer?.cancel();
    super.dispose();
  }

  Future<void> _refreshPower() async {
    if (!_powerPollVisible) return;
    final read = ref.read(autoPingPowerStatusProvider);
    PowerStatus next;
    try {
      next = await read();
    } catch (_) {
      next = const PowerStatus.unknown();
    }
    if (!mounted || !_powerPollVisible) return;
    if (next != _power) {
      setState(() => _power = next);
    }
  }

  int get _stopIndex {
    final index = widget.stops.indexOf(_interval);
    return index < 0 ? 0 : index;
  }

  /// Where a number that is not a stop rests on the slider.
  ///
  /// The subscription's own period is often not one of them — it is the provider's number, not
  /// ours. The thumb has to sit somewhere while "По умолчанию" stands, so it sits on the nearest
  /// stop; the sentence under the slider is what names the number really in force.
  int _nearestStopIndex(Duration value) {
    var best = 0;
    for (var index = 1; index < widget.stops.length; index++) {
      final distance = (widget.stops[index] - value).abs();
      final bestDistance = (widget.stops[best] - value).abs();
      if (distance < bestDistance) best = index;
    }
    return best;
  }

  /// Off has its own stop to the left of the shortest interval.
  double get _value => !_enabled ? 0.0 : 1.0 + _stopIndex;

  double get _max => widget.stops.length.toDouble();

  /// Takes a stop from the slider, asking first when the platform wants an answer.
  ///
  /// Nothing is written before the answer: the state, the stored setting and the timer all stay
  /// on the previous period while the question is on screen. A rejected answer only closes the
  /// question; the slider keeps drawing the period that is still in force.
  void _chooseStop(int index) {
    final interval = widget.stops[index];
    final alreadyRunning = _enabled && !_default && _interval == interval;
    if (!alreadyRunning &&
        autoPingNeedsConfirmation(
          interval,
          mobile: widget.mobile,
          simple: widget.simple,
          tv: widget.tv,
          hasBattery: _power.hasBattery,
          onBattery: _power.onBattery,
        )) {
      unawaited(_askBeforeThirty(index));
      return;
    }
    _commitStop(index);
  }

  /// Applies one stop after the owner has answered, if an answer was required.
  Future<void> _askBeforeThirty(int index) async {
    _confirming = true;
    final accepted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (confirmContext) {
        final l10n = confirmContext.appLocalizations;
        return AlertDialog(
          scrollable: true,
          content: Text(l10n.autoPingThirtyConfirm),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(confirmContext).pop(false),
              child: Text(l10n.autoPingThirtyCancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(confirmContext).pop(true),
              child: Text(l10n.autoPingThirtyAccept),
            ),
          ],
        );
      },
    );
    if (!mounted) return;
    _confirming = false;
    if (accepted == true) _commitStop(index);
  }

  void _commitStop(int index) {
    setState(() {
      _default = false;
      _enabled = true;
      _interval = widget.stops[index];
    });
    widget.onChanged(
      enabled: true,
      interval: widget.stops[index],
      asInSubscription: false,
    );
  }

  /// The period that is actually in effect while "По умолчанию" stands.
  ///
  /// A subscription that names no interval does not leave the list untimed: mihomo's own default
  /// for a timed group is five minutes. The button must show that number — the owner cannot judge
  /// a word.
  Duration get _effectiveSubscriptionPeriod =>
      widget.subscriptionInterval ?? const Duration(minutes: 5);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.appLocalizations;
    final meta = AppTextStyle.footnote.of(context).copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    // While "По умолчанию" stands the thumb rests on the stop nearest the subscription's period,
    // so the control shows the number that is really in effect — even when that number is not one
    // of ours, which is the usual case.
    final value = _default
        ? 1.0 + _nearestStopIndex(_effectiveSubscriptionPeriod)
        : _value;
    return AlertDialog(
      contentPadding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      content: SizedBox(
        width: 320,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.autoPingPeriod, style: AppTextStyle.headline.of(context)),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () {
                    if (widget.simple) {
                      _commitStop(widget.stops.indexOf(widget.defaultInterval));
                    } else {
                      setState(() {
                        _default = true;
                        _enabled = true;
                      });
                      widget.onChanged(enabled: true, asInSubscription: true);
                    }
                  },
                  child: Text(l10n.autoPingDefault),
                ),
              ),
              Slider(
                value: value.clamp(0, _max).toDouble(),
                max: _max,
                divisions: _max.toInt(),
                // Always movable: touching it is how the owner takes the number back. While
                // "По умолчанию" stands the thumb sits on the subscription's own period, so the
                // control is never dead — and moving it is the whole act of overriding.
                onChanged: (next) {
                  if (_confirming) return;
                  if (next <= 0) {
                    setState(() {
                      _default = false;
                      _enabled = false;
                    });
                    widget.onChanged(enabled: false, asInSubscription: false);
                    return;
                  }
                  final index = (next - 1).round().clamp(
                    0,
                    widget.stops.length - 1,
                  );
                  _chooseStop(index);
                },
              ),
              Center(
                child: Text(
                  _default
                      ? (widget.subscriptionInterval == null
                            ? l10n.autoPingAsInSubscription
                            : _periodLabel(l10n, widget.subscriptionInterval!))
                      : (_enabled
                            ? _periodLabel(l10n, _interval)
                            : l10n.autoPingOff),
                  style: AppTextStyle.headline.of(context),
                ),
              ),
              const SizedBox(height: 12),
              Text(widget.hints.hold, style: meta),
              if (_batteryWarning) ...[
                const SizedBox(height: 6),
                Text(widget.hints.battery, style: meta),
              ],
              const SizedBox(height: 20),
              SegmentedControl<PingAlgorithm>(
                key: const ValueKey('ping-algorithm'),
                labelFontSize: 12,
                segments: [
                  (PingAlgorithm.beautiful, l10n.pingBeautiful),
                  (PingAlgorithm.normal, l10n.pingNormal),
                  (PingAlgorithm.native, l10n.pingTrue),
                ],
                value: _algorithm,
                onChanged: !widget.simple
                    ? null
                    : (value) {
                        setState(() => _algorithm = value);
                        widget.onAlgorithmChanged(value);
                      },
              ),
              const SizedBox(height: 12),
              Text(switch (_algorithm) {
                PingAlgorithm.beautiful => l10n.pingBeautifulDescription,
                PingAlgorithm.normal => l10n.pingNormalDescription,
                PingAlgorithm.native => l10n.pingTrueDescription,
              }, style: meta),
              if (_algorithm != PingAlgorithm.native) ...[
                const SizedBox(height: 8),
                Text(l10n.pingAlternativeWarning, style: meta),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: widget.onClose, child: Text(l10n.confirm)),
      ],
    );
  }
}

String _periodLabel(AppLocalizations l10n, Duration value) {
  // The app already carries the plural forms of these two units, and a minute-long period used to
  // read as "1 minutes" under the thumb — the first number a phone sees is exactly that one.
  if (value.inSeconds < 60) return l10n.secondsCount(value.inSeconds);
  if (value.inSeconds % 60 == 0) {
    return l10n.profileMinutesFigure(value.inMinutes);
  }
  // 90 s and 150 s are the halves: written as «1.5 min» rather than a mixed unit nobody reads.
  return l10n.profileMinutesFigure(value.inSeconds / 60);
}

/// How long a measurement stays good enough to skip.
///
/// Two minutes, not one: a node's reachability does not change in a minute, and a switch
/// back to the mode just left must not re-measure half the list it had just finished. What a
/// switch does is fill the gaps — only rows older than this are asked again.
const _delayFreshness = Duration(minutes: 2);

/// Tags per Android call. Six tags on four workers can require two rounds.
const _sweepChunk = 6;

/// A process handles exactly one round of four forced outbound dials.
const _sweepChunkDesktop = 4;
const _sweepDesktopProcesses = 4;

/// Full-proxy probes at a time inside one call: Incy's own default, and the pool above which
/// a handshake measures contention rather than the node.
const _sweepWorkers = 4;

const _sweepTimeoutMs = 8000;

/// The whole sweep, including all worker rounds and progressive picks.
const _sweepDeadline = Duration(seconds: 120);

/// The server names the list is drawing right now, for the sweep's log line.
///
/// The sweep itself measures every node — a number is a fact about the node, not about the
/// scroll position — and this only records how many of them the owner could see.
List<String> _visibleServerNames(ProviderReader read) {
  final filters = read(portalFiltersProvider);
  final group =
      read(portalChildRowsProvider)[portalChildRowsKey(
        read(currentProfileIdProvider),
        read(portalProfileSlotsProvider),
      )];
  final visible = portalGroupOfRows(group ?? const <PortalRow>[]);
  return [
    for (final proxy in visible.all)
      if (!filters.hidden.contains(proxy.name)) proxy.name,
  ];
}

/// Horizontal group filter. The chevrons are hints, not buttons: they say the strip
/// can be dragged and hide themselves once that direction is exhausted. A double tap
/// reveals an icon on every filter — a hidden trick, not a visible control.
class _GroupStrip extends ConsumerStatefulWidget {
  const _GroupStrip();

  @override
  ConsumerState<_GroupStrip> createState() => _GroupStripState();
}

class _GroupStripState extends ConsumerState<_GroupStrip> {
  final _controller = horizontalScrollController();
  final _viewportKey = GlobalKey();
  final _chipKeys = <String, GlobalKey>{};
  var _canBack = false;
  var _canForward = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_syncEdges);
    tourResetTiles.addListener(_resetTiles);
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncEdges());
  }

  @override
  void dispose() {
    _controller.removeListener(_syncEdges);
    tourResetTiles.removeListener(_resetTiles);
    _controller.dispose();
    super.dispose();
  }

  /// The tour swept the strip on its first page and now asks for the start back, so the page
  /// that points at the first tile finds it on screen again.
  void _resetTiles() {
    if (!mounted || !_controller.hasClients) return;
    _controller.animateTo(
      0,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  void _cycleDisplay() {
    AppHaptics.commit();
    final offset = _controller.hasClients ? _controller.offset : 0.0;
    ref.read(portalDisplayProvider.notifier).cycle();
    TutorialBus.fire(TutorialEvent.chipDoubleTapped);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_controller.hasClients) return;
      final max = _controller.position.maxScrollExtent;
      _controller.jumpTo(offset.clamp(0.0, max));
    });
  }

  /// Clears only the visual focus; routing and the selected group stay put.
  void _clearFilterFocus() {
    if (!mounted) return;
    if (ref.read(portalFilterFocusProvider) == null) return;
    ref.read(portalFilterFocusProvider.notifier).clear();
  }

  void _syncEdges() {
    if (!mounted || !_controller.hasClients) return;
    final position = _controller.position;
    final back = position.pixels > position.minScrollExtent + 1;
    final forward = position.pixels < position.maxScrollExtent - 1;
    if (back != _canBack || forward != _canForward) {
      setState(() {
        _canBack = back;
        _canForward = forward;
      });
    }
  }

  void _revealChip(String name) {
    if (!mounted || !_controller.hasClients || system.isTV) return;
    final chip = _chipKeys[name]?.currentContext?.findRenderObject();
    final viewport = _viewportKey.currentContext?.findRenderObject();
    if (chip is! RenderBox ||
        viewport is! RenderBox ||
        !chip.hasSize ||
        !viewport.hasSize) {
      return;
    }
    final center = chip.localToGlobal(
      Offset(chip.size.width / 2, 0),
      ancestor: viewport,
    );
    final position = _controller.position;
    final offset = (position.pixels + center.dx - viewport.size.width / 2)
        .clamp(position.minScrollExtent, position.maxScrollExtent);
    if ((offset - position.pixels).abs() < 1) return;
    _controller.animateTo(
      offset,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(portalCardChipScrollProvider, (previous, next) {
      if (next == null || system.isTV) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && ref.read(portalCardChipScrollProvider) == next) {
          _revealChip(next.$1);
        }
      });
    });
    final theme = Theme.of(context);
    // The strip picks which split-tunnel filter the network mode's list is drawn under, and
    // the filters come from the engine's own config. Without a usable engine format there are
    // no filters to pick — the strip says that instead of offering chips that choose nothing.
    final availability = ref.watch(portalAvailabilityProvider);
    if (!availability.engine.available) {
      return TapRegion(
        groupId: portalFilterFocusTapGroup,
        onTapOutside: (_) => _clearFilterFocus(),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Text(
            context.appLocalizations.engineFormatUnusable(
              _availabilityReason(
                context.appLocalizations,
                availability.engine,
              ),
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyle.footnote.of(context).copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ),
      );
    }
    final groups = ref.watch(portalDashboardGroupsProvider);
    final visibleNames = {for (final group in groups) group.name};
    _chipKeys.removeWhere((name, _) => !visibleNames.contains(name));
    final display = ref.watch(portalDisplayProvider);
    final selectedGroup = ref.watch(portalGroupProvider);
    final active = ref.watch(portalActiveGroupProvider);
    if (selectedGroup != null && active != null && selectedGroup != active) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || ref.read(portalGroupProvider) != selectedGroup) return;
        ref.read(portalGroupProvider.notifier).pick(active);
      });
    }
    final space = PortalSpaceScope.of(context);
    final bypassedNames = ref.watch(portalBypassProvider).keys.toSet();
    final pendingByGroup = ref.watch(portalPendingProvider);
    final hint = theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.7);
    return TapRegion(
      groupId: portalFilterFocusTapGroup,
      onTapOutside: (_) => _clearFilterFocus(),
      child: Row(
        crossAxisAlignment: system.isTV
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.center,
        children: [
        // A remote has no long press. Keep the shortcut beside the TV tiles.
        if (system.isTV)
          IconButton(
            tooltip: context.appLocalizations.filtersTitle,
            onPressed: () => _openPortals(context, ref, filters: true),
            icon: const GlyphIcon(AppGlyphs.eye, size: 20),
          ),
        Expanded(
          child: GestureDetector(
            key: _viewportKey,
            onDoubleTap: system.isTV ? null : _cycleDisplay,
            // Tapping the strip's own blank space clears only the visual
            // filter focus; the group/server-list selection never moves.
            onTap: system.isTV
                ? null
                : () => ref.read(portalFilterFocusProvider.notifier).clear(),
            child: NotificationListener<ScrollNotification>(
              onNotification: (notification) {
                if (notification is ScrollStartNotification) {
                  TutorialBus.fire(TutorialEvent.chipScrolled);
                } else if (notification is ScrollMetricsNotification) {
                  _syncEdges();
                }
                return false;
              },
              child: Builder(
                builder: (context) {
                  final tiles = <Widget>[
                    for (final (index, item) in groups.indexed)
                      Builder(
                        builder: (context) {
                          // A filter the panel already routes to DIRECT is a bypass by
                          // definition: it should look that way before anyone touches it.
                          // A hand-picked server wins over the panel's DIRECT at once:
                          // the chip colours the moment the user chooses, without
                          // waiting for the engine to confirm the route.
                          final picked = pendingByGroup[item.name] != null;
                          final bypassed =
                              bypassedNames.contains(item.name) ||
                              (_isBuiltinOutbound(item.now ?? '') && !picked);
                          void activate() {
                            HapticFeedback.selectionClick();
                            ref
                                .read(portalGroupProvider.notifier)
                                .pick(item.name);
                            // The tour counts a real state change, not a bare tap: a tile
                            // already on a server (or a default-DIRECT tile with no fallback)
                            // does not move. `activate` leaves no trace of a no-op, so read
                            // the optimistic pending pick and the engine's selectedMap on both
                            // sides of the call and fire only when one actually changed.
                            final pendingBefore = ref.read(
                              portalPendingProvider,
                            )[item.name];
                            final selectedBefore = ref.read(
                              selectedMapProvider,
                            )[item.name];
                            ref
                                .read(portalBypassProvider.notifier)
                                .activate(ref, item);
                            final pendingAfter = ref.read(
                              portalPendingProvider,
                            )[item.name];
                            final selectedAfter = ref.read(
                              selectedMapProvider,
                            )[item.name];
                            if (pendingAfter != pendingBefore ||
                                selectedAfter != selectedBefore) {
                              TutorialBus.fire(TutorialEvent.chipActivated);
                            }
                          }

                          void onTileTap() {
                            if (system.isTV) {
                              HapticFeedback.selectionClick();
                              ref
                                  .read(portalGroupProvider.notifier)
                                  .pick(item.name);
                              final bypass = ref.read(
                                portalBypassProvider.notifier,
                              );
                              if (bypassed) {
                                bypass.activate(ref, item);
                              } else {
                                bypass.deactivate(ref, item);
                              }
                              return;
                            }
                            // The tap/hold lesson opens with a selection: the first tap on a
                            // tile while that page is up only picks it, so the card can name
                            // the gesture that changes the filter the owner just chose —
                            // hold when it is on, tap when it is off. No route moves here,
                            // and the page does not count it. The next tap is the enable,
                            // exactly as it is outside the tour.
                            if (tutorialTileLesson.value &&
                                tutorialTilePicked.value?.name != item.name) {
                              HapticFeedback.selectionClick();
                              ref
                                  .read(portalGroupProvider.notifier)
                                  .pick(item.name);
                              ref
                                  .read(portalFilterFocusProvider.notifier)
                                  .select(item.name);
                              tutorialTilePicked.value = (
                                name: item.name,
                                on: !bypassed,
                              );
                              return;
                            }
                            // A first tap on an unselected filter only selects it: the chip
                            // highlights and the group is stored, but the route does not move.
                            // The next tap on that now-selected tile is the enable.
                            if (item.name != active) {
                              HapticFeedback.selectionClick();
                              ref
                                  .read(portalGroupProvider.notifier)
                                  .pick(item.name);
                              ref
                                  .read(portalFilterFocusProvider.notifier)
                                  .select(item.name);
                              return;
                            }
                            // A tap enables and never disables, on touch and on a desktop
                            // alike. Turning a filter off is the hold below. A tile already
                            // on a server is a no-op for the route: the repeated tap does not
                            // move it and the tour must not hear a state change that did not
                            // happen. The portal badge's focus belongs to the same tap: tapping
                            // the already focused filter clears only its badge. The strip
                            // tile remains selected, so the list's filter is still clear.
                            if (!bypassed) {
                              if (ref.read(portalFilterFocusProvider) ==
                                  item.name) {
                                ref
                                    .read(portalFilterFocusProvider.notifier)
                                    .clear();
                              } else {
                                ref
                                    .read(portalFilterFocusProvider.notifier)
                                    .select(item.name);
                              }
                              return;
                            }
                            if (ref.read(portalFilterFocusProvider) == item.name) {
                              ref.read(portalFilterFocusProvider.notifier).clear();
                            } else {
                              ref.read(portalFilterFocusProvider.notifier).select(item.name);
                            }
                            activate();
                          }

                          return KeyedSubtree(
                            // The tour points at the first tile it can find.
                            key: index == 0
                                ? tutorialKeys[TutorialTarget.chip]
                                : null,
                            child: Padding(
                              key: _chipKeys.putIfAbsent(item.name, GlobalKey.new),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 3,
                              ),
                              child: GestureDetector(
                                // One gesture set everywhere but the TV: tap enables, a hold
                                // disables, a double tap changes the layout.
                                // The visual chip must not consume the tile's taps itself.
                                behavior: HitTestBehavior.opaque,
                                onTap: onTileTap,
                                onDoubleTap: system.isTV ? null : _cycleDisplay,
                                // Tapping enables, holding disables: the same on touch and on
                                // a desktop. A TV switches with Select, so it has no hold.
                                onLongPress: system.isTV
                                    ? null
                                    : () {
                                        HapticFeedback.mediumImpact();
                                        // A hold that leaves the tile already DIRECT is a
                                        // no-op: the tour must not hear a state change that
                                        // did not happen.
                                        if (bypassed) return;
                                        ref
                                            .read(portalBypassProvider.notifier)
                                            .deactivate(ref, item);
                                        TutorialBus.fire(
                                          TutorialEvent.chipHeld,
                                        );
                                      },
                                child: IgnorePointer(
                                  child: Opacity(
                                    opacity: bypassed ? 0.45 : 1,
                                    child: ChoiceChip(
                                      backgroundColor: space
                                          ? theme.colorScheme.surfaceContainer
                                          : null,
                                      selectedColor: space
                                          ? theme.colorScheme.secondaryContainer
                                          : null,
                                      showCheckmark: false,
                                      // Three layouts, one row each: icon, icon+name, name.
                                      // Everything centres by construction.
                                      label: Builder(
                                        builder: (context) {
                                          // Three layouts: 0 icon · 1 icon+name · 2 name.
                                          final showIcon = display <= 1;
                                          final showName = display >= 1;
                                          final mark = SizedBox.square(
                                            dimension: 16,
                                            child: CommonTargetIcon(
                                              src: item.icon,
                                              fallback: GroupMonogram(
                                                item.name,
                                              ),
                                            ),
                                          );
                                          // A bypassed filter has no server on screen at all:
                                          // the user should see "nothing goes through here", not
                                          // the word DIRECT.
                                          // What the user just picked wins over what the engine
                                          // has confirmed: the chip must name the chosen server
                                          // in the same frame as the tap.
                                          final server = bypassed
                                              ? null
                                              : (picked
                                                    ? pendingByGroup[item.name]
                                                    : item.now);
                                          // Two storeys in every layout, all five of them: the filter on top,
                                          // the server it answers with underneath. The five layouts then
                                          // differ only in what the top storey carries — name, name+icon or the
                                          // icon alone — so a chip never changes its height when the owner
                                          // cycles the layout, and the answer is always in the same place.
                                          final top = <Widget>[
                                            if (showIcon) mark,
                                            if (showIcon && showName)
                                              const SizedBox(width: 6),
                                            if (showName)
                                              Flexible(
                                                child: Text(
                                                  item.name,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ),
                                          ];
                                          // No placeholder: a chip with no server simply has no second
                                          // line. A dash would be a value the engine never gave.
                                          final bottom =
                                              server == null ||
                                                  server == item.name
                                              ? null
                                              : server;
                                          return Column(
                                            mainAxisSize: MainAxisSize.min,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.center,
                                            children: [
                                              Row(
                                                mainAxisSize: MainAxisSize.min,
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                children: top.isEmpty
                                                    ? [mark]
                                                    : top,
                                              ),
                                              if (bottom != null) ...[
                                                const SizedBox(height: 1),
                                                _serverLabel(bottom, theme),
                                              ],
                                            ],
                                          );
                                        },
                                      ),
                                      selected: item.name == active,
                                      onSelected: (_) => onTileTap(),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                  ];
                  return system.isTV
                      ? Wrap(
                          key: tutorialKeys[TutorialTarget.chipStrip],
                          children: tiles,
                        )
                      : Stack(
                          alignment: Alignment.center,
                          children: [
                            ShaderMask(
                              blendMode: BlendMode.dstIn,
                              shaderCallback: (bounds) {
                                final fade = (26 / bounds.width).clamp(0.0, .45);
                                return LinearGradient(
                                  begin: AlignmentDirectional.centerStart,
                                  end: AlignmentDirectional.centerEnd,
                                  colors: [
                                    _canBack ? Colors.transparent : Colors.white,
                                    Colors.white, Colors.white,
                                    _canForward ? Colors.transparent : Colors.white,
                                  ],
                                  stops: [0, fade, 1 - fade, 1],
                                ).createShader(bounds, textDirection: Directionality.of(context));
                              },
                              child: SingleChildScrollView(
                                controller: _controller,
                                scrollDirection: Axis.horizontal,
                                key: tutorialKeys[TutorialTarget.chipStrip],
                                // Each tile already contributes 3 dp.
                                padding: const EdgeInsets.symmetric(horizontal: 13),
                                child: Row(children: tiles),
                              ),
                            ),
                            if (_canBack)
                              PositionedDirectional(start: 0, child: IgnorePointer(
                                child: GlyphIcon(AppGlyphs.chevronBack, size: 16, color: hint),
                              )),
                            if (_canForward)
                              PositionedDirectional(end: 0, child: IgnorePointer(
                                child: GlyphIcon(AppGlyphs.chevronForward, size: 16, color: hint),
                              )),
                          ],
                        );
                },
              ),
            ),
          ),
        ),
        if (system.isTV)
          IconButton(
            key: const ValueKey('tv-tile-appearance'),
            tooltip: context.appLocalizations.tutorialTitle4,
            onPressed: _cycleDisplay,
            icon: const GlyphIcon(AppGlyphs.palette, size: 18),
          ),
        ],
      ),
    );
  }

  Widget _serverLabel(String name, ThemeData theme) {
    final style = AppTextStyle.caption2.of(context).copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Text(
      name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
  }
}

/// The legacy palette's three traffic lights: fast, tolerable, bad.
// Theme-aware: the neon palette is right on the dark screen and unreadable on white.
Color _delayFast(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? const Color(0xFF00F5A0)
    : const Color(0xFF0E9F6E);
Color _delaySlow(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? const Color(0xFFFFC107)
    : const Color(0xFFB26A00);
Color _delayBad(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? const Color(0xFFFF4B6E)
    : const Color(0xFFB3261E);

Color _delayColor(BuildContext context, int? value) {
  if (value == null) {
    return Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFF7C8699)
        : const Color(0xFF5F6B7A);
  }
  if (value <= 0) return _delayBad(context); // timeout
  if (value <= 399) return _delayFast(context);
  if (value <= 1499) return _delaySlow(context);
  return _delayBad(context);
}

String sortLabelFor(BuildContext context, PortalSort sort) {
  final l10n = context.appLocalizations;
  return switch (sort) {
    PortalSort.subscription => l10n.sortAsSubscription,
    PortalSort.ping => l10n.sortByPing,
    PortalSort.alphabet => l10n.sortByName,
  };
}

/// Names whose measurement is in flight: their row shows a small turning indicator instead of a
/// dash, and it turns into the number when the answer arrives.
/// Why the last measurement did not run, in the words of whoever refused: the child's message,
/// the empty list, the deadline. Empty when the last run finished or is running.
final delayRunMessageProvider = NotifierProvider<DelayRunMessage, String>(
  DelayRunMessage.new,
);

class DelayRunMessage extends Notifier<String> {
  @override
  String build() => '';

  void set(String value) {
    if (state != value) state = value;
  }
}

/// Counts dashboard requests until the core answers. This is UI progress only:
/// neither this provider nor Flutter schedules or computes a Mihomo delay.
final nativeForceCountProvider = NotifierProvider<NativeForceCount, int>(
  NativeForceCount.new,
);

class NativeForceCount extends Notifier<int> {
  @override
  int build() => 0;

  void begin() => state++;
  void finish() {
    if (state > 0) state--;
  }
}

final delayBusyProvider = NotifierProvider<DelayBusyNotifier, Set<String>>(
  DelayBusyNotifier.new,
);

class DelayBusyNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() => const <String>{};

  void addAll(Iterable<String> names) => state = {...state, ...names};

  void remove(String name) => state = {...state}..remove(name);

  void removeAll(Iterable<String> names) =>
      state = {...state}..removeAll(names);

  void clear() => state = const <String>{};
}

String _delayText(int? value) {
  if (value == null) return '—';
  if (value <= 0) return '—';
  return '$value ms';
}

class _ServerRow extends ConsumerStatefulWidget {
  const _ServerRow({
    required this.group,
    required this.proxy,
    required this.selected,
    this.xrayServer,
  });

  final Group group;
  final Proxy proxy;
  final bool selected;

  /// The child's own configuration for this row, when the list is the child's: a tap then
  /// restarts the child on this node instead of asking the engine to change a proxy.
  final XrayServerConfig? xrayServer;

  @override
  ConsumerState<_ServerRow> createState() => _ServerRowState();
}

class _ServerRowState extends ConsumerState<_ServerRow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
    value: widget.selected ? 1 : 0,
  );

  @override
  void didUpdateWidget(_ServerRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selected != oldWidget.selected) {
      if (widget.selected) {
        _controller.forward(from: 0);
      } else {
        _controller.reverse();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final profileId = ref.watch(currentProfileIdProvider);
    final server = widget.xrayServer;
    final fullName = widget.proxy.name;
    bool? draftExcluded;
    if (server != null) {
      // Subscribe only to this row's draft exclusion bit. The foreground
      // overlay keeps Riverpod rebuilds live, while the separate visual/data
      // gate continues to pause traffic and decorative work.
      final draft = autoExclusionEditorProvider.select(
        (editor) => editor != null && editor.profileId == profileId
            ? editor.excluded.contains(fullName)
            : null,
      );
      ref.listen(draft, (_, _) => setState(() {}));
      draftExcluded = ref.read(draft);
    }
    final editing = draftExcluded != null;
    final excluded =
        draftExcluded ??
        (server != null &&
            portalAutoServerExcluded(
              ref.watch(appSettingProvider),
              profileId,
              server,
            ));
    final allGroups = ref.watch(groupsProvider);
    final byName = {for (final item in allGroups) item.name: item};
    String? resolve(String? name, [int depth = 0]) {
      if (name == null || depth > 6) return null;
      final next = byName[name];
      if (next == null) return name;
      return resolve(next.now, depth + 1);
    }

    final node = byName.containsKey(widget.proxy.name)
        ? resolve(widget.proxy.name)
        : null;
    // One row, one measurement: the child's server is timed by this process, the engine's is
    // the engine's own delay. Mixing the two is how the engine's rows read single-digit
    // milliseconds to Finland — that handshake went to the engine's fake-IP.
    // The child dials the outbound in its document, so a balancer row remains
    // measurable even though it has no single TCP endpoint.
    final measurable = widget.xrayServer != null;
    // Two cores, two maps: a row's number is read from the map of the core that produced it,
    // so a name present in both subscriptions can never show the other core's value.
    // The trail of the last measurements, newest first, from the core that produced them.
    // The engine's raw delay is a fallback with no history behind it.
    final history = measurable
        ? ref.watch(tcpDelayProvider)[widget.proxy.name]
        : ref.watch(engineDelayProvider)[widget.proxy.name];
    final fallbackDelay = measurable
        ? null
        : ref.watch(delayProvider(proxyName: node ?? widget.proxy.name));
    final color = excluded
        ? scheme.onSurfaceVariant.withValues(alpha: 0.48)
        : widget.selected
        ? scheme.onPrimaryContainer
        : scheme.onSurfaceVariant;
    // The protocol the badge reads: the chain looked up by name in the Xray document — the
    // engine's YAML carries only the bare protocol (`vless`, `hysteria2`), the chain lives in
    // the subscription's Xray body, which describes the same servers.
    final protocolChain = ref
        .watch(portalNoteIndexProvider)
        .when(
          data: (index) => index.protocolFor(widget.proxy.name),
          loading: () => '',
          error: (_, _) => '',
        );
    final protocolLabel = protocolChain.isNotEmpty
        ? protocolChain
        : widget.proxy.type;
    final space = PortalSpaceScope.of(context);
    void testSingleServer() {
      HapticFeedback.mediumImpact();
      // The tutorial counts the held row, not a network result that can arrive
      // much later. This callback is used by the TV row's test button too.
      TutorialBus.fire(TutorialEvent.pingRowHeld);
      if (measurable) {
        final server = widget.xrayServer;
        if (server != null) {
          unawaited(
            testDelayWithChild(
              ref.read,
              [server],
              wasRunning: ref.read(runTimeProvider) != null,
              force: true,
            ),
          );
        }
        return;
      }
      // One native core request, with no tunnel start/stop and no Dart sweep.
      unawaited(testDelayWithEngine(ref.read, [widget.proxy], force: true));
    }

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = Curves.easeOutCubic.transform(_controller.value);
        // The highlight arrives as a wave: a bright edge sweeps in from the left and
        // settles into the row's tint, so the eye can follow the switch.
        final sweep = widget.selected ? (1 - t) : 0.0;
        return Container(
          margin: const EdgeInsets.symmetric(vertical: 1),
          decoration: ShapeDecoration(
            shape: AppShape.all(10).copyWith(
              side: space
                  ? BorderSide(
                      color: scheme.primary.withValues(alpha: .07 + .56 * t),
                      width: .8,
                      strokeAlign: BorderSide.strokeAlignOutside,
                    )
                  : BorderSide.none,
            ),
            color: space
                ? Color.lerp(
                    scheme.surfaceContainer,
                    scheme.primaryContainer,
                    t,
                  )
                : scheme.primaryContainer.withValues(alpha: 0.16 + 0.84 * t),
          ),
          child: DecoratedBox(
            decoration: ShapeDecoration(
              shape: AppShape.all(10),
              gradient: sweep <= 0
                ? null
                : LinearGradient(
                    begin: Alignment(-1 + 2 * t, 0),
                    end: Alignment(0.4 + 2 * t, 0),
                    colors: [
                      scheme.primary.withValues(alpha: 0),
                      scheme.primary.withValues(alpha: 0.45 * sweep),
                      scheme.primary.withValues(alpha: 0),
                    ],
                  ),
            ),
            child: Material(type: MaterialType.transparency, child: child),
          ),
        );
      },
      // One tap picks the server; both facts about it are on the row at once, so nothing has
      // to be swapped and there is no second gesture to discover.
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        child: Builder(
          builder: (context) {
            final mark = editing
                // A muted checkbox cannot animate to a new value. Mount it
                // at the final check position on each draft change.
                ? KeyedSubtree(
                    key: ValueKey(excluded),
                    child: Checkbox(
                      key: ValueKey(
                        'portal-auto-checkbox-${widget.proxy.name}',
                      ),
                      value: !excluded,
                      onChanged: (_) => ref
                          .read(autoExclusionEditorProvider.notifier)
                          .toggle(fullName),
                    ),
                  )
                : widget.selected
                ? DecoratedBox(
                    decoration: BoxDecoration(
                      boxShadow: [
                        BoxShadow(
                          color: scheme.primary.withValues(alpha: 0.55),
                          blurRadius: 9,
                          spreadRadius: 1,
                        ),
                      ],
                    ),
                    child: SizedBox.square(
                      dimension: 20,
                      child: Image.asset(
                        'assets/images/portal_glyph.png',
                        width: 20,
                        height: 20,
                        color: scheme.primary,
                        colorBlendMode: BlendMode.srcIn,
                      ),
                    ),
                  )
                : GlyphIcon(AppGlyphs.proxies, size: 20, color: color);
            final metrics = Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                // The transport above the number it belongs to: the protocol chain is the
                // row's second line on the right and the measurement sits under it, the same
                // two-line shape the name and its note make on the left. A balancer row names
                // its transport too; its delay below already follows the fastest member.
                if (protocolLabel.trim().isNotEmpty) ...[
                  Text(
                    protocolLabel.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.caption2.of(context).copyWith(
                      color: space ? color : color.withValues(alpha: 0.75),
                      letterSpacing: .4,
                    ),
                  ),
                  const SizedBox(height: 1),
                ],
                // The number arrives the moment the answer does, not at the end of the whole
                // sweep: the spinner yields to the figure the instant one exists. A server that
                // answered with a timeout or never answered shows a cross, not a dash that could
                // also mean "still measuring". The spinner runs only while nothing has come back.
                Builder(
                  builder: (context) {
                    final busy =
                        ref.watch(
                          delayBusyProvider.select(
                            (busy) => busy.contains(widget.proxy.name),
                          ),
                        ) ||
                        (!measurable &&
                            ref.watch(nativeForceCountProvider) > 0);
                    // Newest first. While a measurement is in flight the last two completed
                    // values shift left and the spinner takes the newest slot; once it lands the
                    // value replaces the spinner. A timeout is a measurement too: a cross.
                    final values = history ?? const <int?>[];
                    Widget slot(int? value, double opacity) {
                      if (value != null && value > 0) {
                        return Text(
                          _delayText(value),
                          style: AppTextStyle.caption1.of(context, emphasized: true).copyWith(
                            color: _delayColor(
                              context,
                              value,
                            ).withValues(alpha: opacity),
                          ),
                        );
                      }
                      return GlyphIcon(
                        AppGlyphs.close,
                        size: 14,
                        color: _delayBad(context).withValues(alpha: opacity),
                      );
                    }

                    final pieces = <Widget>[];
                    void push(int? value, double opacity) {
                      pieces
                        ..add(slot(value, opacity))
                        ..add(const SizedBox(width: 3));
                    }

                    if (busy) {
                      if (values.length >= 2) push(values[1], 0.25);
                      if (values.isNotEmpty) push(values[0], 0.5);
                      pieces.add(
                        CommonCircleLoading(
                          size: 12,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      );
                    } else {
                      if (values.length >= 3) push(values[2], 0.25);
                      if (values.length >= 2) push(values[1], 0.5);
                      if (values.isNotEmpty) {
                        pieces.add(slot(values[0], 1));
                      } else if (fallbackDelay != null) {
                        pieces.add(slot(fallbackDelay, 1));
                      } else {
                        pieces.add(
                          Text('—', style: AppTextStyle.caption1.of(context)),
                        );
                      }
                    }
                    final valuesRow = Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: pieces,
                    );
                    return space
                        ? FittedBox(fit: BoxFit.scaleDown, child: valuesRow)
                        : valuesRow;
                  },
                ),
              ],
            );
            final row = ListTile(
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 8),
              leading: mark,
              // The title, then the panel's own note about the server — «только Gemini»,
              // «для ИИ» — under it, when the panel wrote one. A note is a fact about the node,
              // not part of its name: it is drawn small and muted, drops out when it would not
              // fit, and never joins the name the engine is asked to select.
              title: Builder(
                builder: (context) {
                  final head = node == null || node == fullName
                      ? fullName
                      : '$fullName · $node';
                  // The second line is the panel's comment and nothing else. The protocol is a
                  // different fact and sits with the measurement, where it is read together with
                  // the number: «какой протокол» and «сколько он отвечает» are one question.
                  // A row of the engine's list has no note of its own — its document does not
                  // carry one — so the note is looked up by name in the subscription's Xray
                  // document, which describes the same servers. The comment the owner sees in
                  // one list is therefore the comment in the other.
                  final own = _serverNote(widget.proxy);
                  final under = own.isNotEmpty
                      ? own
                      : ref
                            .watch(portalNoteIndexProvider)
                            .when(
                              data: (index) => index.noteFor(widget.proxy.name),
                              loading: () => '',
                              error: (_, _) => '',
                            );
                  final base = AppTextStyle.body.of(context, emphasized: widget.selected).copyWith(
                    color: excluded
                        ? color
                        : widget.selected
                        ? scheme.onPrimaryContainer
                        : null,
                  );
                  if (under.isEmpty) {
                    return EmojiText(
                      head,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: base,
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      EmojiText(
                        head,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: base,
                      ),
                      const SizedBox(height: 1),
                      Text(
                        under,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyle.caption2.of(context).copyWith(
                          color: excluded
                              ? color
                              : widget.selected
                              ? scheme.onPrimaryContainer.withValues(
                                  alpha: 0.75,
                                )
                              : scheme.onSurfaceVariant,
                          letterSpacing: 0,
                        ),
                      ),
                    ],
                  );
                },
              ),
              // Keep the same trailing column. At large text scales a long
              // protocol can otherwise consume the entire ListTile width.
              trailing: space
                  ? FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: (MediaQuery.sizeOf(context).width - 192)
                              .clamp(72.0, double.infinity),
                        ),
                        child: metrics,
                      ),
                    )
                  : metrics,
              onTap: () {
                HapticFeedback.selectionClick();
                if (editing) {
                  ref
                      .read(autoExclusionEditorProvider.notifier)
                      .toggle(fullName);
                  return;
                }
                final server = widget.xrayServer;
                if (server != null) {
                  // The simple portal's list is the child's, and a tap there is the child's
                  // business: keep the pick and restart the child on it. The engine is not asked
                  // to change a proxy it does not have — it has none in this mode.
                  final profileId = ref.read(currentProfileIdProvider);
                  unawaited(() async {
                    await ref.read(xrayServerSelectionProvider)(server);
                    if (!mounted ||
                        ref.read(currentProfileIdProvider) != profileId ||
                        ref.read(portalSelectionProvider).xray != server.name) {
                      return;
                    }
                    ref
                        .read(appSettingProvider.notifier)
                        .update(
                          (settings) => settings.copyWith(
                            portalXrayManualPicks: {
                              ...settings.portalXrayManualPicks,
                              portalProfileKey(profileId): server.name,
                            },
                          ),
                        );
                  }());
                  return;
                }
                // The filter the owner has chosen is the one this pick belongs to. A list drawn
                // from a fallback carries the rows of the subscription, not the name of a live
                // group, so the row's own group can be another filter than the one on screen —
                // and writing under it is how a server changed in a filter the owner never opened.
                final chosenGroup =
                    ref.read(portalActiveGroupProvider) ?? widget.group.name;
                // Picking a portal by hand is also the way out of a bypass: the filter stops
                // being grey, because it is no longer routed around the portal.
                ref.read(portalBypassProvider.notifier).forget(chosenGroup);
                ref
                    .read(portalPendingProvider.notifier)
                    .pick(chosenGroup, widget.proxy.name);
                // The engine answers for itself, and this is what the list shows when it has
                // nothing to say — a fresh start, or a return from the simple portal.
                ref
                    .read(portalSelectionProvider.notifier)
                    .pickRule(chosenGroup, widget.proxy.name);
                // A closed portal has no core to answer: the pick is stored for the start that
                // follows, which builds its document with this server already chosen. Asking the
                // engine now would fail and roll the pick back.
                final proxies = ref.read(proxiesActionProvider.notifier);
                if (ref.read(runTimeProvider) == null) {
                  proxies.storeSelection(
                    groupName: chosenGroup,
                    proxyName: widget.proxy.name,
                  );
                  return;
                }
                proxies.changeProxy(
                  groupName: chosenGroup,
                  proxyName: widget.proxy.name,
                );
              },
              // A long press answers the question a person actually has about one server: does
              // this one respond, and how fast — not what protocol it speaks, which is on the row
              // already.
              onLongPress: testSingleServer,
            );
            return system.isTV
                ? Row(
                    children: [
                      Expanded(child: row),
                      IconButton(
                        key: ValueKey('tv-server-test-${widget.proxy.name}'),
                        tooltip: context.appLocalizations.delayTest,
                        onPressed: testSingleServer,
                        icon: const GlyphIcon(AppGlyphs.bolt, size: 18),
                      ),
                    ],
                  )
                : row;
          },
        ),
      ),
    );
  }
}

/// The panel's note about one server, or an empty string when it wrote none.
///
/// Two sources, and both are the panel's own words: the engine document keeps it in
/// `serverDescription`, the Xray document in `meta.serverDescription`. A note that merely
/// repeats the server's name is not a note — the endpoint string the parser falls back to
/// (`host:port · vless`) is a fact about the transport, not a description of the server, and
/// showing it under every row would be noise dressed as information.
String _serverNote(Proxy proxy) {
  final note = (proxy.serverDescription ?? '').trim();
  if (note.isEmpty || note == proxy.name) return '';
  // `1.2.3.4:443 · vless` and `example.com:443 · trojan`: a host, a port and a protocol.
  if (RegExp(r'^[^\s·]+:\d+ · \S+$').hasMatch(note)) return '';
  return note;
}

/// Plan status and the provider's announcement in one card.
/// One small door in the subscription card: an icon anchored at the right edge, opening the
/// panel's own page.
class _PlanCardLink extends StatelessWidget {
  const _PlanCardLink({
    required this.icon,
    required this.tooltip,
    required this.url,
  });

  final Glyph icon;
  final String tooltip;
  final String url;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return IconButton(
      tooltip: tooltip,
      onPressed: () {
        HapticFeedback.selectionClick();
        unawaited(dialogs.openUrl(url));
      },
      visualDensity: VisualDensity.compact,
      iconSize: 18,
      constraints: const BoxConstraints.tightFor(width: 34, height: 34),
      padding: EdgeInsets.zero,
      color: theme.colorScheme.primary,
      icon: GlyphIcon(icon, size: 18),
    );
  }
}

class PortalPlanCard extends ConsumerWidget {
  const PortalPlanCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final profile = ref.watch(currentProfileProvider);
    final announcement = ref.watch(announcementProvider);
    // The panel's title is a sentence, not a name; the card shows the name.
    final name = profile == null
        ? ''
        : (profile.headers.displayName ??
              profile.headers.serviceName ??
              profile.realLabel);

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: theme.colorScheme.surfaceContainerHigh,
      shape: AppShape.md,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Facts on the left, the two doors anchored to the right edge: the card reads as one
            // block of text with an action rail, not as a list interrupted by buttons.
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: profile != null
                      ? Builder(
                          builder: (context) {
                            final facts = SubscriptionFacts.of(profile);
                            final meta = AppTextStyle.caption1.of(context).copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            );
                            final expiry = facts.expiry == '—'
                                ? '—'
                                : context.appLocalizations.expiresUntil(
                                    facts.expiry,
                                  );
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '$name ${facts.mark}'.trim(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyle.caption1.of(context, emphasized: true).copyWith(
                                    color: theme.colorScheme.onSurface,
                                  ),
                                ),
                                Wrap(
                                  spacing: 12,
                                  children: [
                                    Text(facts.traffic, style: meta),
                                    Text(expiry, style: meta),
                                  ],
                                ),
                              ],
                            );
                          },
                        )
                      : Text(
                          name,
                          style: AppTextStyle.caption1.of(context).copyWith(
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                ),
                if (profile != null &&
                    (profile.headers.webPageUrl != null ||
                        profile.headers.supportUrl != null))
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (profile.headers.webPageUrl != null)
                        _PlanCardLink(
                          icon: AppGlyphs.openExternal,
                          tooltip: context.appLocalizations.site,
                          url: profile.headers.webPageUrl!,
                        ),
                      if (profile.headers.supportUrl != null)
                        _PlanCardLink(
                          icon: AppGlyphs.support,
                          tooltip: context.appLocalizations.support,
                          url: profile.headers.supportUrl!,
                        ),
                    ],
                  ),
              ],
            ),
            if (announcement != null && announcement.isNotEmpty) ...[
              const SizedBox(height: 5),
              Divider(height: 1, color: theme.colorScheme.outlineVariant),
              const SizedBox(height: 5),
              Text(
                announcement,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyle.footnote.of(context).copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A reason the portal could not move, carried as a sentence the owner can read.
class _PortalSwitchFailure implements Exception {
  const _PortalSwitchFailure(this.reason);

  final String reason;

  @override
  String toString() => reason;
}

/// A switch already in flight **from this screen**. A second tap is dropped rather than
/// queued: two transactions over one portal can only end with the second undoing the first.
///
/// This is only the double-tap guard: the truth is the native coordinator's mutex and
/// generation, which also covers a start from Quick Settings, a revoke and a row tap that
/// never passed through here.
var _portalSwitching = false;

/// Moves the portal between the two modes as one transaction.
///
/// The steps are ordered, not parallel: close the portal, stop the previous core, move the
/// mode, ignite the portal again on the other core, and — returning to the network — wait
/// for the engine to have taken the profile its start pushed. Each step is something that
/// answered, so a failure can be caught where it happened; when one does, the previous mode
/// and core come back and the reason is shown. A switch that half happened would leave a
/// portal carrying nothing with nothing on screen to say why.
Future<void> _switchPortal(WidgetRef ref, {required bool toSimple}) async {
  if (_portalSwitching) return;
  // An in-flight native hand-over is not a lost tap: the target stays visible
  // while the coordinator and any outstanding measurement release the old core.
  // The actual stop below serializes with the native owner.
  // The mode that is not offered is refused before anything is torn down. Stopping the
  // running portal only to discover that the other mode cannot start leaves the owner with
  // nothing open and a rollback to read; the reason is the whole answer.
  final target = toSimple
      ? ref.read(portalAvailabilityProvider).xray
      : ref.read(portalAvailabilityProvider).engine;
  if (!target.available) {
    final reason = _availabilityReason(currentAppLocalizations, target);
    dialogs.showNotifier(
      toSimple
          ? currentAppLocalizations.portalModeUnavailable(reason)
          : target.reason == _networkSubscriptionNeededCode
          ? reason
          : currentAppLocalizations.engineFormatUnusable(reason),
      level: MessageLevel.warning,
    );
    return;
  }
  _portalSwitching = true;
  portalModeSwitchTarget.value = toSimple ? Mode.global : Mode.rule;
  portalModeSwitching.value = true;
  // The tap is zero for both measurements: the record writes click → `phase=active` from its
  // own hook, the screen writes click → rows once it has them.
  portalSwitchClock.begin(toSimple: toSimple);
  final setup = ref.read(setupActionProvider.notifier);
  final previousMode = ref.read(patchClashConfigProvider.select((s) => s.mode));
  final wasRunning = ref.read(runTimeProvider) != null;
  Object? intentAfterStop;
  try {
    // The old mode owns every frame of the closing iris. Stop its listener and
    // tunnel before changing the profile or mode that PortalStage paints.
    if (wasRunning) {
      portalClosedAtMs.value = DateTime.now().millisecondsSinceEpoch;
      if (!await setup.setRunning(false)) {
        throw const _PortalSwitchFailure('the portal did not stop');
      }
      intentAfterStop = setup.runIntent;
    }
    ref.read(tcpDelayProvider.notifier).cancelSweep();
    cancelMeasureProcesses();
    if (system.isAndroid) {
      await portalRuntime.stopMeasure();
      final stopped = await portalRuntime.close(reason: 'mode-switch');
      if (!stopped.ok) throw _PortalSwitchFailure(stopped.reason);
    } else if (system.isDesktop) {
      await DesktopXrayChild.stop();
    }
    if (wasRunning) {
      // The gateway's closing iris takes 1300 ms. Never show the new mode's
      // scene beneath it, even when both cores answer faster than the paint.
      final remaining =
          1300 -
          (DateTime.now().millisecondsSinceEpoch - portalClosedAtMs.value!);
      if (remaining > 0) {
        await Future<void>.delayed(Duration(milliseconds: remaining));
      }
    }
    // With the old portal fully off, select the other mode and its profile.
    if (toSimple) {
      final entered = await _enterSimplePortal(ref);
      if (!entered.ok) {
        throw _PortalSwitchFailure(
          entered.cancelled
              ? 'the switch to the portal was cancelled'
              : entered.reason,
        );
      }
    } else {
      // Restore the Network profile before opening any listeners. The last
      // applied config may still point to the stopped Simple child.
      final mode = await setup.pickMode(Mode.rule);
      if (!mode.ok) {
        throw _PortalSwitchFailure(
          mode.cancelled
              ? 'the switch to the network was cancelled'
              : mode.reason,
        );
      }
      final applied = await setup.applyProfile(force: true, silence: true);
      if (!applied) {
        throw const _PortalSwitchFailure('the engine refused the profile');
      }
    }
    if (wasRunning && identical(setup.runIntent, intentAfterStop)) {
      // A newer manual Start/Stop wins over this transaction. Otherwise ignite
      // only after the new mode and profile have been installed.
      portalOpenedAtMs.value = DateTime.now().millisecondsSinceEpoch;
      if (!await setup.setRunning(true)) {
        throw const _PortalSwitchFailure('the portal did not start again');
      }
    }
  } catch (error) {
    // The clock stops before the rollback: a switch that failed is reported as a failure, and
    // the rows the rollback brings back are not this switch's list.
    portalSwitchClock.end();
    await _rollBackPortal(
      ref,
      previousMode: previousMode,
      wasRunning: wasRunning,
    );
    _reportSwitchFailure(error);
  } finally {
    _portalSwitching = false;
    portalModeSwitchTarget.value = null;
    portalModeSwitching.value = false;
  }
}

/// Waits for the new owner to acknowledge the tunnel it was given, not for a config push.
///
/// `PortalRuntime.open` answers only after the owner has its own listener or tunnel and the
/// record has published `Active`; that is the whole of what a switch needs to know. The
/// applied inputs are a different question — whether the engine has taken the profile its
/// start pushed — and they are answered by a push that runs in the background. Waiting for
/// that here is what turned a two-hundred-millisecond hand-over into twelve seconds of empty
/// list, so it is not waited for: the record is read, and a record that does not name the
/// new owner within [_modeAckTimeout] is reported rather than turned into a rollback.
/// Puts the previous mode and the previous core back, best effort.
///
/// The rollback reads the same typed answers as the switch: a stop, a mode and a start are
/// only done when the core said so. Its own failure is logged rather than thrown — it must
/// not replace the reason the switch failed, which is what the owner needs to see.
Future<void> _rollBackPortal(
  WidgetRef ref, {
  required Mode previousMode,
  required bool wasRunning,
}) async {
  final setup = ref.read(setupActionProvider.notifier);
  try {
    if (system.isAndroid) {
      final stopped = await portalRuntime.close(reason: 'rollback');
      if (!stopped.ok && !stopped.cancelled) {
        throw _PortalSwitchFailure(
          'the portal core did not stop: ${stopped.reason}',
        );
      }
    }
    if (previousMode == Mode.global) {
      // The tunnel again, with the child on the node the profile still names.
      final entered = await _enterSimplePortal(ref);
      if (!entered.ok) {
        throw _PortalSwitchFailure(
          'the portal mode did not come back: ${entered.reason}',
        );
      }
    } else {
      final mode = await setup.pickMode(previousMode);
      if (!mode.ok) {
        throw _PortalSwitchFailure(
          'the network mode did not come back: ${mode.reason}',
        );
      }
    }
    if (wasRunning) {
      portalOpenedAtMs.value = DateTime.now().millisecondsSinceEpoch;
      if (!await setup.setRunning(true)) {
        throw const _PortalSwitchFailure('the portal did not start again');
      }
    }
  } catch (error) {
    commonPrint.log(
      'portal switch rollback failed: ${compactError(error)}',
      logLevel: LogLevel.error,
    );
  }
}

/// The failure as a sentence, in the app's own log and on the screen.
void _reportSwitchFailure(Object error) {
  final reason = error is _PortalSwitchFailure
      ? error.reason
      : compactError(error);
  commonPrint.log('portal switch failed: $reason', logLevel: LogLevel.error);
  dialogs.showNotifier(
    currentAppLocalizations.portalSwitchFailed(reason),
    level: MessageLevel.error,
  );
}
