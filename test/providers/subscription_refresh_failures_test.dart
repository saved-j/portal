import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:fl_clash/common/constant.dart';
import 'package:fl_clash/core/controller.dart';
import 'package:fl_clash/core/interface.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:riverpod/riverpod.dart';

import '../helpers/app_paths.dart';
import '../helpers/scratch_temp.dart';
import '../helpers/setup_actions.dart';
import '../helpers/test_profiles.dart';

class _MockCoreHandlerInterface extends Mock implements CoreHandlerInterface {}

const _nodeBody = '''
proxies:
  - name: de-3
    type: ss
    server: de-3.example.com
    port: 443
''';

const _changedBody = '''
proxies:
  - name: de-4
    type: ss
    server: de-4.example.com
    port: 443
''';

class _ThrowingProfiles extends TestProfiles {
  _ThrowingProfiles(super.profiles);

  @override
  Future<void> putAwaiting(Profile profile) async {
    throw StateError('metadata commit failed');
  }
}

class _BlockingProfilesAction extends ProfilesAction {
  final blocked = Completer<void>();
  final gate = Completer<void>();

  @override
  Future<Profile> download(Profile profile, {bool Function()? isCurrent}) async {
    blocked.complete();
    await gate.future;
    return profile.copyWith(lastUpdateDate: DateTime.now());
  }
}

Uint8List _bytes(String body) => Uint8List.fromList(utf8.encode(body));

Response<Uint8List> _answer(String url, Uint8List body) => Response(
  requestOptions: RequestOptions(path: url),
  statusCode: 200,
  data: body,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;
  late _MockCoreHandlerInterface core;

  setUpAll(() async {
    root = scratchTempDir('subscription_refresh_failures_test');
    await useAppPaths(root);
    await AppLocalizations.load(const Locale('en'));
  });

  tearDownAll(() => trashDir(root));

  setUp(() {
    core = _MockCoreHandlerInterface();
    when(() => core.validateConfig(any())).thenAnswer((_) async => '');
  });

  (ProviderContainer, ProfilesAction) buildContainer(
    List<Profile> profiles, {
    Profiles? profilesNotifier,
    ProfilesAction? actionNotifier,
  }) {
    final container = ProviderContainer(
      overrides: [
        currentProfileIdProvider.overrideWithBuild(
          (_, _) => profiles.isEmpty ? null : profiles.first.id,
        ),
        profilesProvider.overrideWith(
          () => profilesNotifier ?? TestProfiles(profiles),
        ),
        coreHandlerProvider.overrideWithValue(CoreController.scoped(core)),
        setupActionProvider.overrideWith(ApplyRecordingSetupAction.new),
        if (actionNotifier != null)
          profilesActionProvider.overrideWith(() => actionNotifier),
      ],
    );
    addTearDown(container.dispose);
    final action = container.read(profilesActionProvider.notifier);
    return (container, action);
  }

  Set<int> failures(ProviderContainer container) =>
      container.read(subscriptionRefreshFailuresProvider);

  test('a failed background refresh marks the subscription until a success', () async {
    final profile = Profile.normal(
      label: 'Sub',
      url: 'https://sub.example.com/x',
      sendDeviceHeaders: false,
    ).copyWith(lastUpdateDate: DateTime.now().subtract(const Duration(days: 10)));
    final (container, action) = buildContainer([profile]);

    var engineCalls = 0;
    action.fetch = (
      url, {
      timeout = downloadTimeoutDuration,
      headers = const {},
    }) async {
      if (!headers.containsKey('User-Agent')) {
        engineCalls++;
        if (engineCalls == 1) throw StateError('panel down');
      }
      return _answer(url, _bytes(_nodeBody));
    };

    // Pass 1: the refresh fails and the subscription is marked.
    expect(await action.autoUpdateProfiles(), isEmpty);
    expect(failures(container), contains(profile.id));

    // Pass 2: the next due pass is skipped, the mark stays.
    expect(await action.autoUpdateProfiles(), isEmpty);
    expect(failures(container), contains(profile.id));

    // Pass 3: the panel answers again, the mark clears.
    expect(await action.autoUpdateProfiles(), {profile.id});
    expect(failures(container), isNot(contains(profile.id)));
  });

  test('an identical accepted response is a no-op that clears the mark', () async {
    final profile = Profile.normal(
      label: 'Sub',
      url: 'https://sub.example.com/x',
      sendDeviceHeaders: false,
    );
    final accepted = await profile.saveFile(_bytes(_nodeBody), validate: _ok);
    final (container, action) = buildContainer([accepted]);
    final setupAction =
        container.read(setupActionProvider.notifier) as ApplyRecordingSetupAction;

    // A prior background refresh had failed.
    await container
        .read(subscriptionRefreshFailuresProvider.notifier)
        .markFailed(accepted.id);
    expect(failures(container), contains(accepted.id));

    action.fetch = (
      url, {
      timeout = downloadTimeoutDuration,
      headers = const {},
    }) async => _answer(url, _bytes(_nodeBody));

    await action.updateProfile(accepted);

    // True no-op: nothing reapplied, the date untouched, and the mark cleared.
    expect(setupAction.applyCount, 0);
    final stored = container.read(profilesProvider).single;
    expect(stored.lastUpdateDate, accepted.lastUpdateDate);
    expect(failures(container), isNot(contains(accepted.id)));
  });

  test('a stale concurrent edit does not clear the failure mark', () async {
    final profile = Profile.normal(
      label: 'Sub',
      url: 'https://sub.example.com/x',
      sendDeviceHeaders: false,
    ).copyWith(lastUpdateDate: DateTime.now().subtract(const Duration(days: 10)));
    final action = _BlockingProfilesAction();
    final (container, _) = buildContainer([profile], actionNotifier: action);
    await container
        .read(subscriptionRefreshFailuresProvider.notifier)
        .markFailed(profile.id);

    final updating = action.updateProfile(profile);
    await action.blocked.future;
    // A newer revision lands while the download is still in flight.
    container.read(profilesProvider.notifier).put(
      profile.copyWith(lastUpdateDate: DateTime.now()),
    );
    action.gate.complete();
    await updating;

    // The stale update was not an accepted success: the mark stays.
    expect(failures(container), contains(profile.id));
  });

  test('a failed metadata commit does not clear the failure mark', () async {
    final profile = Profile.normal(
      label: 'Sub',
      url: 'https://sub.example.com/x',
      sendDeviceHeaders: false,
    );
    final accepted = await profile.saveFile(_bytes(_nodeBody), validate: _ok);
    final (container, action) = buildContainer(
      [accepted],
      profilesNotifier: _ThrowingProfiles([accepted]),
    );
    await container
        .read(subscriptionRefreshFailuresProvider.notifier)
        .markFailed(accepted.id);

    // The panel now answers with different content: a changed refresh.
    action.fetch = (
      url, {
      timeout = downloadTimeoutDuration,
      headers = const {},
    }) async => _answer(url, _bytes(_changedBody));

    await expectLater(
      action.updateProfile(accepted),
      throwsA(isA<StateError>()),
    );

    // The changed generation was never committed: the mark stays.
    expect(failures(container), contains(accepted.id));
  });

  test('a failure mark survives a cold restart', () async {
    final profile = Profile.normal(
      label: 'Sub',
      url: 'https://sub.example.com/x',
      sendDeviceHeaders: false,
    );
    final (container1, _) = buildContainer([profile]);
    await container1
        .read(subscriptionRefreshFailuresProvider.notifier)
        .markFailed(profile.id);
    expect(failures(container1), contains(profile.id));

    // A cold restart is a brand-new container over the same app data dir.
    final (container2, _) = buildContainer([profile]);
    await container2.read(subscriptionRefreshFailuresProvider.notifier).ready;
    expect(failures(container2), contains(profile.id));
  });

  test('deleting a profile clears and persists its failure mark', () async {
    final profile = Profile.normal(
      label: 'Sub',
      url: 'https://sub.example.com/x',
      sendDeviceHeaders: false,
    );
    final (container1, _) = buildContainer([profile]);
    await container1
        .read(subscriptionRefreshFailuresProvider.notifier)
        .markFailed(profile.id);

    // The profile is gone, so its mark can never be cleared by a refresh.
    await container1
        .read(subscriptionRefreshFailuresProvider.notifier)
        .forget(profile.id);
    expect(failures(container1), isNot(contains(profile.id)));

    // The clear also survives a restart: no stale id lingers on disk.
    final (container2, _) = buildContainer([profile]);
    await container2.read(subscriptionRefreshFailuresProvider.notifier).ready;
    expect(failures(container2), isNot(contains(profile.id)));
  });

  test('concurrent markFailed for different ids loses no id', () async {
    final p1 = Profile.normal(
      label: 'Sub1',
      url: 'https://sub1.example.com/x',
      sendDeviceHeaders: false,
    );
    final p2 = Profile.normal(
      label: 'Sub2',
      url: 'https://sub2.example.com/x',
      sendDeviceHeaders: false,
    );
    final (container, _) = buildContainer([p1, p2]);
    final notifier = container.read(
      subscriptionRefreshFailuresProvider.notifier,
    );
    await notifier.ready;

    await Future.wait([
      notifier.markFailed(p1.id),
      notifier.markFailed(p2.id),
    ]);

    expect(failures(container), containsAll([p1.id, p2.id]));

    // The serialized writes persist both ids across a restart.
    final (container2, _) = buildContainer([p1, p2]);
    await container2.read(subscriptionRefreshFailuresProvider.notifier).ready;
    expect(failures(container2), containsAll([p1.id, p2.id]));
  });
}

Future<String> _ok(String path, String key) async => '';
