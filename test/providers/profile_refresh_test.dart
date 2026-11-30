import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:fl_clash/common/constant.dart';
import 'package:fl_clash/core/controller.dart';
import 'package:fl_clash/core/interface.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/action.dart';
import 'package:fl_clash/providers/config.dart';
import 'package:fl_clash/providers/core.dart';
import 'package:fl_clash/providers/database.dart';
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
    root = scratchTempDir('profile_refresh_test');
    await useAppPaths(root);
    await AppLocalizations.load(const Locale('en'));
  });

  tearDownAll(() => trashDir(root));

  setUp(() {
    core = _MockCoreHandlerInterface();
    when(() => core.validateConfig(any())).thenAnswer((_) async => '');
  });

  (ProviderContainer, ProfilesAction, ApplyRecordingSetupAction) buildContainer(
    List<Profile> profiles,
  ) {
    final container = ProviderContainer(
      overrides: [
        currentProfileIdProvider.overrideWithBuild(
          (_, _) => profiles.isEmpty ? null : profiles.first.id,
        ),
        profilesProvider.overrideWith(() => TestProfiles(profiles)),
        coreHandlerProvider.overrideWithValue(CoreController.scoped(core)),
        setupActionProvider.overrideWith(ApplyRecordingSetupAction.new),
      ],
    );
    addTearDown(container.dispose);
    final setupAction =
        container.read(setupActionProvider.notifier)
            as ApplyRecordingSetupAction;
    final action = container.read(profilesActionProvider.notifier);
    return (container, action, setupAction);
  }

  group('an identical refresh', () {
    test('does not reapply the core and leaves the update date', () async {
      final profile = Profile.normal(
        label: 'Sub',
        url: 'https://sub.example.com/x',
        sendDeviceHeaders: false,
      );
      final accepted = await profile.saveFile(_bytes(_nodeBody), validate: _ok);
      final (container, action, setupAction) = buildContainer([accepted]);

      // The panel answers with the same bytes the engine already runs.
      action.fetch = (url, {timeout = downloadTimeoutDuration, headers = const {}}) async =>
          _answer(url, _bytes(_nodeBody));

      await action.updateProfile(accepted);

      expect(setupAction.applyCount, 0);
      final stored = container.read(profilesProvider).single;
      expect(stored.lastUpdateDate, accepted.lastUpdateDate);
      // Nothing was put either: the record (and its counters) stay as they were.
      expect(stored.subscriptionInfo, isNull);
      expect(stored.providerHeaders, isEmpty);
    });
  });

  group('a failed refresh', () {
    test('skips one next due update of that profile, then resumes', () async {
      final profile = Profile.normal(
        label: 'Sub',
        url: 'https://sub.example.com/x',
        sendDeviceHeaders: false,
      ).copyWith(
        lastUpdateDate: DateTime.now().subtract(const Duration(days: 10)),
      );
      final (_, action, _) = buildContainer([profile]);

      var engineCalls = 0;
      action.fetch = (url, {timeout = downloadTimeoutDuration, headers = const {}}) async {
        // Only the engine fetch carries no user-agent; the xray probe does.
        if (!headers.containsKey('User-Agent')) {
          engineCalls++;
          if (engineCalls == 1) throw StateError('panel down');
        }
        return _answer(url, _bytes(_nodeBody));
      };

      // Pass 1: the refresh fails and is recorded.
      expect(await action.autoUpdateProfiles(), isEmpty);
      expect(engineCalls, 1);

      // Pass 2: the next due update is skipped, no fetch is made.
      expect(await action.autoUpdateProfiles(), isEmpty);
      expect(engineCalls, 1);

      // Pass 3: the profile is due again and the panel answers.
      expect(await action.autoUpdateProfiles(), {profile.id});
      expect(engineCalls, 2);
    });
  });
}

Future<String> _ok(String path, String key) async => '';
