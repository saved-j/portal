import 'dart:convert';
import 'dart:ui' show CheckedState;

import 'package:fl_clash/core/subscription_health.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/views/profiles/subscription_lights.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/test_app.dart';

const _validBody =
    'vless://3e1c25a7-1c2d-4cb4-bd12-e9e1305682ce@a.example:443?type=ws#A\n';

SubscriptionVariant _variant(
  String id,
  int count,
  String ua, {
  SimplePortalFormat format = SimplePortalFormat.xray,
}) => SubscriptionVariant(
  id: id,
  format: format,
  userAgent: ua,
  serverCount: count,
);

String _wgDocument({bool amnezia = false}) => jsonEncode({
  'proxies': [
    {
      'name': 'WG',
      'type': 'wireguard',
      'server': 'wg.example',
      'port': 51820,
      'private-key': base64Encode(List<int>.filled(32, 1)),
      'public-key': base64Encode(List<int>.filled(32, 2)),
      'ip': '10.9.0.2/32',
      if (amnezia) 'amnezia-wg-option': {'jc': 3},
    },
  ],
  'proxy-groups': [
    {
      'name': 'GLOBAL',
      'type': 'select',
      'proxies': ['WG'],
    },
  ],
  'rules': ['MATCH,GLOBAL'],
});

SubscriptionHealth _xrayOnly() => (
  mihomo: const FormatHealth(0, FormatProblem.missing),
  xray: const FormatHealth(3, null),
  wireguard: const FormatHealth(0, FormatProblem.missing),
  amnezia: false,
);

void main() {
  /// A seam for the renderer's body read: a null value is a missing file.
  VariantBodyReader bodies(Map<String, String?> map) =>
      (_, variant) async => map[variant.id];

  Widget card(
    Profile profile, {
    required VariantBodyReader readVariantBody,
    ProviderContainer? container,
  }) {
    final lights = SubscriptionFormatsLights(
      profile: profile,
      readHealth: (_) async => _xrayOnly(),
      readVariantBody: readVariantBody,
    );
    if (container != null) {
      return UncontrolledProviderScope(
        container: container,
        child: TestApp(child: Scaffold(body: lights)),
      );
    }
    return TestApp(wrapInProviderScope: true, child: Scaffold(body: lights));
  }

  Checkbox checkboxOf(WidgetTester tester, String keySuffix) =>
      tester.widget<Checkbox>(
        find.descendant(
          of: find.byKey(Key('format-select-$keySuffix')),
          matching: find.byType(Checkbox),
        ),
      );

  Profile profile(int id) =>
      Profile.normal(url: 'https://example.invalid/sub').copyWith(
        id: id,
        subscriptionVariants: [
          _variant('xray-0', 3, 'Happ/2.9.1'),
          _variant('xray-1', 9, 'v2rayNG/1.8.5'),
        ],
      );

  testWidgets(
    'one subscription renders separate Xray, WireGuard and AmneziaWG rows',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final multi = profile(6).copyWith(
        subscriptionVariants: [
          _variant('xray-0', 3, 'Happ/2.9.1'),
          _variant(
            'wireguard-0',
            1,
            'v2rayNG/1.8.5',
            format: SimplePortalFormat.wireguard,
          ),
          _variant(
            'amneziawg-0',
            1,
            'Karing/1.1.0',
            format: SimplePortalFormat.amneziawg,
          ),
        ],
      );
      await tester.pumpWidget(
        card(
          multi,
          container: container,
          readVariantBody: bodies({
            'xray-0': _validBody,
            'wireguard-0': _wgDocument(),
            'amneziawg-0': _wgDocument(amnezia: true),
          }),
        ),
      );
      await tester.pump();
      expect(find.byKey(const Key('format-option-xray-0')), findsOneWidget);
      expect(
        find.byKey(const Key('format-option-wireguard-0')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('format-option-amneziawg-0')),
        findsOneWidget,
      );
      expect(find.text('WireGuard'), findsOneWidget);
      expect(find.text('AmneziaWG'), findsOneWidget);
      await tester.tap(find.byKey(const Key('format-select-amneziawg-0')));
      await tester.pump();
      final slots = container.read(portalProfileSlotsProvider);
      expect(slots.simpleProfileFormat, SimplePortalFormat.amneziawg);
      expect(slots.simpleProfileVariantId, 'amneziawg-0');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'a main WireGuard config remains visible beside an Xray variant',
    (tester) async {
      final p = profile(
        7,
      ).copyWith(subscriptionVariants: [_variant('xray-0', 3, 'Happ/2.9.1')]);
      await tester.pumpWidget(
        TestApp(
          wrapInProviderScope: true,
          child: Scaffold(
            body: SubscriptionFormatsLights(
              profile: p,
              readHealth: (_) async => (
                mihomo: const FormatHealth(0, FormatProblem.missing),
                xray: const FormatHealth(3, null),
                wireguard: const FormatHealth(1, null),
                amnezia: false,
              ),
              readVariantBody: bodies({'xray-0': _validBody}),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byKey(const Key('format-option-xray-0')), findsOneWidget);
      expect(find.byKey(const Key('format-option-wireguard')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('two Xray variants render as two rows with their client labels', (
    tester,
  ) async {
    await tester.pumpWidget(
      card(
        profile(1),
        readVariantBody: bodies({'xray-0': _validBody, 'xray-1': _validBody}),
      ),
    );
    await tester.pump();

    expect(find.byKey(const Key('format-option-xray-0')), findsOneWidget);
    expect(find.byKey(const Key('format-option-xray-1')), findsOneWidget);
    expect(find.byKey(const Key('format-option-xray')), findsNothing);
    expect(find.text('Xray'), findsNWidgets(2));
    // The same protocol is told apart by the client name that produced it.
    expect(find.textContaining('Happ/2.9.1'), findsOneWidget);
    expect(find.textContaining('v2rayNG/1.8.5'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('tapping a variant row stores that variant id in the slot', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      card(
        profile(2),
        readVariantBody: bodies({'xray-0': _validBody, 'xray-1': _validBody}),
        container: container,
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('format-select-xray-1')));
    await tester.pump();

    final slots = container.read(portalProfileSlotsProvider);
    expect(slots.simpleProfileId, 2);
    expect(slots.simpleProfileFormat, SimplePortalFormat.xray);
    expect(slots.simpleProfileVariantId, 'xray-1');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a variant whose saved file is missing is not selectable', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    // The secondary's body is absent: its row must read as unusable.
    await tester.pumpWidget(
      card(
        profile(3),
        readVariantBody: bodies({'xray-0': _validBody, 'xray-1': null}),
        container: container,
      ),
    );
    await tester.pump();

    expect(checkboxOf(tester, 'xray-0').onChanged, isNotNull);
    expect(checkboxOf(tester, 'xray-1').onChanged, isNull);

    // Tapping the disabled row does not write the slot.
    await tester.tap(find.byKey(const Key('format-select-xray-1')));
    await tester.pump();
    expect(container.read(portalProfileSlotsProvider).simpleProfileId, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the slot-selected variant row reads checked on next start', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(portalProfileSlotsProvider.notifier).restore((
      networkProfileId: null,
      simpleProfileId: 4,
      simpleProfileFormat: SimplePortalFormat.xray,
      simpleProfileVariantId: 'xray-1',
    ));
    await tester.pumpWidget(
      card(
        profile(4),
        readVariantBody: bodies({'xray-0': _validBody, 'xray-1': _validBody}),
        container: container,
      ),
    );
    await tester.pump();

    final primary = tester
        .getSemantics(find.byKey(const Key('format-option-xray-0')))
        .getSemanticsData();
    final secondary = tester
        .getSemantics(find.byKey(const Key('format-option-xray-1')))
        .getSemanticsData();
    expect(primary.flagsCollection.isChecked, CheckedState.isFalse);
    expect(secondary.flagsCollection.isChecked, CheckedState.isTrue);
    handle.dispose();
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('variant rows fit at 320 dp and 3x text scale', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 3.0;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.binding.setSurfaceSize(const Size(320, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      card(
        profile(5),
        readVariantBody: bodies({'xray-0': _validBody, 'xray-1': _validBody}),
      ),
    );
    await tester.pump();

    expect(find.byKey(const Key('format-select-xray-0')), findsOneWidget);
    expect(find.byKey(const Key('format-select-xray-1')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  });
}
