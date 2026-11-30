import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/subscription_health.dart';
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

const _contentPadding = 16.0;

/// Both format lights on, which is the tallest card the page ever draws.
Future<SubscriptionHealth> _bothFormats(Profile profile) async => (
  mihomo: const FormatHealth(21, null),
  xray: const FormatHealth(17, null),
  wireguard: const FormatHealth(0, FormatProblem.missing),
  amnezia: false,
);

Profile _subscription(int index) => Profile.normal(
  label: 'profile $index',
  url: 'https://example.invalid/subscription/$index',
);

Future<ProviderContainer> _pumpProfiles(
  WidgetTester tester, {
  required List<Profile> profiles,
  required Size size,
}) async {
  tester.view.physicalSize = size;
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
  container.read(viewSizeProvider.notifier).value = size;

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

List<Rect> _cardRects(WidgetTester tester, List<Profile> profiles) => [
  for (final profile in profiles)
    tester.getRect(
      find.ancestor(
        of: find.text(profile.label),
        matching: find.byType(ProfileItem),
      ),
    ),
];

void main() {
  for (final size in const [
    Size(320, 900),
    Size(411, 900),
    Size(900, 900),
    Size(1400, 900),
  ]) {
    testWidgets(
      'subscriptions fill one full-width column at ${size.width.toInt()} dp',
      (tester) async {
        final profiles = [
          for (var index = 0; index < 6; index++) _subscription(index),
        ];
        await _pumpProfiles(tester, profiles: profiles, size: size);

        // Content-sized cards are lazy: inspect every row in the frame where
        // it is built, comparing neighbors only in the same scroll position.
        final list = find.byKey(profilesStoreKey);
        final scrollableFinder = find.descendant(
          of: list,
          matching: find.byType(Scrollable),
        );
        var checkedNeighbors = 0;
        for (var index = 0; index < profiles.length; index++) {
          final profile = profiles[index];
          await tester.scrollUntilVisible(
            find.text(profile.label),
            300,
            scrollable: scrollableFinder,
          );
          final rect = _cardRects(tester, [profile]).single;
          expect(rect.left, closeTo(_contentPadding, 0.5), reason: '$size');
          expect(
            rect.right,
            closeTo(size.width - _contentPadding, 0.5),
            reason: '$size',
          );
          if (index + 1 < profiles.length &&
              find.text(profiles[index + 1].label).evaluate().isNotEmpty) {
            final next = _cardRects(tester, [profiles[index + 1]]).single;
            expect(
              next.top,
              greaterThan(rect.bottom),
              reason: 'card ${index + 1} must sit below card $index at $size',
            );
            checkedNeighbors++;
          }
        }
        expect(checkedNeighbors, greaterThan(0));
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('the column scrolls down to the last subscription', (
    tester,
  ) async {
    final profiles = [
      for (var index = 0; index < 30; index++) _subscription(index),
    ];
    await _pumpProfiles(tester, profiles: profiles, size: const Size(411, 600));

    final scrollable = tester.state<ScrollableState>(
      find.descendant(
        of: find.byKey(profilesStoreKey),
        matching: find.byType(Scrollable),
      ),
    );
    expect(scrollable.position.axis, Axis.vertical);
    expect(scrollable.position.pixels, 0);
    expect(
      scrollable.position.maxScrollExtent,
      greaterThan(0),
      reason: 'thirty subscriptions do not fit one phone screen',
    );
    expect(find.text(profiles.last.label), findsNothing);

    await tester.scrollUntilVisible(
      find.text(profiles.last.label),
      420,
      scrollable: find.descendant(
        of: find.byKey(profilesStoreKey),
        matching: find.byType(Scrollable),
      ),
      maxScrolls: 40,
    );

    expect(scrollable.position.pixels, greaterThan(0));
    expect(find.text(profiles.last.label), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a full-width card still fits both format indicators', (
    tester,
  ) async {
    final profiles = [
      for (var index = 0; index < 3; index++) _subscription(index),
    ];
    await _pumpProfiles(tester, profiles: profiles, size: const Size(411, 900));

    final card = _cardRects(tester, profiles).first;
    final mihomo = tester.getRect(find.text('Mihomo').first);
    final xray = tester.getRect(find.text('Xray').first);
    final xrayInfo = tester.getRect(
      find.byKey(const Key('format-info-xray')).first,
    );

    expect(mihomo.top, greaterThanOrEqualTo(card.top));
    expect(xray.top, greaterThanOrEqualTo(mihomo.bottom));
    expect(xrayInfo.bottom, lessThanOrEqualTo(card.bottom));
    expect(tester.takeException(), isNull);
  });
}
