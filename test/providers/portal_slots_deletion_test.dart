import 'dart:io';

import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/app_paths.dart';
import '../helpers/scratch_temp.dart';
import '../helpers/test_profiles.dart';

class _NoFileDeletionProfilesAction extends ProfilesAction {
  @override
  Future<void> clearEffect(int profileId) async {}
}

class _StopSpy extends SetupAction {
  int stops = 0;

  @override
  void build() {}

  @override
  Future<bool> setRunning(bool running, {bool initialize = false}) async {
    if (!running) stops++;
    return true;
  }
}

Profile _profile(int id) => Profile(
  id: id,
  type: ProfileType.url,
  url: 'https://example.invalid/subscription/$id',
  label: 'Subscription $id',
  autoUpdateDuration: Duration.zero,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;

  setUpAll(() async {
    root = scratchTempDir('portal_slots_deletion_test');
    await useAppPaths(root);
  });

  tearDownAll(() => trashDir(root));

  test(
    'deleting the active Network subscription falls back to the surviving Simple slot',
    () async {
      SharedPreferences.setMockInitialValues({});
      final setup = _StopSpy();
      final container = ProviderContainer(
        overrides: [
          profilesProvider.overrideWith(
            () => TestProfiles([_profile(11), _profile(22)]),
          ),
          profilesActionProvider.overrideWith(
            _NoFileDeletionProfilesAction.new,
          ),
          setupActionProvider.overrideWith(() => setup),
        ],
      );
      addTearDown(container.dispose);
      globalState.container = container;
      container.read(currentProfileIdProvider.notifier).value = 11;
      container.read(patchClashConfigProvider.notifier).update((config) => config.copyWith(mode: Mode.rule));
      container.read(portalProfileSlotsProvider.notifier).restore((
        networkProfileId: 11,
        simpleProfileId: 22,
        simpleProfileFormat: SimplePortalFormat.xray,
        simpleProfileVariantId: null,
      ));
      container.read(runTimeProvider.notifier).value = 1;

      await container.read(profilesActionProvider.notifier).deleteProfile(11);

      expect(container.read(profilesProvider).map((profile) => profile.id), [
        22,
      ]);
      expect(container.read(portalProfileSlotsProvider), (
        networkProfileId: null,
        simpleProfileId: 22,
        simpleProfileFormat: SimplePortalFormat.xray,
        simpleProfileVariantId: null,
      ));
      expect(container.read(currentProfileIdProvider), 22);
      expect(container.read(patchClashConfigProvider).mode, Mode.global);
      expect(setup.stops, 1);
    },
  );
}
