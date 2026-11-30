import 'dart:ui' show CheckedState, Tristate;

import 'package:fl_clash/core/subscription_health.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/views/profiles/profiles.dart';
import 'package:fl_clash/views/profiles/subscription_lights.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/test_app.dart';

SubscriptionHealth _dual() => (
  mihomo: const FormatHealth(4, null),
  xray: const FormatHealth(3, null),
  wireguard: const FormatHealth(0, FormatProblem.missing),
  amnezia: false,
);

SubscriptionHealth _none() => (
  mihomo: const FormatHealth(0, FormatProblem.missing),
  xray: const FormatHealth(0, FormatProblem.missing),
  wireguard: const FormatHealth(0, FormatProblem.missing),
  amnezia: false,
);

Profile _subscription(int id) => Profile.normal(
  label: 'Subscription $id',
  url: 'https://example.invalid/subscription/$id',
).copyWith(id: id);

Future<ProviderContainer> _pumpCard(
  WidgetTester tester, {
  required Profile profile,
  required SubscriptionHealthReader readHealth,
  double width = 411,
}) async {
  await tester.binding.setSurfaceSize(Size(width, 900));
  final container = ProviderContainer();
  addTearDown(container.dispose);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: TestApp(
        locale: const Locale('en'),
        child: Scaffold(
          body: ProfileItem(
            profile: profile,
            groupValue: null,
            onChanged: (_) {},
            readHealth: readHealth,
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return container;
}

void main() {
  testWidgets(
    'format options are full-width tap targets under the heading',
    (tester) async {
      await _pumpCard(tester, profile: _subscription(1), readHealth: (_) async => _dual());

      // The title, the trailing timestamp and both options are all on screen.
      expect(find.text('Subscription 1'), findsOneWidget);
      expect(find.byKey(const ValueKey('lastUpdate')), findsOneWidget);
      expect(find.byKey(const Key('format-select-mihomo')), findsOneWidget);
      expect(find.byKey(const Key('format-select-xray')), findsOneWidget);

      final card = tester.getRect(find.byType(CommonCard));
      for (final key in const ['format-select-mihomo', 'format-select-xray']) {
        final row = tester.getSize(find.byKey(Key(key)));
        // A usable tap target, not the old 20 dp strip.
        expect(row.height, greaterThanOrEqualTo(48), reason: '$key height');
        // Full width: the selectable row spans the card, not a cramped trailing.
        expect(
          row.width,
          greaterThanOrEqualTo(card.width * 0.6),
          reason: '$key width',
        );
        final rect = tester.getRect(find.byKey(Key(key)));
        expect(rect.right, lessThanOrEqualTo(card.right), reason: '$key right');
        expect(rect.bottom, lessThanOrEqualTo(card.bottom), reason: '$key bottom');
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'both mode checkboxes have independent checked semantics',
    (tester) async {
      final handle = tester.ensureSemantics();
      final container = ProviderContainer();
      addTearDown(container.dispose);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(411, 900));
      container.read(portalProfileSlotsProvider.notifier).restore((
        networkProfileId: 1,
        simpleProfileId: 1,
        simpleProfileFormat: SimplePortalFormat.xray,
        simpleProfileVariantId: null,
      ));
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: TestApp(
            locale: const Locale('en'),
            child: Scaffold(
              body: ProfileItem(
                profile: _subscription(1),
                groupValue: null,
                onChanged: (_) {},
                readHealth: (_) async => _dual(),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final network = tester
          .getSemantics(find.byKey(const Key('format-option-mihomo')))
          .getSemanticsData();
      final simple = tester
          .getSemantics(find.byKey(const Key('format-option-xray')))
          .getSemanticsData();

      // Network is independent; Xray shares the Simple-mode slot with WireGuard.
      expect(network.flagsCollection.isSelected, Tristate.isTrue);
      expect(network.flagsCollection.isChecked, CheckedState.isTrue);
      expect(network.flagsCollection.isInMutuallyExclusiveGroup, isFalse);
      expect(simple.flagsCollection.isSelected, Tristate.isTrue);
      expect(simple.flagsCollection.isChecked, CheckedState.isTrue);
      expect(simple.flagsCollection.isInMutuallyExclusiveGroup, isTrue);
      handle.dispose();
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('the card grows to fit its format rows', (tester) async {
    final dualHeight = await _measureCard(
      tester,
      readHealth: (_) async => _dual(),
    );
    final bareHeight = await _measureCard(
      tester,
      readHealth: (_) async => _none(),
    );
    expect(dualHeight, greaterThan(bareHeight));
  });

  testWidgets('both options stay inside the card at every width', (tester) async {
    for (final width in const [320.0, 411.0, 1400.0]) {
      await _pumpCard(
        tester,
        profile: _subscription(1),
        readHealth: (_) async => _dual(),
        width: width,
      );
      final card = tester.getRect(find.byType(CommonCard));
      for (final key in const [
        'format-select-mihomo',
        'format-select-xray',
        'format-info-mihomo',
        'format-info-xray',
      ]) {
        final rect = tester.getRect(find.byKey(Key(key)));
        expect(rect.left, greaterThanOrEqualTo(card.left), reason: '$key@$width');
        expect(rect.right, lessThanOrEqualTo(card.right), reason: '$key@$width');
        expect(rect.bottom, lessThanOrEqualTo(card.bottom), reason: '$key@$width');
      }
      expect(tester.takeException(), isNull, reason: 'width=$width');
    }
    // Replacing the tree unmounts the ConsumerStateful widget and closes its
    // provider subscription; the disposal is scheduled on a zero-duration
    // timer that must be flushed by advancing the fake clock before the test
    // ends (a bare pump does not elapse time).
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('thirty subscription cards scroll vertically', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(411, 600));
    final profiles = [for (var index = 0; index < 30; index++) _subscription(index)];
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TestApp(
          locale: const Locale('en'),
          child: Scaffold(
            body: ListView.separated(
              itemCount: profiles.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (_, index) => ProfileItem(
                key: ValueKey(profiles[index].id),
                profile: profiles[index],
                groupValue: null,
                onChanged: (_) {},
                readHealth: (_) async => _dual(),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Subscription 0'), findsOneWidget);
    expect(find.text('Subscription 29'), findsNothing);

    // The cards grew taller with their full-width format rows, so a fixed
    // fling distance no longer reaches the last item; scroll until it appears.
    await tester.scrollUntilVisible(
      find.text('Subscription 29'),
      400,
      scrollable: find.byType(Scrollable),
    );
    expect(find.text('Subscription 29'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

Future<double> _measureCard(
  WidgetTester tester, {
  required SubscriptionHealthReader readHealth,
}) async {
  await tester.binding.setSurfaceSize(const Size(411, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final container = ProviderContainer();
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: TestApp(
        locale: const Locale('en'),
        child: Scaffold(
          body: ProfileItem(
            profile: _subscription(1),
            groupValue: null,
            onChanged: (_) {},
            readHealth: readHealth,
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  final height = tester.getSize(find.byType(CommonCard)).height;
  await tester.pumpWidget(const SizedBox.shrink());
  return height;
}
