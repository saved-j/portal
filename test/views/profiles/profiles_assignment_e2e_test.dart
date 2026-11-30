import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/subscription_health.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/profiles/profiles.dart';
import 'package:fl_clash/views/profiles/subscription_lights.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_app.dart';
import '../../helpers/test_profiles.dart';

/// Both format lights usable, the shape a dual-format subscription carries.
Future<SubscriptionHealth> _bothFormats(Profile profile) async => (
  mihomo: const FormatHealth(21, null),
  xray: const FormatHealth(17, null),
  wireguard: const FormatHealth(0, FormatProblem.missing),
  amnezia: false,
);

Profile _subscription(int id) => Profile.normal(
  label: 'profile $id',
  url: 'https://example.invalid/subscription/$id',
).copyWith(id: id);

Future<ProviderContainer> _pumpProfiles(
  WidgetTester tester, {
  required List<Profile> profiles,
}) async {
  tester.view.physicalSize = const Size(411, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final container = ProviderContainer(
    overrides: [
      profilesProvider.overrideWith(() => TestProfiles(profiles)),
      currentProfileIdProvider.overrideWithBuild((_, _) => profiles.first.id),
    ],
  );
  addTearDown(container.dispose);
  globalState.container = container;
  container.read(viewSizeProvider.notifier).value = const Size(411, 900);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        navigatorKey: globalState.navigatorKey,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          AppUiLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.delegate.supportedLocales,
        builder: (context, child) => wrapAppScopes(context, child!),
        home: const ProfilesView(readHealth: _bothFormats),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  return container;
}

void main() {
  testWidgets(
    'checking a format on the Profiles page assigns that subscription slot',
    (tester) async {
      final container = await _pumpProfiles(
        tester,
        profiles: [_subscription(1), _subscription(2)],
      );

      // The real page renders both a Network and a Simple choice per card.
      expect(find.byKey(const Key('format-select-mihomo')), findsWidgets);
      expect(find.byKey(const Key('format-select-xray')), findsWidgets);

      // Assign profile 1's Mihomo to the Network slot from the actual page.
      await tester.tap(find.byKey(const Key('format-select-mihomo')).first);
      await tester.pump();

      expect(
        container.read(portalProfileSlotsProvider).networkProfileId,
        1,
        reason: 'Tapping the Network checkbox on the page must assign the slot.',
      );

      // Assign profile 1's Xray to the Simple slot as well.
      await tester.tap(find.byKey(const Key('format-select-xray')).first);
      await tester.pump();

      final slots = container.read(portalProfileSlotsProvider);
      expect(slots.simpleProfileId, 1);
      expect(slots.simpleProfileFormat, SimplePortalFormat.xray);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'unchecking a format on the Profiles page clears only that slot',
    (tester) async {
      final container = await _pumpProfiles(
        tester,
        profiles: [_subscription(1)],
      );
      container.read(portalProfileSlotsProvider.notifier).restore((
        networkProfileId: 1,
        simpleProfileId: 1,
        simpleProfileFormat: SimplePortalFormat.xray,
        simpleProfileVariantId: null,
      ));
      await tester.pump();

      await tester.tap(find.byKey(const Key('format-select-mihomo')).first);
      await tester.pump();

      final slots = container.read(portalProfileSlotsProvider);
      expect(slots.networkProfileId, isNull);
      expect(slots.simpleProfileId, 1);
    },
  );
}
