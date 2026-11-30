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

Future<SubscriptionHealth> _dual(Profile _) async => (
  mihomo: const FormatHealth(4, null),
  xray: const FormatHealth(3, null),
  wireguard: const FormatHealth(0, FormatProblem.missing),
  amnezia: false,
);

Profile _profile() =>
    Profile.normal(
      label: 'Example subscription',
      url: 'https://example.invalid/subscription',
    ).copyWith(
      id: 42,
      subscriptionInfo: const SubscriptionInfo(
        upload: 1024,
        total: 1073741824,
        expire: 4102444800,
      ),
      lastUpdateDate: DateTime.utc(2026, 1, 1),
    );

Future<ProviderContainer> _pumpCard(
  WidgetTester tester,
  double width, {
  double scale = 1,
  Profile? profile,
}) async {
  await tester.binding.setSurfaceSize(Size(width, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final container = ProviderContainer();
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: TestApp(
        locale: const Locale('en'),
        child: Scaffold(
          body: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: SingleChildScrollView(
                child: ProfileItem(
                  profile: profile ?? _profile(),
                  groupValue: null,
                  onChanged: (_) {},
                  readHealth: _dual,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return container;
}

void main() {
  for (final width in [320.0, 1200.0]) {
    testWidgets('two variant Restore controls stay beside their own info at $width',
        (tester) async {
      final profile = _profile().copyWith(subscriptionVariants: const [
        SubscriptionVariant(
          id: 'xray-0',
          format: SimplePortalFormat.xray,
          userAgent: 'Client A',
          serverCount: 2,
        ),
        SubscriptionVariant(
          id: 'xray-1',
          format: SimplePortalFormat.xray,
          userAgent: 'Client B',
          serverCount: 3,
        ),
      ]);
      await _pumpCard(tester, width, profile: profile);
      for (final id in ['xray-0', 'xray-1']) {
        final info = tester.getRect(find.byKey(Key('format-info-$id')));
        final restore = tester.getRect(find.byKey(Key('format-restore-$id')));
        expect(restore.left, greaterThan(info.left));
        expect((restore.center.dy - info.center.dy).abs(), lessThan(1));
      }
      expect(find.byKey(const Key('profile-restore-42')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('full-width card puts facts beside two mode checkboxes', (
    tester,
  ) async {
    await _pumpCard(tester, 1200);
    final card = tester.getRect(find.byType(CommonCard));
    final name = tester.getRect(find.text('Example subscription'));
    final traffic = tester.getRect(find.textContaining('Traffic:'));
    final expiry = tester.getRect(find.textContaining('Expires:'));
    final network = tester.getRect(
      find.byKey(const Key('format-select-mihomo')),
    );
    final simple = tester.getRect(find.byKey(const Key('format-select-xray')));
    expect(name.left, lessThan(network.left));
    expect(name.top, lessThan(traffic.top));
    expect(traffic.top, lessThan(expiry.top));
    expect(network.top, lessThan(simple.top));
    expect(find.byType(Checkbox), findsNWidgets(2));
    expect(find.text('Use subscription for:'), findsOneWidget);
    final refresh = tester.getRect(find.byKey(const Key('profile-refresh-42')));
    final restore = tester.getRect(
      find.byKey(const Key('format-restore-xray')),
    );
    expect(refresh.top, greaterThan(expiry.bottom));
    expect(restore.top, closeTo(simple.top, 20));
    expect(
      restore.left,
      greaterThan(
        tester.getRect(find.byKey(const Key('format-info-xray'))).left,
      ),
    );
    expect(find.byKey(const Key('profile-restore-42')), findsNothing);
    expect(restore.right, lessThanOrEqualTo(card.right));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('both choices can be checked without cancelling each other', (
    tester,
  ) async {
    final container = await _pumpCard(tester, 411);
    await tester.tap(find.byKey(const Key('format-select-mihomo')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('format-select-xray')));
    await tester.pump();
    final slots = container.read(portalProfileSlotsProvider);
    expect(slots.networkProfileId, 42);
    expect(slots.simpleProfileId, 42);
    expect(slots.simpleProfileFormat, SimplePortalFormat.xray);
    final card = tester.getRect(find.byType(CommonCard));
    for (final key in const [
      'format-select-mihomo',
      'format-select-xray',
      'format-info-mihomo',
      'format-info-xray',
      'profile-refresh-42',
      'format-restore-mihomo',
      'format-restore-xray',
    ]) {
      final rect = tester.getRect(find.byKey(Key(key)));
      expect(rect.right, lessThanOrEqualTo(card.right), reason: key);
      expect(rect.bottom, lessThanOrEqualTo(card.bottom), reason: key);
    }
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('clearing one mode does not clear the other mode', (
    tester,
  ) async {
    final container = await _pumpCard(tester, 411);
    await tester.tap(find.byKey(const Key('format-select-mihomo')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('format-select-xray')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('format-select-mihomo')));
    await tester.pump();
    final slots = container.read(portalProfileSlotsProvider);
    expect(slots.networkProfileId, isNull);
    expect(slots.simpleProfileId, 42);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('320 dp card at 3x text scale keeps all controls inside', (
    tester,
  ) async {
    await _pumpCard(tester, 320, scale: 3);
    final card = tester.getRect(find.byType(CommonCard));
    for (final key in const [
      'format-select-mihomo',
      'format-select-xray',
      'format-info-mihomo',
      'format-info-xray',
      'profile-refresh-42',
      'format-restore-mihomo',
      'format-restore-xray',
    ]) {
      final rect = tester.getRect(find.byKey(Key(key)));
      expect(rect.right, lessThanOrEqualTo(card.right), reason: key);
      expect(rect.bottom, lessThanOrEqualTo(card.bottom), reason: key);
    }
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
