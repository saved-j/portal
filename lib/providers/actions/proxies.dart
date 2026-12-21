part of '../action.dart';

class _DelayTestTarget {
  const _DelayTestTarget({
    required this.proxyName,
    required this.testUrl,
    required this.key,
  });

  final String proxyName;
  final String testUrl;
  final String key;
}

typedef _DelayTestBatch = ({List<Proxy> proxies, String? testUrl});

/// The URLTest group a Portals page bolt must health-check natively: a URLTest
/// filter, or a selector whose route resolves to one. Unlike the shade's
/// [shadeUrlTestGroupOf], a pinned URLTest is still returned: the native check
/// re-measures every member but never re-picks over the owner's manual pin (the
/// core preserves it, reporting measured=true repicked=false). The shade keeps
/// its own resolver that skips pinned groups, because the shade re-picks the
/// fastest member and must not touch a pin.
String? _nativeUrlTestGroupOf(
  String groupName,
  List<Group> groups,
  Map<String, String> selectedMap,
) {
  final visited = <String>{};
  var name = groupName;
  while (name.isNotEmpty && visited.add(name)) {
    final group = groups.getGroup(name);
    if (group == null) return null;
    if (group.type == GroupType.URLTest) return group.name;
    if (group.type != GroupType.Selector) return null;
    final next = group.getCurrentSelectedName(selectedMap[name] ?? '');
    if (next.isEmpty) return null;
    name = next;
  }
  return null;
}

/// The switches of one group still waiting on the Core.
class _PendingPicks {
  _PendingPicks(this.confirmed);

  /// The latest pick the Core accepted, in the order they were made.
  String confirmed;
  int confirmedIntent = 0;
  int failedIntent = 0;
  int count = 0;
}

class _DelayTestJob {
  _DelayTestJob(Iterable<String> keys, this.timeout) : held = keys.toSet();

  final Set<String> held;
  final Duration timeout;
  final Set<String> startedOnDispatch = {};
  bool cancelled = false;
}

@Riverpod(keepAlive: true)
class ProxiesAction extends _$ProxiesAction {
  CoreController get _core => ref.read(coreHandlerProvider);

  final TaskPool _delayTestPool = TaskPool(maxConcurrentDelayTests);

  /// The Core answers a test within twice its timeout; a null that took this
  /// long is the RPC guard giving up on a Core that went silent.
  @visibleForTesting
  Duration silentCoreAfter = delayTestGuardDuration;

  final List<_DelayTestJob> _delayTestJobs = [];

  final List<Delay> _bufferedDelays = [];

  final List<String> _bufferedStarts = [];

  final List<String> _bufferedFinishes = [];

  final Set<int> _firstGroupToUnfold = {};

  Timer? _delayFlushTimer;

  final Map<(int?, String), String> _pendingSelectedRollback = {};

  /// A failed switch rolls back only while no later pick was made in its group.
  final Map<(int?, String), int> _selectionIntents = {};

  final Map<(int?, String), _PendingPicks> _pendingPicks = {};

  final Map<String, int> _changingGroups = {};

  var _settledChanges = 0;

  var _groupRefreshes = 0;

  @override
  void build() {
    ref.onDispose(() => _delayFlushTimer?.cancel());
    ref.listen(coreStatusProvider, (_, next) {
      if (next != CoreStatus.connected) {
        cancelDelayTests();
      }
    });
  }

  void cancelDelayTests() {
    for (final job in _delayTestJobs) {
      job.cancelled = true;
      job.held.clear();
    }
    _delayFlushTimer?.cancel();
    _delayFlushTimer = null;
    _bufferedDelays.clear();
    _bufferedStarts.clear();
    _bufferedFinishes.clear();
    ref.read(pendingDelayTestsProvider.notifier).clear();
  }

  void _scheduleDelayFlush() {
    _delayFlushTimer ??= Timer(renderThrottleDuration, _flushDelayResults);
  }

  void _flushDelayResults() {
    _delayFlushTimer?.cancel();
    _delayFlushTimer = null;
    if (_bufferedDelays.isNotEmpty) {
      final delays = List.of(_bufferedDelays);
      _bufferedDelays.clear();
      ref.read(delayDataSourceProvider.notifier).setDelays(delays);
    }
    if (_bufferedStarts.isNotEmpty || _bufferedFinishes.isNotEmpty) {
      final started = List.of(_bufferedStarts);
      final finished = List.of(_bufferedFinishes);
      _bufferedStarts.clear();
      _bufferedFinishes.clear();
      ref
          .read(pendingDelayTestsProvider.notifier)
          .apply(started: started, finished: finished);
    }
  }

  void updateGroupsDebounce([Duration? duration]) {
    debouncer.call(FunctionTag.updateGroups, updateGroups, duration: duration);
  }

  void changeProxyDebounce(String groupName, String proxyName) {
    final profileId = ref.read(currentProfileIdProvider);
    _newSelectionIntent(profileId, groupName);
    _pendingSelectedRollback.putIfAbsent((
      profileId,
      groupName,
    ), () => _currentSelectedName(groupName));
    ref
        .read(profilesActionProvider.notifier)
        .updateCurrentSelectedMap(groupName, proxyName);
    debouncer.call((FunctionTag.changeProxy, profileId, groupName), (
      String groupName,
      String proxyName,
    ) async {
      // A switch away applies the profile with this pick already stored.
      if (profileId != ref.read(currentProfileIdProvider)) {
        _pendingSelectedRollback.remove((profileId, groupName));
        return;
      }
      await changeProxy(groupName: groupName, proxyName: proxyName);
      updateGroupsDebounce();
    }, args: [groupName, proxyName]);
  }

  /// Stores a server pick without asking the engine.
  ///
  /// A closed portal has no core to answer `changeProxy`, and asking it anyway fails and rolls
  /// the pick back — which is why a pick made while the portal was off looked like it did
  /// nothing. The pick belongs to the profile: it is what the next start builds the document
  /// from, so storing it is the whole job.
  void storeSelection({required String groupName, required String proxyName}) {
    final profileId = ref.read(currentProfileIdProvider);
    ref
        .read(profilesActionProvider.notifier)
        .updateCurrentSelectedMap(groupName, proxyName);
    _storeSelection(profileId, groupName, proxyName);
  }

  void _storeSelection(int? profileId, String groupName, String proxyName) {
    if (profileId == null) return;
    ref
        .read(profilesProvider.notifier)
        .updateProfile(
          profileId,
          (profile) => profile.copyWith(
            selectedMap: {...profile.selectedMap, groupName: proxyName},
          ),
        );
  }

  int _newSelectionIntent(int? profileId, String groupName) =>
      _selectionIntents.update(
        (profileId, groupName),
        (intent) => intent + 1,
        ifAbsent: () => 1,
      );

  String _currentSelectedName(String groupName) {
    return ref.read(currentProfileProvider)?.selectedMap[groupName] ?? '';
  }

  Future<void> updateGroups() async {
    var asked = const <String, String>{};
    var settled = _settledChanges;
    final refresh = ++_groupRefreshes;
    final profileId = ref.read(currentProfileIdProvider);
    final pushes = ref.read(setupActionProvider.notifier).pushes;
    try {
      final snapshot = await retry<({List<Group> groups, ProxiesData raw})>(
        task: () async {
          final sortType = ref.read(
            proxiesStyleSettingProvider.select((state) => state.sortType),
          );
          final delayMap = ref.read(delayDataSourceProvider);
          final testUrl = ref.read(
            appSettingProvider.select((state) => state.testUrl),
          );
          final selectedMap = ref.read(
            currentProfileProvider.select((state) => state?.selectedMap ?? {}),
          );
          asked = selectedMap;
          settled = _settledChanges;
          try {
            return await _core.getProxiesGroupsWithRaw(
              selectedMap: selectedMap,
              sortType: sortType,
              delayMap: delayMap,
              defaultTestUrl: testUrl,
            );
          } catch (e) {
            commonPrint.log(
              'updateGroups error: $e',
              logLevel: coreFailureLogLevel(e),
            );
            return (
              groups: const <Group>[],
              raw: ProxiesData(all: const [], proxies: const {}),
            );
          }
        },
        retryIf: (res) => res.groups.isEmpty,
      );
      final groups = snapshot.groups;
      // A later refresh, or the apply that follows a profile switch, has the
      // groups to show.
      if (refresh != _groupRefreshes ||
          profileId != ref.read(currentProfileIdProvider)) {
        return;
      }
      ref.read(groupsProvider.notifier).value = groups;
      if (profileId == ref.read(currentProfileIdProvider)) {
        _unfoldFirstGroupOf(profileId);
        _rememberFallbacks(profileId, groups, snapshot.raw);
      }
      await _dropLostPins(
        groups,
        asked,
        settled: settled,
        profileId: profileId,
        pushes: pushes,
      );
    } catch (e) {
      // The Core failure path already runs inside the retry task above; a
      // throw here only means ref.read hit a disposed container or the
      // groupsProvider write itself failed.
      commonPrint.log(
        'updateGroups failed: $e',
        logLevel: coreFailureLogLevel(e),
      );
    }
  }

  /// Fills each filter's saved fallback, without touching any route.
  ///
  /// The fallback is derived from the SAME raw snapshot [updateGroups] just fetched — in its
  /// ORIGINAL member order, before the name/latency sort the UI applies — so toggling the sort
  /// or a delay never moves it, and no second core RPC can mix generations. It follows the
  /// filter's first url-test member on every refresh: a reorder or a dropped member both move
  /// it to the current first member, deterministically. It writes only the fallback slot,
  /// never the picks and never the engine's selection, so a filter sitting on DIRECT stays on
  /// DIRECT.
  void _rememberFallbacks(int? profileId, List<Group> groups, ProxiesData raw) {
    if (profileId == null ||
        groups.isEmpty ||
        profileId != ref.read(currentProfileIdProvider)) {
      return;
    }
    var settings = ref.read(appSettingProvider);
    var changed = false;
    for (final group in groups) {
      final fallback = portalFallbackForRaw(raw, group.name);
      if (fallback == null) continue;
      if (portalRuleFallbackFor(settings, profileId, group.name) == fallback) {
        continue;
      }
      settings = withPortalRuleFallback(settings, profileId, group.name, fallback);
      changed = true;
    }
    if (changed) {
      ref.read(appSettingProvider.notifier).update((_) => settings);
    }
  }

  /// mihomo forgets a Fallback pin once its node fails a check. A read that
  /// overlapped a push, a profile switch or a pick of the user's proves nothing.
  Future<void> _dropLostPins(
    List<Group> groups,
    Map<String, String> asked, {
    required int settled,
    required int? profileId,
    required int pushes,
  }) async {
    final setup = ref.read(setupActionProvider.notifier);
    if (!await setup.inputsApplied() ||
        pushes != setup.pushes ||
        settled != _settledChanges ||
        profileId != ref.read(currentProfileIdProvider)) {
      return;
    }
    final profilesAction = ref.read(profilesActionProvider.notifier);
    for (final group in groups) {
      final pin = asked[group.name] ?? '';
      if (!group.type.isComputedSelected ||
          group.fixed != '' ||
          pin.isEmpty ||
          _pendingSelectedRollback.containsKey((profileId, group.name)) ||
          _changingGroups.containsKey(group.name) ||
          _currentSelectedName(group.name) != pin) {
        continue;
      }
      profilesAction.updateCurrentSelectedMap(group.name, '');
    }
  }

  void updateCurrentGroupName(String groupName) {
    final profile = ref.read(currentProfileProvider);
    if (profile == null || profile.currentGroupName == groupName) return;
    ref
        .read(profilesProvider.notifier)
        .put(profile.copyWith(currentGroupName: groupName));
  }

  void updateCurrentUnfoldSet(Set<String> value) {
    final currentProfile = ref.read(currentProfileProvider);
    if (currentProfile == null) return;
    ref
        .read(profilesProvider.notifier)
        .put(currentProfile.copyWith(unfoldSet: value));
  }

  /// A profile just added opens on its first group; the folds after that
  /// are the user's.
  void unfoldFirstGroupOnce(int profileId) =>
      _firstGroupToUnfold.add(profileId);

  void _unfoldFirstGroupOf(int? profileId) {
    if (!_firstGroupToUnfold.contains(profileId)) return;
    final first = ref.read(visibleGroupsStateProvider).value.firstOrNull;
    if (first == null) return;
    _firstGroupToUnfold.remove(profileId);
    updateCurrentUnfoldSet({...ref.read(unfoldSetProvider), first.name});
  }

  void setShownGroupsUnfolded(bool unfold) {
    final shown = ref
        .read(proxiesListStateProvider)
        .groups
        .map((group) => group.name);
    final current = ref.read(unfoldSetProvider);
    updateCurrentUnfoldSet(
      unfold ? {...current, ...shown} : current.difference(shown.toSet()),
    );
  }

  void setDelay(Delay delay) {
    _bufferedDelays.add(delay);
    _scheduleDelayFlush();
  }

  /// Re-applies what the owner picked in the rules list.
  ///
  /// The engine starts on the selection its own document carries, and that document is built
  /// from the subscription, not from the list the owner arranged — so after every start (a
  /// launch, a mode switch, a subscription update) the picks are sent again. Without this a
  /// filter's server comes back as the panel's first one and the owner's choice looks lost.
  ///
  /// Nothing is drawn here: a group that already runs the pick answers with the same name, and
  /// a group that is gone from the new config answers null. Neither is an error, so none of it
  /// is reported to the owner.
  Future<void> restorePicks() async {
    final profileId = ref.read(currentProfileIdProvider);
    final picks = ref.read(selectedMapProvider);
    await Future.wait([
      for (final MapEntry(key: groupName, value: proxyName) in picks.entries)
        if (proxyName.isNotEmpty) _restorePick(profileId, groupName, proxyName),
    ]);
  }

  Future<void> _restorePick(
    int? profileId,
    String groupName,
    String proxyName,
  ) async {
    final String? running;
    try {
      running = await _core.groupPick(groupName);
    } catch (error) {
      commonPrint.log(
        'restore $groupName -> $proxyName skipped: $error',
        logLevel: coreFailureLogLevel(error),
      );
      return;
    }
    if (running == null ||
        running == proxyName ||
        profileId != ref.read(currentProfileIdProvider)) {
      return;
    }
    await changeProxy(
      groupName: groupName,
      proxyName: proxyName,
      reportFailure: false,
    );
  }

  /// A pick made while an apply ran may have reached the groups it replaced,
  /// or been overwritten by the [applied] selection it carried.
  Future<void> resendPicksSince(Map<String, String> applied) async {
    final profileId = ref.read(currentProfileIdProvider);
    final picks = ref.read(selectedMapProvider);
    await Future.wait([
      for (final MapEntry(key: groupName, value: proxyName) in picks.entries)
        if (applied[groupName] != proxyName)
          _resendPick(profileId, groupName, proxyName),
    ]);
  }

  Future<void> _resendPick(
    int? profileId,
    String groupName,
    String proxyName,
  ) async {
    final key = (profileId, groupName);
    final String? running;
    try {
      running = await _core.groupPick(groupName);
    } catch (error) {
      commonPrint.log(
        'resend $groupName -> $proxyName skipped: $error',
        logLevel: coreFailureLogLevel(error),
      );
      return;
    }
    // Gone from the new config, run already, or picked again since.
    if (running == null ||
        running == proxyName ||
        profileId != ref.read(currentProfileIdProvider) ||
        ref.read(selectedMapProvider)[groupName] != proxyName ||
        _pendingSelectedRollback.containsKey(key)) {
      return;
    }
    _pendingSelectedRollback[key] = running;
    await changeProxy(
      groupName: groupName,
      proxyName: proxyName,
      reportFailure: false,
    );
  }

  Future<void> changeProxy({
    required String groupName,
    required String proxyName,
    bool reportFailure = true,
  }) async {
    final profilesAction = ref.read(profilesActionProvider.notifier);
    final profileId = ref.read(currentProfileIdProvider);
    final key = (profileId, groupName);
    // A pick still in its debounce is older than this one, from the tray say.
    debouncer.cancel((FunctionTag.changeProxy, profileId, groupName));
    final rollbackName =
        _pendingSelectedRollback.remove(key) ?? _currentSelectedName(groupName);
    final intent = _newSelectionIntent(profileId, groupName);
    // Rolling back to the pick before this one would keep a pick the Core
    // may refuse as well.
    final picks = _pendingPicks.putIfAbsent(
      key,
      () => _PendingPicks(rollbackName),
    );
    picks.count++;
    profilesAction.updateCurrentSelectedMap(groupName, proxyName);
    final ChangeProxyResult result;
    _changingGroups.update(groupName, (count) => count + 1, ifAbsent: () => 1);
    try {
      result = await _switchProxy(groupName, proxyName);
      if (result.message.isNotEmpty) {
        throw MessageException(result.message);
      }
      // Before finally, which may hand the confirmed pick to a debounced one.
      if (intent > picks.confirmedIntent) {
        picks
          ..confirmed = proxyName
          ..confirmedIntent = intent;
        // The pick made after this one failed and rolled back past it.
        if (_selectionIntents[key] == picks.failedIntent) {
          _storeSelection(profileId, groupName, proxyName);
        }
      }
    } catch (error) {
      commonPrint.log(
        'changeProxy($groupName -> $proxyName) failed: $error',
        logLevel: coreFailureLogLevel(error),
      );
      if (_selectionIntents[key] != intent) return;
      picks.failedIntent = intent;
      _storeSelection(profileId, groupName, picks.confirmed);
      // An automatic re-apply answers the engine, not a tap: a refusal there
      // stays in the log instead of greeting the owner before they touched
      // anything.
      if (reportFailure) {
        dialogs.showNotifier(
          currentAppLocalizations.changeProxyFailedTip,
          level: MessageLevel.error,
        );
      }
      return;
    } finally {
      if (--picks.count == 0) {
        _pendingPicks.remove(key);
        // A pick still in its debounce captured this one, not what the Core runs.
        if (_pendingSelectedRollback.containsKey(key)) {
          _pendingSelectedRollback[key] = picks.confirmed;
        }
      }
      if (_changingGroups.update(groupName, (count) => count - 1) == 0) {
        _changingGroups.remove(groupName);
      }
      _settledChanges++;
    }
    if (!result.changed) {
      return;
    }
    try {
      await _dropConnections();
    } catch (error) {
      commonPrint.log(
        'changeProxy($groupName -> $proxyName) connection reset failed: $error',
        logLevel: coreFailureLogLevel(error),
      );
      // The switch itself did apply; what is stale is the sockets opened on the old node.
      // Left in the log alone the user is told nothing and believes the new server already
      // carries the connections, so say it — and leave the drop one tap away.
      dialogs.showNotifier(
        currentAppLocalizations.connectionsNotReset,
        level: MessageLevel.warning,
        actionState: MessageActionState(
          actionText: currentAppLocalizations.retry,
          action: () => unawaited(_retryDropConnections()),
        ),
      );
    }
  }

  /// Drops the live connections again after a failed reset: the choice is applied, the old
  /// sockets have not followed it.
  Future<void> _retryDropConnections() async {
    try {
      await _dropConnections();
    } catch (error) {
      commonPrint.log(
        'connection reset retry failed: $error',
        logLevel: coreFailureLogLevel(error),
      );
      dialogs.showNotifier(
        currentAppLocalizations.connectionsNotReset,
        level: MessageLevel.warning,
      );
    }
  }

  Future<void> _dropConnections() async {
    if (ref.read(appSettingProvider).closeConnections) {
      await _core.closeConnections();
    } else {
      await _core.resetConnections();
    }
  }

  /// The Core may make a switch and lose the frame carrying its answer, so
  /// an unanswered one asks what the group runs before it counts as failed.
  Future<ChangeProxyResult> _switchProxy(
    String groupName,
    String proxyName,
  ) async {
    try {
      return await _core.changeProxy(
        ChangeProxyParams(groupName: groupName, proxyName: proxyName),
      );
    } on CoreMethodException catch (error) {
      if (error.code != 'no_response') rethrow;
      if (await _core.groupPick(groupName) == proxyName) {
        return const ChangeProxyResult(changed: true);
      }
      rethrow;
    }
  }

  Future<String> updateProvider(
    ExternalProvider provider, {
    bool showLoading = false,
  }) async {
    final operation = showLoading
        ? ref
              .read(updatingKeysProvider.notifier)
              .start(provider.updatingKey, scope: UpdatingScope.core)
        : null;
    try {
      final clashProvidersAction = ref.read(
        clashProvidersActionProvider.notifier,
      );
      final ruleSet = await clashProvidersAction.remoteProviderOf(provider);
      if (ruleSet != null && !await clashProvidersAction.syncRemote(ruleSet)) {
        return '';
      }
      final message = await _core.updateExternalProvider(
        providerName: provider.name,
      );
      if (message.isNotEmpty) return message;
      ref
          .read(providersProvider.notifier)
          .setProvider(await _core.getExternalProvider(provider.name));
      return '';
    } finally {
      if (operation != null) {
        ref
            .read(updatingKeysProvider.notifier)
            .stop(provider.updatingKey, operation);
      }
    }
  }

  Future<String> sideLoadExternalProvider(
    ExternalProvider provider,
    String data, {
    bool showLoading = false,
  }) async {
    final operation = showLoading
        ? ref
              .read(updatingKeysProvider.notifier)
              .start(provider.updatingKey, scope: UpdatingScope.core)
        : null;
    try {
      final message = await _core.sideLoadExternalProvider(
        providerName: provider.name,
        path: provider.path ?? '',
        type: provider.type,
        data: data,
      );
      if (message.isNotEmpty) return message;
      ref
          .read(providersProvider.notifier)
          .setProvider(await _core.getExternalProvider(provider.name));
      return '';
    } finally {
      if (operation != null) {
        ref
            .read(updatingKeysProvider.notifier)
            .stop(provider.updatingKey, operation);
      }
    }
  }

  Future<void> addToLocalProxies(String proxyName) async {
    final appLocalizations = currentAppLocalizations;
    final definition = await _core.getProxyDefinition(proxyName);
    if (definition == null) {
      throw MessageException(
        appLocalizations.customIssueMissingProxies(proxyName),
      );
    }
    final (proxies, groupNames) = await (
      database.customProxiesDao.query().get(),
      database.proxyGroupsDao.names().get(),
    ).wait;
    final (:name, :added) = importProxy(
      definition,
      existing: [for (final proxy in proxies) proxy.definition],
      groupNames: groupNames.toSet(),
    );
    if (added == null) {
      dialogs.showNotifier(appLocalizations.alreadyInLocalProxies(name));
      return;
    }
    final order = indexing.generateKeyBetween(
      proxies.map((proxy) => proxy.order).nonNulls.lastOrNull,
      null,
    );
    await database.customProxies.put(
      CustomProxy.fromDefinition(added).copyWith(order: order).toCompanion(),
    );
    dialogs.showNotifier(appLocalizations.addedToLocalProxies(name));
  }

  Future<void> proxyDelayTest(Proxy proxy, [String? testUrl]) {
    return _runDelayTests([
      (proxies: [proxy], testUrl: testUrl),
    ]);
  }

  Future<void> delayTest(List<Proxy> proxies, [String? testUrl]) async {
    await _runDelayTests([(proxies: proxies, testUrl: testUrl)]);
    ref.read(sortNumProvider.notifier).add();
  }

  Future<void> delayTestGroups(List<Group> groups) async {
    if (ref.read(patchClashConfigProvider).mode == Mode.rule) {
      // Tray and hotkey requests name filters, not individual server dials.
      // Each named filter enters Mihomo's shared native URLTest queue.
      for (final group in groups) {
        await delayTestPageGroup(group.name, matchSearch: false);
      }
      ref.read(sortNumProvider.notifier).add();
      return;
    }
    await _runDelayTests([
      for (final group in groups) (proxies: group.all, testUrl: group.testUrl),
    ]);
    ref.read(sortNumProvider.notifier).add();
  }

  Future<void> delayTestPageGroup(
    String groupName, {
    bool matchSearch = true,
  }) async {
    final groups = ref.read(groupsProvider);
    final group = groups.getGroup(groupName);
    if (group == null) {
      return;
    }
    final testing = ref.read(delayTestingGroupsProvider.notifier);
    if (!testing.start(groupName)) {
      return;
    }
    try {
      // A URLTest filter, or a selector whose route resolves to a URLTest
      // group, health-checks the group's members natively — every member, not
      // just the ones the search filter leaves visible. A pinned URLTest is
      // still measured this way; the core re-measures its members but leaves
      // the owner's manual pin in place (measured=true, repicked=false).
      final urlTestGroup = _nativeUrlTestGroupOf(
        groupName,
        groups,
        ref.read(
          currentProfileProvider.select((state) => state?.selectedMap ?? {}),
        ),
      );
      if (urlTestGroup != null) {
        await _forceNativeUrlTestGroup(urlTestGroup);
        return;
      }
      // A normal selector is still a Mihomo group in Network mode. Its bolt
      // measures that exact filter inside the core, never a Dart per-node sweep.
      if (ref.read(patchClashConfigProvider).mode == Mode.rule) {
        await _forceNativeUrlTestGroup(groupName);
        return;
      }
      final query = SearchQuery(
        matchSearch ? ref.read(queryProvider(QueryTag.proxies)) : '',
      );
      await delayTest(
        group.all.whereMatches(query, (proxy) => proxy.searchFields).toList(),
        group.testUrl,
      );
    } finally {
      testing.stop(groupName);
    }
  }

  /// One press asks the engine once: the native Mihomo URLTest re-measures
  /// every provider itself, so there is no per-node sweep — even when the
  /// search filter or a hidden group leaves nothing visible. The simple/Xray
  /// portal has no engine to answer it, so it keeps the per-node sweep, and
  /// with no visible groups it is a no-op.
  Future<void> delayTestAllGroups() async {
    final testing = ref.read(delayTestingGroupsProvider.notifier);
    final groups = [
      for (final group in ref.read(visibleGroupsStateProvider).value)
        if (testing.start(group.name)) group,
    ];
    final simple = ref.read(patchClashConfigProvider).mode == Mode.global;
    if (simple && groups.isEmpty) {
      return;
    }
    try {
      if (simple) {
        await delayTestGroups(groups);
        return;
      }
      await _forceNativeGlobalUrlTest();
    } finally {
      for (final group in groups) {
        testing.stop(group.name);
      }
    }
  }

  /// The scoped native URLTest of one group: re-measure its members and let
  /// the core re-pick the fastest. A missing fresh reading — whether the core
  /// throws, or a partial/mock core answers measured=false — is surfaced as a
  /// failure, never logged as a success; the search filter does not apply here.
  Future<void> _forceNativeUrlTestGroup(String groupName) async {
    try {
      final result = await _core.forceNativeUrlTestGroup(groupName);
      if (!result.measured) {
        // Fail closed: a re-pick without a fresh reading is not a measurement.
        dialogs.showNotifier(
          currentAppLocalizations.delayFailed,
          level: MessageLevel.error,
        );
        return;
      }
      commonPrint.log(
        'URLTest group re-pick: $groupName '
        '${result.from} -> ${result.to} (repicked=${result.repicked})',
      );
    } catch (error) {
      commonPrint.log(
        'URLTest group re-pick failed: $error',
        logLevel: coreFailureLogLevel(error),
      );
      dialogs.showNotifier(
        currentAppLocalizations.delayFailed,
        level: MessageLevel.error,
      );
    }
  }

  /// The global native Mihomo URLTest: one call re-measures every provider.
  /// A false answer or a missing acknowledgement is surfaced as a failure,
  /// never a silent no-op.
  Future<void> _forceNativeGlobalUrlTest() async {
    try {
      if (!await _core.forceNativeUrlTest()) {
        dialogs.showNotifier(
          currentAppLocalizations.delayFailed,
          level: MessageLevel.error,
        );
      }
    } catch (error) {
      commonPrint.log(
        'native URLTest failed: $error',
        logLevel: coreFailureLogLevel(error),
      );
      dialogs.showNotifier(
        currentAppLocalizations.delayFailed,
        level: MessageLevel.error,
      );
    }
  }

  List<_DelayTestTarget> _resolveDelayTestTargets(
    List<_DelayTestBatch> batches,
  ) {
    final groups = ref.read(groupsProvider);
    final selectedMap = ref.read(
      currentProfileProvider.select((state) => state?.selectedMap ?? {}),
    );
    final seen = <String>{};
    final targets = <_DelayTestTarget>[];
    for (final batch in batches) {
      final fallbackTestUrl = ref.read(realTestUrlProvider(batch.testUrl));
      for (final proxy in batch.proxies) {
        final state = computeRealSelectedProxyState(
          proxy.name,
          groups: groups,
          selectedMap: selectedMap,
        );
        if (state.proxyName.isEmpty) {
          continue;
        }
        final currentTestUrl = state.testUrl.takeFirstValid([fallbackTestUrl]);
        final key = delayTestKey(currentTestUrl, state.proxyName);
        if (!seen.add(key)) {
          continue;
        }
        targets.add(
          _DelayTestTarget(
            proxyName: state.proxyName,
            testUrl: currentTestUrl,
            key: key,
          ),
        );
      }
    }
    return targets;
  }

  Future<void> _runDelayTests(List<_DelayTestBatch> batches) async {
    final targets = _resolveDelayTestTargets(batches);
    if (targets.isEmpty) {
      return;
    }
    final pending = ref.read(pendingDelayTestsProvider.notifier);
    final job = _DelayTestJob(
      targets.map((target) => target.key),
      Duration(milliseconds: ref.read(appSettingProvider).delayTestTimeout),
    );
    _delayTestJobs.add(job);
    // TaskPool.run starts a task synchronously while it has an idle slot.
    job.startedOnDispatch.addAll(
      targets.take(_delayTestPool.idleSlots).map((target) => target.key),
    );
    pending.apply(acquired: job.held, started: job.startedOnDispatch);
    try {
      await Future.wait(
        targets.map(
          (target) => _delayTestPool.run(() => _runDelayTest(job, target)),
        ),
      );
    } finally {
      _delayTestJobs.remove(job);
      _flushDelayResults();
      final abandoned = job.held.toList();
      job.held.clear();
      pending.apply(
        finished: abandoned.where(job.startedOnDispatch.contains),
        released: abandoned.where(
          (key) => !job.startedOnDispatch.contains(key),
        ),
      );
    }
  }

  Future<void> _runDelayTest(_DelayTestJob job, _DelayTestTarget target) async {
    if (job.cancelled) {
      return;
    }
    if (!job.startedOnDispatch.contains(target.key)) {
      _bufferedStarts.add(target.key);
      _scheduleDelayFlush();
    }
    final asked = Stopwatch()..start();
    try {
      final delay = await _core.getDelay(
        target.testUrl,
        target.proxyName,
        job.timeout,
      );
      if (delay != null && !job.cancelled) {
        ref.read(portalRpcDelayReportsProvider.notifier).report(delay);
        setDelay(delay);
      }
      // Each test queued behind would wait out the same guard.
      if (delay == null && asked.elapsed >= silentCoreAfter) {
        job.cancelled = true;
      }
    } catch (error) {
      if (error is CoreMethodException && error.isCoreUnavailable) {
        job.cancelled = true;
      }
      commonPrint.log(
        'Delay test failed for ${target.proxyName}: $error',
        logLevel: coreFailureLogLevel(error),
      );
    } finally {
      if (job.held.remove(target.key)) {
        _bufferedFinishes.add(target.key);
        _scheduleDelayFlush();
      }
    }
  }
}
