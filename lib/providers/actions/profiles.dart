part of '../action.dart';

/// File-only restores can change the live document without changing Profile
/// metadata. Keep a per-profile revision so the subscriptions page sees them.
class ProfileDocumentChanges extends Notifier<Map<int, int>> {
  @override
  Map<int, int> build() => {};

  void markChanged(int id) {
    state = {...state, id: (state[id] ?? 0) + 1};
  }
}

final profileDocumentChangesProvider =
    NotifierProvider<ProfileDocumentChanges, Map<int, int>>(
      ProfileDocumentChanges.new,
    );

class _DuplicateSubscriptionException implements Exception {
  final String message;
  const _DuplicateSubscriptionException(this.message);

  @override
  String toString() => message;
}

/// Ignore presentation-only URL differences while preserving the query and path.
({
  String scheme,
  String host,
  int port,
  String userInfo,
  String path,
  String query,
})
_subscriptionUrlKey(String value) {
  final uri = Uri.parse(value.trim()).normalizePath();
  return (
    scheme: uri.scheme.toLowerCase(),
    host: uri.host.toLowerCase(),
    port: uri.port,
    userInfo: uri.userInfo,
    path: uri.path.isEmpty ? '/' : uri.path,
    query: uri.query,
  );
}

@Riverpod(keepAlive: true)
class ProfilesAction extends _$ProfilesAction {
  final _importsInFlight = <Object>{};
  CoreController get _core => ref.read(coreHandlerProvider);

  @override
  void build() {
    ref.listen(appSettingProvider.select((state) => state.vibration), (_, _) {
      unawaited(noticeSubscriptionExpiries());
    });
    // Covers manual restores and database-backed changes as well as action imports.
    ref.listen(
      profilesProvider.select(
        (profiles) => [
          for (final p in profiles)
            '${p.id}:${p.subscriptionInfo?.expire ?? 0}:${p.headers.serviceName ?? p.label}:${p.headers.buyPlan?.url ?? p.headers.supportUrl ?? ''}',
        ].join('|'),
      ),
      (_, _) => unawaited(noticeSubscriptionExpiries()),
    );
  }

  void updateCurrentSelectedMap(String groupName, String proxyName) {
    final currentProfile = ref.read(currentProfileProvider);
    if (currentProfile != null &&
        currentProfile.selectedMap[groupName] != proxyName) {
      final selectedMap = Map<String, String>.from(currentProfile.selectedMap)
        ..[groupName] = proxyName;
      ref
          .read(profilesProvider.notifier)
          .put(currentProfile.copyWith(selectedMap: selectedMap));
    }
  }

  Future<void> deleteProfile(int id) async {
    final mode = ref.read(patchClashConfigProvider).mode;
    final slotsBefore = ref.read(portalProfileSlotsProvider);
    final wasModeProfile =
        (mode == Mode.global
            ? slotsBefore.simpleProfileId
            : slotsBefore.networkProfileId) ==
        id;
    final selected = wasModeProfile || ref.read(currentProfileIdProvider) == id;
    if (selected && ref.read(isStartProvider)) {
      final stopped = await ref
          .read(setupActionProvider.notifier)
          .setRunning(false);
      if (!stopped) return; // Never delete the document still serving a tunnel.
    }
    await ref.read(profilesProvider.notifier).del(id);
    await noticeSubscriptionExpiries();
    ref.read(portalProfileSlotsProvider.notifier).forgetProfile(id);
    // A deleted profile can never be refreshed again: its failure mark must
    // not linger on a card that is gone.
    await ref.read(subscriptionRefreshFailuresProvider.notifier).forget(id);
    await clearEffect(id);
    await forgetProxyChains(ref, id);
    if (selected) {
      final remaining = ref.read(portalProfileSlotsProvider);
      final profiles = ref.read(profilesProvider);
      final nextMode =
          mode == Mode.rule &&
              remaining.simpleProfileFormat != null &&
              profiles.getProfile(remaining.simpleProfileId) != null
          ? Mode.global
          : mode == Mode.global &&
                profiles.getProfile(remaining.networkProfileId) != null
          ? Mode.rule
          : null;
      if (wasModeProfile && nextMode != null) {
        // Switch only to a surviving mode slot; never pick an unrelated profile.
        ref.read(setupActionProvider.notifier).changeMode(nextMode);
      } else if (ref.read(currentProfileIdProvider) == id) {
        ref.read(currentProfileIdProvider.notifier).value = null;
      }
    }
  }

  Future<String> validateConfigWithData(List<int> data) async {
    return _core.validateConfigWithData(data);
  }

  Future<Set<int>>? _autoUpdating;
  final _skipNextDuePass = <int>{};

  /// A pass still under way is joined: its retries can outlast the timer.
  Future<Set<int>> autoUpdateProfiles() {
    return _autoUpdating ??= _autoUpdateProfiles().whenComplete(
      () => _autoUpdating = null,
    );
  }

  Future<Set<int>> _autoUpdateProfiles() async {
    final refreshed = <int>{};
    for (final id in [
      for (final profile in ref.read(profilesProvider)) profile.id,
    ]) {
      final profile = ref.read(profilesProvider).getProfile(id);
      if (profile == null || !profile.autoUpdate) continue;
      if (profile.isAutoUpdateDue == false || profile.type != ProfileType.url) {
        continue;
      }
      if (_skipNextDuePass.remove(id)) continue;
      if (await _updateWithRetry(id)) {
        refreshed.add(id);
      } else {
        _skipNextDuePass.add(id);
      }
    }
    return refreshed;
  }

  /// The current subscription is read again shortly after start so its
  /// counters and panel headers are fresh; [autoUpdateProfiles] already took
  /// the ones that were due, and a profile with auto update off is left alone.
  Future<void> refreshCurrentProfileAfterStart({
    Set<int> refreshed = const {},
  }) async {
    final profile = ref.read(currentProfileProvider);
    if (profile == null ||
        !profile.autoUpdate ||
        profile.type != ProfileType.url ||
        refreshed.contains(profile.id)) {
      return;
    }
    if (profile.isAutoUpdateDue != false) {
      return;
    }
    await _updateWithRetry(profile.id);
  }

  static const updateRetryDelays = [
    Duration(seconds: 2),
    Duration(seconds: 5),
    Duration(seconds: 15),
  ];

  /// True once the profile is fresh, by this fetch or one that landed meanwhile.
  Future<bool> _updateWithRetry(int id) async {
    final since = ref.read(profilesProvider).getProfile(id)?.lastUpdateDate;
    for (var attempt = 0; ; attempt++) {
      final profile = ref.read(profilesProvider).getProfile(id);
      if (profile == null || !profile.autoUpdate) {
        return false;
      }
      if (profile.lastUpdateDate != since) {
        return true;
      }
      try {
        await updateProfile(profile);
        return true;
      } catch (error) {
        commonPrint.log(compactError(error), logLevel: LogLevel.warning);
        if (attempt >= updateRetryDelays.length ||
            !isTransientNetworkError(error)) {
          // The subscription keeps its accepted generation and stays usable
          // (R-060): this is not a mode failure, only a mark that this update
          // did not land, cleared by the next success. The toast names nothing
          // the panel sent — no url, header or body ever reaches the screen.
          await ref
              .read(subscriptionRefreshFailuresProvider.notifier)
              .markFailed(id);
          dialogs.showNotifier(
            currentAppLocalizations.subscriptionUpdateFailed,
            level: MessageLevel.error,
          );
          return false;
        }
      }
      await retryWait(updateRetryDelays[attempt]);
    }
  }

  @protected
  Future<void> retryWait(Duration delay) => Future<void>.delayed(delay);

  Future<void> _reminderSync = Future<void>.value();

  /// Serialize overlapping imports/refreshes so two passes cannot each see
  /// the same absent OS alarms and schedule them twice.
  Future<void> noticeSubscriptionExpiries() {
    return _reminderSync = _reminderSync.then(
      (_) => _reconcileSubscriptionReminders(),
    );
  }

  Future<void> _reconcileSubscriptionReminders() async {
    final port = expiryReminderPort;
    if (port == null) return;
    final l10n = currentAppLocalizations;
    final profiles = <ReminderSubscription>[
      for (final profile in ref.read(profilesProvider))
        if ((profile.subscriptionInfo?.expire ?? 0) > 0)
          ReminderSubscription(
            id: profile.id,
            expiry: DateTime.fromMillisecondsSinceEpoch(
              profile.subscriptionInfo!.expire * 1000,
            ),
            title: profile.headers.serviceName ?? profile.realLabel,
            renewUrl:
                profile.headers.buyPlan?.url ?? profile.headers.supportUrl,
          ),
    ];
    try {
      await SubscriptionReminderScheduler(port).reconcile(
        profiles: profiles,
        now: DateTime.now(),
        vibrate: ref.read(appSettingProvider).vibration,
        messageFor: (lead) {
          final text = lead.inDays > 0
              ? l10n.subscriptionExpiresInDays(lead.inDays)
              : lead.inHours > 0
              ? l10n.subscriptionExpiresInHours(lead.inHours)
              : l10n.subscriptionExpiresInMinutes(lead.inMinutes);
          return lead <= const Duration(hours: 1)
              ? '$text\n${l10n.subscriptionExpiryPaymentWarning}'
              : text;
        },
      );
    } catch (error) {
      // A revoked notification permission or disabled alarms must not break a
      // profile refresh. The next launch/refresh reconciles persisted alarms.
      // Plugin exceptions can contain a notification payload with a renewal URL.
      commonPrint.log(
        'subscription reminders unavailable: ${error.runtimeType}',
        logLevel: LogLevel.warning,
      );
    }
  }

  void putProfile(Profile profile) {
    final existed = ref.read(profilesProvider).getProfile(profile.id) != null;
    if (!existed) {
      ref.read(proxiesActionProvider.notifier).unfoldFirstGroupOnce(profile.id);
    }
    ref.read(profilesProvider.notifier).put(profile);
    if (existed) {
      ref.read(profileDocumentChangesProvider.notifier).markChanged(profile.id);
    }
    unawaited(noticeSubscriptionExpiries());
    if (ref.read(currentProfileIdProvider) != null) return;
    ref.read(currentProfileIdProvider.notifier).value = profile.id;
  }

  /// First import prefers the panel's routing document within Xray, not
  /// simply the longest list. A manual choice already made
  /// (for this or another subscription) is never overridden, and a legacy
  /// profile without discovered variants is left on its historical path.
  void _selectDefaultSimpleVariant(Profile profile) {
    if (ref.read(portalProfileSlotsProvider).simpleProfileId != null) return;
    final variant = profile.bestSimpleVariant();
    if (variant == null) return;
    ref
        .read(portalProfileSlotsProvider.notifier)
        .selectSimple(profile.id, variant.format, variantId: variant.id);
  }

  /// A test seam for the first-import default: [profile]'s preferred
  /// Simple variant becomes the slot choice unless a manual one exists.
  @visibleForTesting
  void selectDefaultSimpleVariantForTesting(Profile profile) =>
      _selectDefaultSimpleVariant(profile);

  /// First import into an empty library: a saved engine document that the
  /// health check reads as usable claims the free Network slot.
  ///
  /// Only the first import of an empty library may do this. A null slot on a
  /// later import is an ambiguous state — the owner may have deliberately
  /// cleared it — so it is never treated as a free slot to fill. A manual
  /// Network choice is never overridden either, and a subscription that serves
  /// no runnable engine body leaves the slot exactly as it was.
  Future<void> _selectDefaultNetworkProfile(
    Profile profile, {
    required bool libraryWasEmpty,
  }) async {
    if (!libraryWasEmpty) return;
    if (ref.read(portalProfileSlotsProvider).networkProfileId != null) return;
    final String? source;
    try {
      final file = File(await appPath.getProfilePath(profile.id.toString()));
      source = await file.exists() ? await file.readAsString() : null;
    } catch (_) {
      return;
    }
    if (source == null ||
        !mihomoHealth(source).usable ||
        await _isPlainXrayLinkList(profile, source)) {
      return;
    }
    // Another import may have claimed the slot while the file was read.
    if (ref.read(portalProfileSlotsProvider).networkProfileId != null) return;
    ref.read(portalProfileSlotsProvider.notifier).selectNetwork(profile.id);
  }

  /// A test seam for the first-import Network default.
  @visibleForTesting
  Future<void> selectDefaultNetworkProfileForTesting(
    Profile profile, {
    bool libraryWasEmpty = true,
  }) => _selectDefaultNetworkProfile(profile, libraryWasEmpty: libraryWasEmpty);

  Future<List<Profile>> providerUsers(Profile profile) async {
    if (profile.type == ProfileType.custom) {
      return const [];
    }
    final users = await ref
        .read(clashProvidersActionProvider.notifier)
        .profilesReferencing(ProviderKind.proxy, profile.realLabel);
    return [
      for (final user in users)
        if (user.id != profile.id) user,
    ];
  }

  /// Where a profile's own group takes a name, the name stands for that group.
  Future<List<Profile>> proxyUsers(Set<String> names) async {
    final (ruleTargets, dialerTargets) = await (
      database.rulesDao.targetsNaming(names),
      database.proxyDialersDao.targetsNaming(names),
    ).wait;
    final users = <Profile>[];
    for (final profile in ref.read(profilesProvider)) {
      if (profile.type != ProfileType.custom) {
        continue;
      }
      final groups = await database.proxyGroupsDao.query(profile.id).get();
      final inUse = proxyNamesInUse(
        names.difference({for (final group in groups) group.name}),
        groups: groups,
        ruleTargets: ruleTargets[profile.id] ?? const {},
        dialerTargets: dialerTargets[profile.id] ?? const {},
        overrides: profile.overrides,
      );
      if (inUse.isNotEmpty) {
        users.add(profile);
      }
    }
    return users;
  }

  Future<Set<String>> groupsInUse(int profileId, Set<int> groupIds) async {
    final groups = await database.proxyGroupsDao.query(profileId).get();
    final names = {
      for (final group in groups)
        if (groupIds.contains(group.id)) group.name,
    };
    final (ruleTargets, dialerTargets) = await (
      database.rulesDao.targetsNaming(names),
      database.proxyDialersDao.targetsNaming(names),
    ).wait;
    return proxyNamesInUse(
      names,
      groups: groups.where((group) => !groupIds.contains(group.id)),
      ruleTargets: ruleTargets[profileId] ?? const {},
      dialerTargets: dialerTargets[profileId] ?? const {},
      overrides:
          ref.read(profilesProvider).getProfile(profileId)?.overrides ??
          const ProfileOverrides(),
    );
  }

  Future<void> updateProfiles() async {
    for (final id in [
      for (final profile in ref.read(profilesProvider)) profile.id,
    ]) {
      final profile = ref.read(profilesProvider).getProfile(id);
      if (profile == null || profile.type != ProfileType.url) continue;
      await updateProfile(profile, showLoading: true);
    }
  }

  final _updates = <int, Object>{};
  final _recovering = <int>{};

  /// Never infer damage from latency, an unavailable provider or missing rules.
  Future<bool> recoverInvalidDocument(Profile profile) async {
    final id = profile.id;
    if (profile.url.isEmpty || _updates.containsKey(id) ||
        !_recovering.add(id)) {
      return false;
    }
    try {
      final file = await profile.file;
      final bytes = await file.readAsBytes();
      try {
        final doc = loadYaml(utf8.decode(bytes));
        if (doc is Map && (doc.containsKey('proxies') ||
            doc.containsKey('proxy-providers'))) {
          return false;
        }
      } on YamlException {
        // Malformed YAML can be replaced by a certified snapshot.
      }
      return await rollbackProfile(id, damagedDocument: sha256.convert(bytes));
    } catch (_) {
      return false;
    } finally {
      _recovering.remove(id);
    }
  }

  @visibleForTesting
  SubscriptionFetch? fetch;

  /// [started] is the profile as the request put it at its start.
  bool _isCurrentUpdate(Profile started, Object request) {
    final latest = ref.read(profilesProvider).getProfile(started.id);
    return _updates[started.id] == request &&
        latest != null &&
        latest.fileRevision == started.fileRevision;
  }

  Future<void> updateProfile(Profile profile, {bool showLoading = false}) =>
      _updateProfile(profile, showLoading: showLoading, apply: true);

  /// Setup, already under way, goes on with the profile this stores.
  Future<void> fetchMissingFile(int id) => refreshForApply(id);

  /// The caller owns the one awaited apply, including the live Simple child.
  Future<void> refreshForApply(int id) async {
    final latest = ref.read(profilesProvider).getProfile(id);
    if (latest != null) {
      await _updateProfile(latest, showLoading: false, apply: false);
    }
  }

  Future<void> _updateProfile(
    Profile profile, {
    required bool showLoading,
    required bool apply,
  }) async {
    if (_recovering.contains(profile.id)) {
      throw StateError('Profile recovery in progress');
    }
    final operation = showLoading
        ? ref.read(updatingKeysProvider.notifier).start(profile.updatingKey)
        : null;
    final request = Object();
    _updates[profile.id] = request;
    try {
      if (ref.read(profilesProvider).getProfile(profile.id) != profile) {
        ref.read(profilesProvider.notifier).put(profile);
      }
      final Profile updated;
      try {
        updated = await download(
          profile,
          isCurrent: () => _isCurrentUpdate(profile, request),
        );
      } on ProfileUpdateSupersededException {
        return;
      } catch (_) {
        if (!_isCurrentUpdate(profile, request)) {
          return;
        }
        rethrow;
      }
      // The download can take minutes; edits and deletes made meanwhile win.
      final latest = ref.read(profilesProvider).getProfile(profile.id);
      if (latest == null) {
        await clearEffect(profile.id);
        return;
      }
      if (!_isCurrentUpdate(profile, request)) {
        return;
      }
      final newProfile = latest.copyWith(
        label: latest.label.takeFirstValid([updated.label]),
        url: updated.url,
        subscriptionInfo:
            updated.subscriptionInfo == const SubscriptionInfo() &&
                latest.subscriptionInfo == null
            ? null
            : updated.subscriptionInfo,
        lastUpdateDate: updated.lastUpdateDate,
        providerHeaders: updated.providerHeaders,
        autoUpdateDuration:
            updated.headers.updateInterval ?? latest.autoUpdateDuration,
        subscriptionVariants: updated.subscriptionVariants,
      );
      if (updated.lastUpdateDate == profile.lastUpdateDate) {
        // The config is unchanged, but response headers are live account facts:
        // expiry and traffic can change without a new YAML generation.
        if (newProfile != latest) {
          await ref.read(profilesProvider.notifier).putAwaiting(newProfile);
          noticeDeviceHeaders(newProfile, before: latest, manual: showLoading);
          unawaited(noticeSubscriptionExpiries());
        }
        await ref
            .read(subscriptionRefreshFailuresProvider.notifier)
            .markSucceeded(profile.id);
        return;
      }
      try {
        // The snapshot is not offered as an undo until the matching metadata
        // has reached SQLite. A failed commit restores the outgoing files before
        // the live core is told to read the changed document.
        await ref.read(profilesProvider.notifier).putAwaiting(newProfile);
        ref
            .read(profileDocumentChangesProvider.notifier)
            .markChanged(profile.id);
      } catch (_) {
        try {
          final path = await appPath.getProfilePath(profile.id.toString());
          await resolveRollbackRotation(path);
          if (await readRollbackWorking(path) != null) {
            await restoreProfileRollbackFiles(path);
          }
        } catch (restoreError) {
          commonPrint.log(
            'refresh recovery failed: ${compactError(restoreError)}',
            logLevel: LogLevel.warning,
          );
        }
        rethrow;
      }
      // The changed generation is committed: only now is the refresh an
      // accepted success that clears the failure mark. Ids only, so this
      // leaks nothing.
      await ref
          .read(subscriptionRefreshFailuresProvider.notifier)
          .markSucceeded(profile.id);
      await resolveRollbackRotation(
        await appPath.getProfilePath(profile.id.toString()),
      );
      noticeDeviceHeaders(newProfile, before: latest, manual: showLoading);
      unawaited(noticeSubscriptionExpiries());
      if (!apply) {
        return;
      }
      if (profile.id == ref.read(currentProfileIdProvider)) {
        // The simple portal runs no engine, so the engine's apply is a no-op for it: the
        // child has to be told to read the file that has just been replaced, or the portal
        // keeps running the nodes of the previous revision until it is reopened.
        unawaited(
          ref.read(setupActionProvider.notifier).reapplyPortalDocument(),
        );
        ref
            .read(setupActionProvider.notifier)
            .applyProfileDebounce(silence: true);
      } else {
        final label = ref
            .read(profilesProvider.notifier)
            .labeled(newProfile)
            .realLabel;
        unawaited(
          ref.read(clashProvidersActionProvider.notifier).applyIfReferenced(
            ProviderKind.proxy,
            {label},
            force: true,
          ),
        );
      }
    } finally {
      if (_updates[profile.id] == request) {
        _updates.remove(profile.id);
      }
      if (operation != null) {
        ref
            .read(updatingKeysProvider.notifier)
            .stop(profile.updatingKey, operation);
      }
    }
  }

  Future<void> addProfileFormFile() async {
    final platformFile = await globalState.safeRun(picker.pickerFile);
    if (platformFile == null) return;
    final bytes = await platformFile.readBytes();
    final isWireGuard = platformFile.name.toLowerCase().endsWith('.conf');
    final fileName = isWireGuard
        ? platformFile.name.substring(0, platformFile.name.length - 5)
        : platformFile.name;
    final name = fileName.isEmpty ? 'WireGuard' : fileName;
    _showProfiles();
    final profile = await globalState.loadingRun(
      tag: LoadingTag.profiles,
      () => _withAgeSecretKey(
        Profile.normal(label: name),
        (profile) => profile.saveFile(
          isWireGuard
              ? utf8.encode(
                  wireGuardProfileYaml(utf8.decode(bytes), name: name),
                )
              : bytes,
          validate: (path, key) => _core.validateProfile(path, key),
        ),
      ),
      title: currentAppLocalizations.addProfile,
    );
    if (profile != null) {
      putProfile(profile);
      if (isWireGuard) {
        final amnezia = parseWireGuardConf(
          utf8.decode(bytes),
        ).containsKey('amnezia-wg-option');
        ref
            .read(portalProfileSlotsProvider.notifier)
            .selectSimple(
              profile.id,
              amnezia
                  ? SimplePortalFormat.amneziawg
                  : SimplePortalFormat.wireguard,
            );
      }
    }
  }

  /// Import pasted WireGuard/AmneziaWG client configuration as a local profile.
  Future<Profile?> addProfileFromWireGuardText(
    String source, {
    String name = 'WireGuard',
  }) async {
    _showProfiles();
    final profile = await globalState.loadingRun(
      tag: LoadingTag.profiles,
      () => _withAgeSecretKey(
        Profile.normal(label: name),
        (profile) => profile.saveFile(
          utf8.encode(wireGuardProfileYaml(source, name: name)),
          validate: (path, key) => _core.validateProfile(path, key),
        ),
      ),
      title: currentAppLocalizations.addProfile,
    );
    if (profile != null) {
      putProfile(profile);
      final amnezia = parseWireGuardConf(
        source,
      ).containsKey('amnezia-wg-option');
      ref
          .read(portalProfileSlotsProvider.notifier)
          .selectSimple(
            profile.id,
            amnezia
                ? SimplePortalFormat.amneziawg
                : SimplePortalFormat.wireguard,
          );
    }
    return profile;
  }

  int addCustomProfile(String label) {
    final profile = Profile.custom(label: label);
    putProfile(profile);
    return profile.id;
  }

  void touchProfile(int id) {
    final profile = ref.read(profilesProvider).getProfile(id);
    if (profile == null) return;
    ref
        .read(profilesProvider.notifier)
        .put(profile.copyWith(lastUpdateDate: DateTime.now()));
  }

  Future<CustomProfileImport> readCustomImport(
    int profileId,
    Uint8List bytes,
  ) async {
    final profiles = ref.read(profilesProvider);
    final (ruleProviders, proxies, groupNames) = await (
      database.clashProvidersDao.query().get(),
      database.customProxiesDao.query().get(),
      database.proxyGroupsDao.names(except: profileId).get(),
    ).wait;
    final CustomImportApp app = (
      profileLabels: {
        for (final profile in profiles) ...[profile.label, profile.realLabel],
      },
      profileSources: {
        for (final profile in profiles)
          if (profile.type == ProfileType.url)
            (url: profile.url, ageSecretKey: profile.ageSecretKey):
                profile.realLabel,
      },
      ruleProviderLabels: {
        for (final provider in ruleProviders) provider.label,
      },
      ruleProviderSources: {
        for (final provider in ruleProviders)
          if (provider.isRemote)
            (url: provider.url, ageSecretKey: ''): provider.label,
      },
      proxies: [for (final proxy in proxies) proxy.definition],
      groupNames: groupNames.toSet(),
    );
    try {
      return await compute(readCustomProfileImport, (bytes: bytes, app: app));
    } on CustomImportException catch (error) {
      final appLocalizations = currentAppLocalizations;
      throw MessageException(switch (error.issue) {
        CustomImportIssue.unreadable => appLocalizations.importConfigInvalid,
        CustomImportIssue.ruleType => appLocalizations.failedItem(
          error.item,
          appLocalizations.ruleTextInvalid,
        ),
        CustomImportIssue.entry => appLocalizations.failedItem(
          error.item,
          error.detail,
        ),
      });
    }
  }

  /// [config] replaces what [profileId] holds. The providers it adds are saved
  /// before the groups and rules naming them, and loaded afterwards; the
  /// future completes once they have loaded.
  Future<void> importCustomProfile(int profileId, CustomProfileImport config) {
    final profiles = ref.read(profilesProvider.notifier);
    final clashProviders = ref.read(clashProvidersProvider.notifier);
    final loads = <({String label, Future<void> Function() load})>[];
    for (final (:label, :url, :ageSecretKey, :content)
        in config.proxyProviders) {
      final profile = Profile.normal(
        label: label,
        url: url,
      ).copyWith(ageSecretKey: ageSecretKey);
      profiles.put(profile);
      loads.add((
        label: label,
        load: url.isNotEmpty
            ? () => updateProfile(profile, showLoading: true)
            : () async => profiles.put(
                await profile.saveFile(
                  utf8.encode(content),
                  validate: (path, key) => _core.validateProfile(path, key),
                ),
              ),
      ));
    }
    for (final (:label, :url, ageSecretKey: _, :content)
        in config.ruleProviders) {
      final provider = ClashProvider.create(label: label, url: url);
      clashProviders.put(provider);
      loads.add((
        label: label,
        load: url.isNotEmpty
            ? () => ref
                  .read(resourcesActionProvider.notifier)
                  .updateRuleProvider(provider)
            : () => ref
                  .read(clashProvidersActionProvider.notifier)
                  .putProvider(provider, content: utf8.encode(content)),
      ));
    }
    final customProxies = ref.read(customProxiesProvider.notifier);
    customProxies.putAll([
      for (final definition in config.proxies)
        CustomProxy.fromDefinition(definition),
    ]);
    final proxyIds = {
      for (final proxy in customProxies.value) proxy.name: proxy.id,
    };
    ref.read(proxyGroupsProvider(profileId).notifier).setAll([
      for (final group in config.proxyGroups) group.copyWith(id: snowflake.id),
    ]);
    ref.read(profileRulesProvider(profileId).notifier).setAll([
      for (final rule in config.rules) rule.copyWith(id: snowflake.id),
    ]);
    ref.read(proxyDialersProvider(profileId).notifier).setAll({
      for (final MapEntry(:key, :value) in config.dialers.entries)
        ?proxyIds[key]: value,
    });
    profiles.updateProfile(
      profileId,
      (profile) => profile.copyWith(overrides: config.overrides),
    );
    return globalState.batchRun(
      loads,
      (item) => item.load(),
      label: (item) => item.label,
      concurrency: maxConcurrentImports,
      tag: null,
    );
  }

  /// Stops at a route that vetoes its pop, so an import that arrives from
  /// outside never closes an editor with unsaved changes.
  void _showProfiles() {
    globalState.navigatorKey.currentState?.popUntil(
      (route) =>
          route.isFirst || route.popDisposition == RoutePopDisposition.doNotPop,
    );
    ref.read(currentPageLabelProvider.notifier).toProfiles();
  }

  Future<Profile?> addProfileFromLink(
    String link, {
    String? label,
    String ageSecretKey = '',
    bool sendDeviceHeaders = true,
    bool navigateToProfiles = true,
    bool interactive = true,
  }) async {
    // The library as it stood before this import: only the first import of an
    // empty library may claim the free Network slot.
    final libraryWasEmpty = ref.read(profilesProvider).isEmpty;
    final key = link.isShareLink ? null : _subscriptionUrlKey(link);
    if (key != null && !_importsInFlight.add(key)) {
      return globalState.loadingRun(
        tag: LoadingTag.profiles,
        () {
          throw _DuplicateSubscriptionException(
            currentAppLocalizations.existsTip(currentAppLocalizations.link),
          );
        },
        title: currentAppLocalizations.addProfile,
        silence: !interactive,
      );
    }
    try {
      final profile = await globalState.loadingRun(
        tag: LoadingTag.profiles,
        () {
          if (!link.isShareLink &&
              ref
                  .read(profilesProvider)
                  .any(
                    (existing) =>
                        existing.type == ProfileType.url &&
                        _subscriptionUrlKey(existing.url) ==
                            _subscriptionUrlKey(link),
                  )) {
            throw _DuplicateSubscriptionException(
              currentAppLocalizations.existsTip(currentAppLocalizations.link),
            );
          }
          if (navigateToProfiles) _showProfiles();
          return link.isShareLink
              ? _fromShareLinks(Profile.normal(label: label), [link])
              : _withAgeSecretKey(
                  Profile.normal(
                    label: label,
                    url: link,
                    sendDeviceHeaders: sendDeviceHeaders,
                  ).copyWith(ageSecretKey: ageSecretKey),
                  download,
                  interactive: interactive,
                );
        },
        silence: !interactive,
        title: currentAppLocalizations.addProfile,
      );
      if (profile != null) {
        // Per-client User-Agents can return independent Mihomo and Simple
        // documents for the same subscription. Each usable format fills its
        // own free slot; service groups stay at the panel's full defaults.
        putProfile(profile);
        _selectDefaultSimpleVariant(profile);
        if (!link.isShareLink) {
          await _selectDefaultNetworkProfile(
            profile,
            libraryWasEmpty: libraryWasEmpty,
          );
        }
        if (interactive) noticeDeviceHeaders(profile, manual: true);
        return profile;
      }
      return null;
    } finally {
      if (key != null) _importsInFlight.remove(key);
    }
  }

  Future<bool> _isPlainXrayLinkList(Profile profile, String source) async {
    if (profile.bestSimpleVariant()?.format != SimplePortalFormat.xray) {
      return false;
    }
    try {
      return isPlainXrayLinkList(source, await profile.readXrayFormat());
    } catch (_) {
      return false;
    }
  }

  /// A refusal the panel put in its headers: told on a manual download,
  /// otherwise only once, when an answer first carries it.
  void noticeDeviceHeaders(
    Profile profile, {
    Profile? before,
    required bool manual,
  }) {
    final headers = profile.headers;
    final earlier = before?.headers;
    final appLocalizations = currentAppLocalizations;
    if (headers.deviceLimitReached &&
        (manual || earlier?.deviceLimitReached != true)) {
      unawaited(
        _showPanelRefusal(
          headers,
          title: appLocalizations.deviceLimitReached,
          message:
              headers.fullAnnouncement ?? appLocalizations.deviceLimitReached,
        ),
      );
      return;
    }
    if (headers.deviceIdUnsupported &&
        (manual || earlier?.deviceIdUnsupported != true)) {
      unawaited(
        _showPanelRefusal(
          headers,
          title: appLocalizations.deviceIdUnsupportedTitle,
          message: profile.sendDeviceHeaders
              ? appLocalizations.deviceIdUnsupported
              : appLocalizations.deviceIdNotSent,
        ),
      );
    }
  }

  Future<void> _showPanelRefusal(
    ProviderHeaders headers, {
    required String title,
    required String message,
  }) async {
    final appLocalizations = currentAppLocalizations;
    final supportUrl = headers.supportUrl;
    final toSupport = await dialogs.showMessage(
      title: title,
      message: TextSpan(text: message),
      cancelable: supportUrl != null,
      cancelText: appLocalizations.confirm,
      confirmText: supportUrl != null
          ? appLocalizations.support
          : appLocalizations.confirm,
    );
    if (toSupport == true && supportUrl != null) {
      await dialogs.openUrl(supportUrl);
    }
  }

  /// Ids are taken up front so the list keeps the order of [links]; the share
  /// links among them make up one profile, in the place of the first.
  Future<bool> addProfilesFromLinks(
    List<String> links, {
    bool navigateToProfiles = true,
  }) async {
    if (links.length == 1) {
      final profile = await addProfileFromLink(
        links.single,
        navigateToProfiles: navigateToProfiles,
      );
      return profile != null;
    }
    final known = {
      for (final profile in ref.read(profilesProvider))
        if (profile.type == ProfileType.url) _subscriptionUrlKey(profile.url),
    };
    final uniqueLinks = [
      for (final link in links)
        if (link.isShareLink || known.add(_subscriptionUrlKey(link))) link,
    ];
    if (uniqueLinks.isEmpty) return false;
    if (navigateToProfiles) _showProfiles();
    var imported = false;
    // Read before any of the batch is put: only a batch imported into an empty
    // library may claim the free Network slot.
    final libraryWasEmpty = ref.read(profilesProvider).isEmpty;
    final shareLinks = [
      for (final link in uniqueLinks)
        if (link.isShareLink) link,
    ];
    await globalState.batchRun(
      [
        for (final link in uniqueLinks)
          if (!link.isShareLink)
            (profile: Profile.normal(url: link), shareLinks: const <String>[])
          else if (link == shareLinks.first)
            (profile: Profile.normal(), shareLinks: shareLinks),
      ],
      (item) async {
        final profile = await (item.shareLinks.isEmpty
            ? download(item.profile)
            : _fromShareLinks(item.profile, item.shareLinks));
        putProfile(profile);
        imported = true;
        _selectDefaultSimpleVariant(profile);
        if (item.shareLinks.isEmpty) {
          await _selectDefaultNetworkProfile(
            profile,
            libraryWasEmpty: libraryWasEmpty,
          );
        }
      },
      // Batch errors also appear in logs. Never include a scanned credential.
      label: (item) => item.profile.url.webUri?.host ?? currentAppLocalizations.link,
      concurrency: maxConcurrentImports,
      tag: LoadingTag.profiles,
    );
    return imported;
  }

  @protected
  Future<Profile> download(Profile profile, {bool Function()? isCurrent}) {
    final slots = ref.read(portalProfileSlotsProvider);
    return profile.update(
      preferredVariantId: slots.simpleProfileId == profile.id
          ? slots.simpleProfileVariantId
          : null,
      validate: (path, key) => _core.validateProfile(path, key),
      fetch:
          (
            url, {
            timeout = downloadTimeoutDuration,
            headers = const <String, String>{},
          }) => _engineFetch(
            url,
            timeout: timeout,
            headers: headers,
            convertXrayToNetwork: profile.convertXrayToNetwork,
          ),
      // The probe sees what the panel sent; the engine gets what it can run.
      probeFetch: _probeFetch,
      fetchPanelInfo: fetch == null,
      isCurrent: isCurrent,
    );
  }

  /// The raw answer: the core's request, or the app's own if the core cannot reach it.
  Future<Response<Uint8List>> _probeFetch(
    String url, {
    Duration timeout = downloadTimeoutDuration,
    Map<String, String> headers = const {},
  }) async {
    final core = await _coreFetch(url, headers: headers);
    if (core != null) return core;
    return (fetch ?? request.getFileResponseForUrl)(
      url,
      timeout: timeout,
      headers: headers,
    );
  }

  /// The same request, made by the core, with the headers the panel sent back.
  Future<Response<Uint8List>?> _coreFetch(
    String url, {
    Map<String, String> headers = const {},
  }) async {
    try {
      Map<String, List<String>> sent = const {};
      final body = await _core.fetchSubscription(
        url,
        // Match the stock HTTP fallback; Go's empty UA would advertise
        // Go-http-client/1.1 and some panels omit subscription-userinfo.
        userAgent: headers['User-Agent'] ?? globalState.ua,
        headers: headers,
        onHeaders: (value) => sent = value,
      );
      if (body == null) return null;
      commonPrint.log(
        'subscription fetched by the core: ${body.length} bytes '
        'ua=${headers['User-Agent'] ?? 'default'}',
      );
      return Response<Uint8List>(
        requestOptions: RequestOptions(path: url),
        statusCode: 200,
        data: body,
        headers: Headers.fromMap({
          for (final entry in sent.entries) entry.key: entry.value,
        }),
      );
    } catch (error) {
      // Go reports non-2xx as "http <status>"; newer reply envelopes may
      // expose the status directly. Never retry a rate limit via the app.
      if (error
          case CoreMethodException(message: 'http 429') ||
              CoreMethodException(details: {'statusCode': 429}) ||
              FormatException(message: 'Subscription HTTP 429')) {
        return Response<Uint8List>(
          requestOptions: RequestOptions(path: url),
          statusCode: HttpStatus.tooManyRequests,
        );
      }
      commonPrint.log(
        'core fetch failed, asking from the app: ${compactError(error)}',
        logLevel: LogLevel.warning,
      );
      return null;
    }
  }

  /// The body the engine is handed, in the shape the engine reads.
  ///
  /// A panel may answer the mihomo user-agent with a link list or with an Xray JSON document
  /// instead of Clash YAML — Remnawave and several panels serve one document to everyone. The
  /// popular clients convert such a body once and keep the result; so does this, and with the
  /// core's own reader instead of a second one written here: links, base64 links and Xray JSON
  /// all become proxies, and the proxies become the profile the engine runs. Nothing about a
  /// transport is re-parsed on this side, which is why XHTTP keeps its path, mode and padding.
  Future<Response<Uint8List>> _engineFetch(
    String url, {
    Duration timeout = downloadTimeoutDuration,
    Map<String, String> headers = const {},
    bool convertXrayToNetwork = false,
  }) async {
    // The core asks first: a panel decides what to serve per client, and the client it was
    // written for is the engine's. The app's own HTTP stack is the fallback for a build whose
    // core cannot reach the network.
    final core = await _coreFetch(url, headers: headers);
    final response =
        core ??
        await (fetch ?? request.getFileResponseForUrl)(
          url,
          timeout: timeout,
          headers: headers,
        );
    final status = response.statusCode ?? 0;
    if (status < 200 || status >= 300) {
      throw FormatException('Subscription HTTP $status');
    }
    final body = response.data;
    if (body == null || body.isEmpty) {
      throw const FormatException('Empty subscription response');
    }
    final text = utf8.decode(body, allowMalformed: true);
    final wireGuard = wireGuardSubscriptionYaml(text);
    if (wireGuard != null) {
      response.data = Uint8List.fromList(utf8.encode(wireGuard));
      return response;
    }
    // Clash YAML is what the engine runs as it is; a list of links is converted once.
    //
    // Xray client configs stay owned by Simple mode unless the user explicitly
    // opted into node-only Mihomo conversion. That conversion never rewrites the
    // original Xray sibling, its balancer, fallback, loopback or observer.
    if (detectFormat(text) == SubscriptionFormat.mihomo) return response;
    if (isClientConfig(text) && !convertXrayToNetwork) {
      commonPrint.log(
        'subscription is an Xray client config: the engine cannot run it, left as it is',
      );
      return response;
    }
    try {
      final decoded = await _core.decodeShareLinks([text]);
      final proxies = [for (final item in decoded) ...item];
      if (proxies.isEmpty) return response;
      final yaml = await encodeYamlTask(shareLinksMihomoDocument(proxies));
      commonPrint.log(
        'subscription read by the core: ${proxies.length} proxies for the engine',
      );
      response.data = Uint8List.fromList(utf8.encode(yaml));
    } catch (error) {
      // A body the core cannot read is left as it arrived: the profile's own validation then
      // says so in the words the owner already knows, instead of a half-written profile.
      commonPrint.log(
        'subscription conversion skipped: ${compactError(error)}',
      );
    }
    return response;
  }

  Future<Profile> _withAgeSecretKey(
    Profile profile,
    Future<Profile> Function(Profile profile) save, {
    bool interactive = true,
  }) async {
    try {
      return await save(profile);
    } on AgeSecretKeyRequiredException {
      if (!interactive) rethrow;
      final key = (await dialogs.showAgeSecretKeyInput())?.trim();
      if (key == null || key.isEmpty) {
        rethrow;
      }
      return save(profile.copyWith(ageSecretKey: key));
    }
  }

  Future<Profile> _fromShareLinks(Profile profile, List<String> links) async {
    final appLocalizations = currentAppLocalizations;
    final decoded = await _core.decodeShareLinks(links);
    final taken = {...reservedCustomProxyNames};
    final proxies = <Map<String, dynamic>>[];
    for (final (index, definitions) in decoded.indexed) {
      if (definitions.isEmpty) {
        throw MessageException(
          links.length == 1
              ? appLocalizations.shareLinksInvalid
              : appLocalizations.shareLinkUnreadable('#${index + 1}'),
        );
      }
      for (final definition in definitions) {
        final name = freeProxyName(linkProxyName(definition), taken);
        proxies.add({...definition, 'name': name});
      }
    }
    final first = proxies.first['name'] as String;
    final label = proxies.length == 1
        ? first
        : appLocalizations.proxiesProfileLabel(first, proxies.length);
    final config = await encodeYamlTask({'proxies': proxies});
    return profile
        .copyWith(label: profile.label.takeFirstValid([label]))
        .saveFile(
          utf8.encode(config),
          validate: (path, _) => _core.validateConfig(path),
        );
  }

  Future<void> addProfileFormQrCode() async {
    final url = await globalState.safeRun(picker.pickerConfigQRCode);
    if (url == null) return;
    await addProfilesFromLinks(url.split('\n'));
  }

  /// Restores the stored previous version of [id] — files and metadata as one
  /// accepted generation — and only then re-applies the document. A version is
  /// restorable only when its integrity and candidate configurations validate. Any
  /// failure (absent snapshot, corrupt snapshot, failed file publish, failed
  /// metadata commit) returns false and never touches the live route: the
  /// profile keeps running whatever it ran before the attempt.
  Future<bool> rollbackProfile(int id, {
    String? expectedSnapshotSha256,
    Digest? damagedDocument,
  }) async {
    if (damagedDocument == null && _recovering.contains(id)) return false;
    if (_updates.containsKey(id)) return false;
    final profile = ref.read(profilesProvider).getProfile(id);
    if (profile == null) return false;
    final profilePath = await appPath.getProfilePath(id.toString());
    // No profile file means no accepted generation, hence no snapshot to
    // restore; refuse without touching the (possibly missing) directory.
    if (!await File(profilePath).exists()) {
      return false;
    }
    await resolveRollbackRotation(profilePath);
    // A previous restore still pending startup recovery must be reconciled
    // before another is begun; refuse rather than interleave with it.
    if (await hasProfileRestoreIntent(profilePath)) {
      return false;
    }
    final ProfileRollback snapshot;
    final String snapshotSha256;
    try {
      final working = await readRollbackWorking(profilePath);
      if (working == null ||
          (expectedSnapshotSha256 != null &&
              expectedSnapshotSha256 != working.snapshotSha256)) {
        return false;
      }
      final candidate = await loadProfileRollback(profilePath);
      if (candidate?.meta.revisionKey != working.revisionKey ||
          candidate?.meta.connectedAt != working.connectedAt) {
        return false;
      }
      snapshot = candidate!;
      snapshotSha256 = working.snapshotSha256;
      validateProfileRestore(snapshot);
    } catch (error) {
      commonPrint.log(
        'rollback($id) snapshot not restorable: ${compactError(error)}',
        logLevel: LogLevel.warning,
      );
      return false;
    }
    final restoredProfile = profile.copyWith(
      label: snapshot.meta.label,
      url: snapshot.meta.url,
      ageSecretKey: snapshot.meta.ageSecretKey,
      lastUpdateDate: snapshot.meta.lastUpdateDate,
      autoUpdateDuration: snapshot.meta.autoUpdateDuration,
      subscriptionInfo: snapshot.meta.subscriptionInfo,
      providerHeaders: snapshot.meta.providerHeaders,
      sendDeviceHeaders: snapshot.meta.sendDeviceHeaders,
      subscriptionVariants: snapshot.meta.subscriptionVariants,
    );
    final bool restored;
    try {
      if (damagedDocument != null) {
        if (snapshot.meta.url != profile.url ||
            snapshot.meta.ageSecretKey != profile.ageSecretKey ||
            sha256.convert(await File(profilePath).readAsBytes()) != damagedDocument ||
            ref.read(currentProfileIdProvider) != id ||
            ref.read(profilesProvider).getProfile(id) != profile ||
            _updates.containsKey(id)) {
          return false;
        }
      }
      restored = await restoreProfileRollbackAtomic(
        profilePath,
        snapshot,
        profile,
        expectedManifestSha256: snapshotSha256,
        commitMetadata: () async =>
            ref.read(profilesProvider.notifier).putAwaiting(restoredProfile),
        readMetadataDigest: () async {
          final row = await database.profilesDao.get(id);
          return row == null ? null : restoreMetadataDigest(row);
        },
        rollbackMetadata: () async =>
            ref.read(profilesProvider.notifier).putAwaiting(profile),
      );
    } catch (error) {
      commonPrint.log(
        'rollback($id) restore failed: ${compactError(error)}',
        logLevel: LogLevel.warning,
      );
      return false;
    }
    if (!restored) {
      commonPrint.log(
        'rollback($id) restore rolled back to the previous generation',
        logLevel: LogLevel.warning,
      );
      return false;
    }
    ref.read(profileDocumentChangesProvider.notifier).markChanged(id);
    if (id == ref.read(currentProfileIdProvider)) {
      unawaited(ref.read(setupActionProvider.notifier).reapplyPortalDocument());
      ref
          .read(setupActionProvider.notifier)
          .applyProfileDebounce(silence: true);
    }
    return true;
  }

  /// Restore exactly the row the user chose. The snapshot and live digests
  /// are checked again after the confirmation and during journaling.
  Future<bool> rollbackConfig(
    int id, {
    required String key,
    required String member,
    required ConfigRestoreTarget expected,
  }) async {
    if (_updates.containsKey(id)) return false;
    final profile = ref.read(profilesProvider).getProfile(id);
    if (profile == null) return false;
    final path = await appPath.getProfilePath(id.toString());
    try {
      await resolveRollbackRotation(path);
      if (await hasProfileRestoreIntent(path)) return false;
      final current = await readConfigRestoreTarget(path, key, member);
      if (current != expected) return false;
      final configSnapshot = await loadProfileRollback(path, configKey: key);
      final snapshot = configSnapshot ?? await loadProfileRollback(path);
      if (snapshot == null) return false;
      validateConfigRestore(snapshot, key, member);
      final priorVariant = snapshot.meta.subscriptionVariants
          .where(
            (variant) => key == 'simple:${variant.format.name}:${variant.id}',
          )
          .firstOrNull;
      if (key.startsWith('simple:') &&
          !key.endsWith(':legacy') &&
          (priorVariant == null ||
              !profile.subscriptionVariants.any(
                (variant) =>
                    variant.id == priorVariant.id &&
                    variant.format == priorVariant.format,
              ))) {
        return false;
      }
      final updated = priorVariant == null
          ? profile
          : profile.copyWith(
              subscriptionVariants: [
                for (final variant in profile.subscriptionVariants)
                  if (variant.id == priorVariant.id &&
                      variant.format == priorVariant.format)
                    priorVariant
                  else
                    variant,
              ],
            );
      final restored = await restoreConfigRollbackAtomic(
        path,
        snapshot,
        profile,
        member: member,
        expectedLiveSha256: expected.liveSha256,
        expectedSnapshotSha256: expected.snapshotSha256,
        configKey: configSnapshot == null ? null : key,
        restoredProfile: updated,
        commitMetadata: () async =>
            ref.read(profilesProvider.notifier).putAwaiting(updated),
        readMetadataDigest: () async {
          final row = await database.profilesDao.get(id);
          return row == null ? null : restoreMetadataDigest(row);
        },
        rollbackMetadata: () async =>
            ref.read(profilesProvider.notifier).putAwaiting(profile),
      );
      if (restored) {
        ref.read(profileDocumentChangesProvider.notifier).markChanged(id);
      }
      if (restored && id == ref.read(currentProfileIdProvider)) {
        unawaited(
          ref.read(setupActionProvider.notifier).reapplyPortalDocument(),
        );
        ref
            .read(setupActionProvider.notifier)
            .applyProfileDebounce(silence: true);
      }
      return restored;
    } catch (error) {
      commonPrint.log(
        'config restore failed: ${compactError(error)}',
        logLevel: LogLevel.warning,
      );
      return false;
    }
  }

  Future<void> clearEffect(int profileId) async {
    final profilePath = await appPath.getProfilePath(profileId.toString());
    final profileFile = File(profilePath);
    final isExists = await profileFile.exists();
    if (isExists) {
      await profileFile.safeDelete(recursive: true);
    }
    await clearProfileRollback(profilePath);
    await clearRollbackWorking(profilePath);
    await clearLiveWorking(profilePath);
    try {
      final error = await _core.clearEffect(profileId);
      if (error.isNotEmpty) {
        commonPrint.log(error, logLevel: LogLevel.warning);
      }
    } catch (error) {
      commonPrint.log(
        'clearEffect($profileId) failed: $error',
        logLevel: coreFailureLogLevel(error),
      );
    }
  }
}
