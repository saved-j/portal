import 'package:fl_clash/core/portal_feed.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_profiles.dart';

Profile _profile(int id) => Profile(
  id: id,
  type: ProfileType.url,
  url: 'https://example.invalid/subscription/$id',
  label: 'Subscription $id',
  autoUpdateDuration: Duration.zero,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a subscription with three feed strikes still enters its mode', () async {
    final container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(() => TestProfiles([_profile(11)])),
        safeModeProvider.overrideWithValue(true),
      ],
    );
    addTearDown(container.dispose);
    container.read(currentProfileIdProvider.notifier).value = 11;
    container.read(portalProfileSlotsProvider.notifier).restore((
      networkProfileId: 11,
      simpleProfileId: null,
      simpleProfileFormat: null,
      simpleProfileVariantId: null,
    ));
    container
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.rule));

    // Three failed fetches in a row used to take the mode off every entry.
    for (var i = 0; i < portalFeedStrikeLimit; i++) {
      portalFeeds.note(PortalFeed.engine, ok: false, reason: 'http 502');
    }
    // The counter still records the strikes — it is the feed's own observation.
    expect(portalFeeds.denialOf(PortalFeed.engine), isNotNull);

    final result = await container
        .read(setupActionProvider.notifier)
        .pickMode(Mode.rule);

    // The accepted profile stays usable: refresh strikes are not a mode gate.
    expect(result.ok, isTrue);
  });
}
