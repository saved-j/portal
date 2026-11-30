import 'dart:ui' show Tristate;

import 'package:fl_clash/core/subscription_health.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/profiles.dart';
import 'package:fl_clash/views/profiles/subscription_lights.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/glyph_finders.dart';
import '../../helpers/test_app.dart';

SubscriptionHealth _dual() => (
  mihomo: const FormatHealth(4, null),
  xray: const FormatHealth(3, null),
  wireguard: const FormatHealth(0, FormatProblem.missing),
  amnezia: false,
);

void main() {
  testWidgets('legacy active ID does not paint a profile checkmark', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final profile = Profile.normal(
      label: 'Subscription',
      url: 'https://example.invalid/one',
    ).copyWith(id: 1);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TestApp(
          locale: const Locale('en'),
          child: Scaffold(
            body: ProfileItem(
              profile: profile,
              groupValue: 1,
              onChanged: (_) {},
              readHealth: (_) async => (
                mihomo: const FormatHealth(0, FormatProblem.missing),
                xray: const FormatHealth(2, null),
                wireguard: const FormatHealth(0, FormatProblem.missing),
                amnezia: false,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(SelectionBadge), findsNothing);
    expect(find.byGlyph(AppGlyphs.check), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the card names both portal modes and their cores', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final profile = Profile.normal(
      label: 'Dual subscription',
      url: 'https://example.invalid/dual',
    ).copyWith(id: 2);
    // A phone card and a narrow one: the labelled rows have to live inside the
    // card at both. The test font runs every glyph at full em, so a 300 dp column
    // measures ~40% wider here than on a device and is not a fair budget.
    for (final width in [411.0, 360.0]) {
      await tester.binding.setSurfaceSize(Size(width, 900));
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
                readHealth: (_) async => _dual(),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Dual subscription'), findsOneWidget);
      expect(find.text('Portal network'), findsOneWidget);
      expect(find.text('Mihomo'), findsOneWidget);
      expect(find.text('Simple mode'), findsOneWidget);
      expect(find.text('Xray'), findsOneWidget);
      expect(find.byKey(const Key('format-option-mihomo')), findsOneWidget);
      expect(find.byKey(const Key('format-option-xray')), findsOneWidget);
      // The checkbox rows stay inside the card: nothing spills over its edge.
      final card = tester.getRect(find.byType(CommonCard));
      for (final key in ['format-select-mihomo', 'format-select-xray']) {
        final row = tester.getRect(find.byKey(Key(key)));
        expect(
          row.right,
          lessThanOrEqualTo(card.right),
          reason: 'width=$width',
        );
        expect(
          row.bottom,
          lessThanOrEqualTo(card.bottom),
          reason: 'width=$width',
        );
      }
      expect(tester.takeException(), isNull, reason: 'width=$width');
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a Russian card says the modes in Russian', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final profile = Profile.normal(
      label: 'Подписка',
      url: 'https://example.invalid/ru',
    ).copyWith(id: 3);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TestApp(
          locale: const Locale('ru'),
          child: Scaffold(
            body: ProfileItem(
              profile: profile,
              groupValue: null,
              onChanged: (_) {},
              readHealth: (_) async => _dual(),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Сеть порталов'), findsOneWidget);
    expect(find.text('Простой режим'), findsOneWidget);
    // The cores keep their own names in every language.
    expect(find.text('Mihomo'), findsOneWidget);
    expect(find.text('Xray'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('subscription card cannot bypass its format indicator', (
    tester,
  ) async {
    final container = ProviderContainer(
      overrides: [safeModeProvider.overrideWithValue(true)],
    );
    addTearDown(container.dispose);
    container.listen(currentProfileIdProvider, (_, _) {});
    container.read(currentProfileIdProvider.notifier).value = 1;
    final changed = <int?>[];
    final profile = Profile.normal(
      label: 'Second subscription',
      url: 'https://example.invalid/second',
    ).copyWith(id: 2);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TestApp(
          locale: const Locale('en'),
          child: Scaffold(
            body: ProfileItem(
              profile: profile,
              groupValue: 1,
              onChanged: changed.add,
              readHealth: (_) async => _dual(),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Second subscription'));
    await tester.pump();
    expect(changed, isEmpty);
    expect(container.read(currentProfileIdProvider), 1);
    await tester.tap(find.byKey(const Key('format-select-xray')));
    await tester.pump();
    expect(container.read(portalProfileSlotsProvider).simpleProfileId, 2);
    expect(container.read(portalProfileSlotsProvider).networkProfileId, isNull);
    expect(container.read(currentProfileIdProvider), 1);
    await tester.tap(find.byKey(const Key('format-select-mihomo')));
    await tester.pump();
    expect(container.read(portalProfileSlotsProvider).networkProfileId, 2);
    expect(container.read(portalProfileSlotsProvider).simpleProfileId, 2);
    expect(container.read(currentProfileIdProvider), 1);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('the card shows which mode the portal is on', (tester) async {
    final handle = tester.ensureSemantics();
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(portalProfileSlotsProvider.notifier).restore((
      networkProfileId: null,
      simpleProfileId: 4,
      simpleProfileFormat: SimplePortalFormat.xray,
      simpleProfileVariantId: null,
    ));
    final profile = Profile.normal(
      label: 'Simple one',
      url: 'https://example.invalid/simple',
    ).copyWith(id: 4);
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
              readHealth: (_) async => _dual(),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final simple = tester
        .getSemantics(find.byKey(const Key('format-option-xray')))
        .getSemanticsData();
    final network = tester
        .getSemantics(find.byKey(const Key('format-option-mihomo')))
        .getSemanticsData();
    expect(simple.flagsCollection.isSelected, Tristate.isTrue);
    expect(network.flagsCollection.isSelected, Tristate.isFalse);
    expect(simple.flagsCollection.isInMutuallyExclusiveGroup, isTrue);
    expect(network.flagsCollection.isInMutuallyExclusiveGroup, isFalse);
    handle.dispose();
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
