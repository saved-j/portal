import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/subscription_health.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/popup.dart';
import 'package:fl_clash/ui/qr_code.dart';
import 'package:fl_clash/views/profiles/edit.dart';
import 'package:fl_clash/views/profiles/extend/extend.dart';
import 'package:fl_clash/views/profiles/profiles.dart';
import 'package:fl_clash/views/profiles/subscription_lights.dart';
import 'package:fl_clash/views/profiles/subscription_share.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pairing.dart';
import '../../helpers/test_app.dart';
import '../../helpers/test_profiles.dart';

class _ProfilesActionWithoutDatabase extends ProfilesAction {
  final refreshed = <int>[];

  @override
  Future<void> updateProfile(
    Profile profile, {
    bool showLoading = false,
  }) async {
    refreshed.add(profile.id);
  }

  @override
  Future<List<Profile>> providerUsers(Profile profile) async => [];

  @override
  Future<void> deleteProfile(int id) =>
      ref.read(profilesProvider.notifier).del(id);
}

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
  bool mobile = false,
  bool updating = false,
  bool reduceMotion = false,
  FakeTransport? transport,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final container = ProviderContainer(
    overrides: [
      if (transport != null)
        pairingTransportProvider.overrideWithValue(transport),
      profilesProvider.overrideWith(() => TestProfiles(profiles)),
      profilesActionProvider.overrideWith(_ProfilesActionWithoutDatabase.new),
      if (mobile) isMobileViewProvider.overrideWith((_) => true),
      if (updating)
        for (final profile in profiles)
          isUpdatingProvider(profile.updatingKey).overrideWithValue(true),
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
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(disableAnimations: reduceMotion),
          child: wrapAppScopes(context, child!),
        ),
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
  for (final reduced in [false, true]) {
    testWidgets(
      'receive button toggles and releases the session (reduced: $reduced)',
      (tester) async {
        final transport = FakeTransport();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await _pumpProfiles(
          tester,
          profiles: List.generate(5, _subscription),
          size: const Size(411, 800),
          reduceMotion: reduced,
          transport: transport,
        );
        final toggle = find.byKey(const Key('receive-qr-toggle'));
        final qr = find.byKey(const ValueKey('receive-subscription-qr'));
        double position() => tester.getTopLeft(find.text('profile 0')).dy;
        expect(qr, findsNothing);
        expect(transport.session, isNull);
        final closed = position();
        await tester.tap(toggle);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 80));
        final opening = position();
        await tester.pumpAndSettle();
        final open = position();
        expect(open, greaterThan(closed));
        expect(
          opening,
          reduced ? equals(open) : inExclusiveRange(closed, open),
        );
        expect(qr.hitTestable(), findsOneWidget);
        final session = transport.session!;
        await tester.tap(toggle);
        await tester.pump();
        expect(session.closed, isTrue);
        expect(qr, findsNothing);
        await tester.pump(const Duration(milliseconds: 80));
        expect(
          position(),
          reduced ? equals(closed) : inExclusiveRange(closed, open),
        );
        await tester.pumpAndSettle();
        expect(position(), closed);
        await tester.pump(const Duration(minutes: 5));
        expect(transport.session, same(session));
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  for (final count in [6, 30]) {
    testWidgets('receive header folds and returns with $count tickets', (
      tester,
    ) async {
      final profiles = List.generate(count, _subscription);
      final transport = FakeTransport();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await _pumpProfiles(
        tester,
        profiles: profiles,
        size: const Size(411, 800),
        transport: transport,
      );
      await tester.pumpAndSettle();
      expect(transport.session, isNull);
      await tester.tap(find.byKey(const Key('receive-qr-toggle')));
      await tester.pumpAndSettle();
      final first = transport.session!;
      expect(find.textContaining('05:00'), findsOneWidget);
      final header = find.byKey(const ValueKey('scan-subscription-qr'));
      expect(header.hitTestable(), findsOneWidget);
      final list = find.byKey(profilesStoreKey);
      await tester.dragFrom(const Offset(100, 690), const Offset(0, -505));
      await tester.pumpAndSettle();
      expect(header.hitTestable(), findsNothing);
      expect(first.closed, isTrue);
      await tester.pump(const Duration(minutes: 5));
      expect(transport.session, same(first));
      expect(tester.getRect(list).top, lessThan(150));
      final scroll = tester.state<ScrollableState>(
        find.descendant(of: list, matching: find.byType(Scrollable)),
      );
      scroll.position.jumpTo(0);
      await tester.pumpAndSettle();
      expect(header.hitTestable(), findsOneWidget);
      expect(
        tester.getRect(header).bottom,
        lessThan(tester.getRect(find.text(profiles.first.label)).top),
      );
      expect(transport.session, isNot(same(first)));
      expect(find.textContaining('05:00'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  for (final size in const [Size(320, 900), Size(411, 900), Size(740, 900)]) {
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

  testWidgets('a lone ticket keeps one column width on a wide pane', (
    tester,
  ) async {
    final profile = _subscription(0);
    await _pumpProfiles(
      tester,
      profiles: [profile],
      size: const Size(900, 900),
    );
    final rect = _cardRects(tester, [profile]).single;
    expect(rect.left, closeTo(_contentPadding, 0.5));
    expect(
      rect.width,
      lessThan(900 / 2),
      reason: 'a single ticket must not stretch across a wide pane',
    );
    expect(rect.right, lessThan(900 - _contentPadding - 100));
  });

  for (final (width, columns, count) in [
    (900.0, 2, 5),
    (1400.0, 3, 7),
    (1400.0, 3, 31),
  ]) {
    testWidgets('$count tickets flow into $columns columns at $width dp', (
      tester,
    ) async {
      final profiles = List.generate(count, _subscription);
      await _pumpProfiles(tester, profiles: profiles, size: Size(width, 1200));
      final first = _cardRects(tester, profiles.take(columns + 1).toList());
      expect(first.first.left, closeTo(_contentPadding, .5));
      expect(first[columns - 1].right, closeTo(width - _contentPadding, .5));
      for (var i = 1; i < columns; i++) {
        expect(first[i].top, first.first.top);
        expect(first[i].width, closeTo(first.first.width, .5));
        expect(first[i].left, greaterThan(first[i - 1].right));
      }
      expect(first.last.top, greaterThan(first.first.bottom));
      expect(first.last.left, first.first.left);
      await tester.scrollUntilVisible(
        find.text(profiles.last.label),
        350,
        scrollable: find.descendant(
          of: find.byKey(profilesStoreKey),
          matching: find.byType(Scrollable),
        ),
      );
      final last = _cardRects(tester, [profiles.last]).single;
      expect(last.left, first.first.left);
      expect(last.width, closeTo(first.first.width, .5));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a short list rests against the bottom inset', (tester) async {
    final profile = _subscription(1);
    await _pumpProfiles(
      tester,
      profiles: [profile],
      size: const Size(411, 900),
    );
    final list = tester.getRect(find.byKey(profilesStoreKey));
    final card = _cardRects(tester, [profile]).single;
    expect(list.bottom, 900);
    expect(card.bottom, closeTo(list.bottom - 16, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('four short tickets share the bottom edge on a tall screen', (
    tester,
  ) async {
    final profiles = [
      for (var index = 0; index < 4; index++) _subscription(index),
    ];
    await _pumpProfiles(
      tester,
      profiles: profiles,
      size: const Size(1400, 1600),
    );
    final list = tester.getRect(find.byKey(profilesStoreKey));
    final last = _cardRects(tester, [profiles.last]).single;
    expect(list.bottom, 1600);
    expect(last.bottom, closeTo(list.bottom - 16, 1));
    expect(tester.takeException(), isNull);
  });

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

  testWidgets(
    'resizing reflows variable-height tickets without covering another row',
    (tester) async {
      final profiles = List.generate(4, _subscription);
      await _pumpProfiles(
        tester,
        profiles: profiles,
        size: const Size(900, 1200),
      );
      final qr = find.byKey(Key('profile-qr-${profiles.first.id}'));
      await tester.tap(qr);
      await tester.pumpAndSettle();
      final wide = _cardRects(tester, profiles);
      expect(wide.first.top, wide[1].top);
      expect(wide[2].top, greaterThan(wide.first.bottom));
      expect(wide[2].top, greaterThan(wide[1].bottom));
      await tester.tap(qr);
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(411, 1200);
      await tester.pumpAndSettle();
      final narrow = _cardRects(tester, profiles);
      for (var i = 1; i < narrow.length; i++) {
        expect(narrow[i].top, greaterThan(narrow[i - 1].bottom));
        expect(narrow[i].left, narrow.first.left);
      }
      // A width change is not a reveal: the closed stub must not briefly
      // stack above the ticket or animate from the previous width.
      tester.view.physicalSize = const Size(320, 1200);
      await tester.pump();
      final resized = tester.getSize(qr);
      await tester.pumpAndSettle();
      expect(tester.getSize(qr), resized);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('rail and timestamp refresh only their own ticket', (
    tester,
  ) async {
    final profiles = [
      _subscription(0),
      _subscription(1).copyWith(lastUpdateDate: DateTime.now()),
    ];
    final container = await _pumpProfiles(
      tester,
      profiles: profiles,
      size: const Size(900, 900),
    );
    final action =
        container.read(profilesActionProvider.notifier)
            as _ProfilesActionWithoutDatabase;
    for (final name in ['refresh', 'updated']) {
      await tester.tap(find.byKey(Key('profile-$name-${profiles.last.id}')));
      await tester.pump();
      // Loading.stop holds the tag for one second after the refresh.
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
    }
    expect(action.refreshed, [profiles.last.id, profiles.last.id]);
  });

  Future<void> choose(
    WidgetTester tester,
    Profile profile,
    String label,
  ) async {
    final button = find.byKey(
      Key('profile-${label.toLowerCase()}-${profile.id}'),
    );
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  testWidgets('outside tap restores both tickets after changing restore mode', (
    tester,
  ) async {
    final list = [_subscription(1), _subscription(2)];
    await _pumpProfiles(tester, profiles: list, size: const Size(320, 900));
    for (final item in list) {
      await choose(tester, item, 'Restore');
      expect(find.byKey(const Key('format-restore-mihomo')), findsOneWidget);
      expect(find.byType(Checkbox), findsNWidgets(2));
    }
    await tester.tapAt(const Offset(5, 15));
    await tester.pumpAndSettle();
    expect(find.byType(Checkbox), findsNWidgets(4));
  });
  testWidgets('wide long press retains the secondary context menu', (
    tester,
  ) async {
    final profile = _subscription(1);
    await _pumpProfiles(
      tester,
      profiles: [profile],
      size: const Size(411, 900),
    );
    await tester.longPress(find.text(profile.label));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(CommonPopupMenu), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('update disables QR and all five actions', (tester) async {
    final item = _subscription(1);
    await _pumpProfiles(
      tester,
      profiles: [item],
      size: const Size(411, 900),
      updating: true,
    );
    expect(
      tester.widget<InkWell>(find.byKey(Key('profile-qr-${item.id}'))).onTap,
      isNull,
    );
    for (final name in ['refresh', 'edit', 'details', 'delete', 'restore']) {
      expect(
        tester
            .widget<IconButton>(find.byKey(Key('profile-$name-${item.id}')))
            .onPressed,
        isNull,
      );
    }
    expect(find.byType(QrCodeView), findsNothing);
  });
  testWidgets('details belong to the chosen ticket, not the current profile', (
    tester,
  ) async {
    final current = _subscription(1);
    final other = _subscription(2);
    await _pumpProfiles(
      tester,
      profiles: [current, other],
      size: const Size(411, 900),
    );
    await tester.pump();
    await choose(tester, other, 'Details');
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text(other.realLabel),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('extension action opens the existing extension view', (
    tester,
  ) async {
    final profile = _subscription(2);
    await _pumpProfiles(
      tester,
      profiles: [_subscription(1), profile],
      size: const Size(411, 900),
      mobile: true,
    );
    await tester.pump();
    expect(find.byKey(Key('profile-extend-${profile.id}')), findsNothing);
    await choose(tester, profile, 'Details');
    await tester.pumpAndSettle();
    final extend = find.byKey(Key('profile-extend-${profile.id}'));
    expect(
      find.descendant(of: find.byType(AlertDialog), matching: extend),
      findsOneWidget,
    );
    await tester.tap(extend);
    await tester.pumpAndSettle();
    expect(find.byType(ExtendView), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('selected ticket also offers Extend in its details sheet', (
    tester,
  ) async {
    final profile = _subscription(1);
    await _pumpProfiles(
      tester,
      profiles: [profile],
      size: const Size(411, 900),
      mobile: true,
    );
    await choose(tester, profile, 'Details');
    await tester.pumpAndSettle();
    final extend = find.byKey(Key('profile-extend-${profile.id}'));
    expect(extend, findsOneWidget);
    await tester.tap(extend);
    await tester.pumpAndSettle();
    expect(find.byType(ExtendView), findsOneWidget);
  });

  testWidgets('delete button asks for confirmation before removal', (
    tester,
  ) async {
    final profile = _subscription(1);
    final container = await _pumpProfiles(
      tester,
      profiles: [profile],
      size: const Size(411, 900),
    );
    await tester.pump();
    await choose(tester, profile, 'Delete');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(container.read(profilesProvider), contains(profile));
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(
      find.text(
        AppLocalizations.of(tester.element(find.byType(ProfileItem))).delete,
      ),
      findsWidgets,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('edit button opens the profile editor', (tester) async {
    final profile = _subscription(1);
    await _pumpProfiles(
      tester,
      profiles: [profile],
      size: const Size(411, 900),
      mobile: true,
    );

    await tester.pump();
    await choose(tester, profile, 'Edit');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(EditProfileView), findsOneWidget);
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
    final mihomo = tester.getRect(
      find.byKey(const Key('format-option-mihomo')).first,
    );
    final xray = tester.getRect(
      find.byKey(const Key('format-option-xray')).first,
    );
    final qr = tester.getRect(
      find.byKey(Key('profile-qr-${profiles.first.id}')),
    );

    expect(mihomo.top, greaterThanOrEqualTo(card.top));
    expect(xray.top, greaterThanOrEqualTo(mihomo.bottom));
    expect(xray.left, greaterThanOrEqualTo(qr.right));
    expect(mihomo.bottom, lessThanOrEqualTo(card.bottom));
    expect(tester.takeException(), isNull);
  });
}
