import 'dart:convert';
import 'dart:io';

import '../helpers/scratch_temp.dart';
import 'dart:ui' show Tristate;

import 'package:fl_clash/core/subscription_health.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/subscription_lights.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/app_paths.dart';
import '../helpers/glyph_finders.dart';
import '../helpers/test_app.dart';

const stubYaml = '''
proxies:
  - name: App not supported
    type: vless
    server: 0.0.0.0
    port: 1
    uuid: 00000000-0000-0000-0000-000000000000
rules:
  - MATCH,App not supported
''';
const stubLink =
    'vless://00000000-0000-0000-0000-000000000000@0.0.0.0:1?encryption=none#App%20not%20supported';

SubscriptionHealth _dual() => (
  mihomo: const FormatHealth(4, null),
  xray: const FormatHealth(3, null),
  wireguard: const FormatHealth(0, FormatProblem.missing),
  amnezia: false,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'the profile reader does not mistake saved placeholders for valid formats',
    () async {
      final root = scratchTempDir('portal-format-lights-');
      await useAppPaths(root);
      final profile = Profile.normal(url: 'https://example.invalid/secret');
      final file = await profile.file;
      await file.writeAsString(stubYaml);
      await File(
        '${file.path}.xray.txt',
      ).writeAsString(base64Encode(utf8.encode(stubLink)));
      try {
        final health = await readSubscriptionHealth(profile);
        expect(health.mihomo.usable, isFalse);
        expect(health.xray.usable, isFalse);
        expect(health.mihomo.serverCount, 0);
        expect(health.xray.serverCount, 0);
      } finally {
        await trashDir(root);
      }
    },
  );

  testWidgets('both formats read as radio options that name their mode', (
    tester,
  ) async {
    final profile = Profile.normal(url: 'https://example.invalid/secret');
    await tester.pumpWidget(
      TestApp(
        wrapInProviderScope: true,
        child: Scaffold(
          body: SubscriptionFormatsLights(
            profile: profile,
            readHealth: (_) async => _dual(),
          ),
        ),
      ),
    );
    await tester.pump();

    // The mode is the label an owner recognises; the core that runs it trails in
    // small grey type, so "Простой режим" is not mistaken for a core name.
    expect(find.text('Portal network'), findsOneWidget);
    expect(find.text('Mihomo'), findsOneWidget);
    expect(find.text('Simple mode'), findsOneWidget);
    expect(find.text('Xray'), findsOneWidget);

    // A radio ring, never the legacy tick, and never a badge either.
    expect(find.byGlyph(AppGlyphs.check), findsNothing);
    expect(find.byType(SelectionBadge), findsNothing);
    expect(find.byKey(const Key('format-option-mihomo')), findsOneWidget);
    expect(find.byKey(const Key('format-option-xray')), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the mode labels follow the interface language', (tester) async {
    final profile = Profile.normal(url: 'https://example.invalid/secret');
    await tester.pumpWidget(
      TestApp(
        locale: const Locale('ru'),
        wrapInProviderScope: true,
        child: Scaffold(
          body: SubscriptionFormatsLights(
            profile: profile,
            readHealth: (_) async => _dual(),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Сеть порталов'), findsOneWidget);
    expect(find.text('Простой режим'), findsOneWidget);
    expect(find.text('Михомо'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'the network option fills only the network slot without changing the active profile',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.listen(currentProfileIdProvider, (_, _) {});
      container.read(currentProfileIdProvider.notifier).value = 11;
      container.read(portalProfileSlotsProvider.notifier).restore((
        networkProfileId: 11,
        simpleProfileId: 22,
        simpleProfileFormat: SimplePortalFormat.xray,
        simpleProfileVariantId: null,
      ));
      final profile = Profile.normal(
        url: 'https://example.invalid/subscription/33',
      ).copyWith(id: 33);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: TestApp(
            locale: const Locale('en'),
            child: Scaffold(
              body: SubscriptionFormatsLights(
                profile: profile,
                readHealth: (_) async => _dual(),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.byKey(const Key('format-select-mihomo')));
      await tester.pump();

      expect(container.read(portalProfileSlotsProvider), (
        networkProfileId: 33,
        simpleProfileId: 22,
        simpleProfileFormat: SimplePortalFormat.xray,
        simpleProfileVariantId: null,
      ));
      expect(container.read(currentProfileIdProvider), 11);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );

  testWidgets('the same subscription can fill the simple slot on its own', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.listen(currentProfileIdProvider, (_, _) {});
    container.read(currentProfileIdProvider.notifier).value = 11;
    container.read(portalProfileSlotsProvider.notifier).restore((
      networkProfileId: 11,
      simpleProfileId: 11,
      simpleProfileFormat: SimplePortalFormat.xray,
      simpleProfileVariantId: null,
    ));
    final profile = Profile.normal(
      url: 'https://example.invalid/subscription/44',
    ).copyWith(id: 44);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TestApp(
          locale: const Locale('en'),
          child: Scaffold(
            body: SubscriptionFormatsLights(
              profile: profile,
              readHealth: (_) async => _dual(),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('format-select-xray')));
    await tester.pump();

    expect(container.read(portalProfileSlotsProvider), (
      networkProfileId: 11,
      simpleProfileId: 44,
      simpleProfileFormat: SimplePortalFormat.xray,
      simpleProfileVariantId: null,
    ));
    await tester.tap(find.byKey(const Key('format-select-mihomo')));
    await tester.pump();
    expect(container.read(portalProfileSlotsProvider), (
      networkProfileId: 44,
      simpleProfileId: 44,
      simpleProfileFormat: SimplePortalFormat.xray,
      simpleProfileVariantId: null,
    ));
    expect(container.read(currentProfileIdProvider), 11);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('the chosen option is announced as a selected radio', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(portalProfileSlotsProvider.notifier).restore((
      networkProfileId: 44,
      simpleProfileId: null,
      simpleProfileFormat: null,
      simpleProfileVariantId: null,
    ));
    final profile = Profile.normal(
      url: 'https://example.invalid/subscription/44',
    ).copyWith(id: 44);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TestApp(
          locale: const Locale('en'),
          child: Scaffold(
            body: SubscriptionFormatsLights(
              profile: profile,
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
    expect(network.flagsCollection.isSelected, Tristate.isTrue);
    expect(network.label, contains('Portal network'));
    expect(network.value, 'Mihomo');
    expect(simple.flagsCollection.isSelected, Tristate.isFalse);
    expect(simple.flagsCollection.isInMutuallyExclusiveGroup, isTrue);
    expect(simple.hasAction(SemanticsAction.tap), isTrue);
    handle.dispose();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('a format the core refused is shown but cannot be chosen', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(portalProfileSlotsProvider.notifier).restore((
      networkProfileId: 44,
      simpleProfileId: null,
      simpleProfileFormat: null,
      simpleProfileVariantId: null,
    ));
    final profile = Profile.normal(
      url: 'https://example.invalid/subscription/44',
    ).copyWith(id: 44);
    formatLaunchLedger.note(
      profile.id,
      profile.lastUpdateDate,
      FormatKind.xray,
      LaunchVerdict.failed,
    );
    addTearDown(
      () => formatLaunchLedger.note(
        profile.id,
        profile.lastUpdateDate,
        FormatKind.xray,
        LaunchVerdict.accepted,
      ),
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TestApp(
          locale: const Locale('en'),
          child: Scaffold(
            body: SubscriptionFormatsLights(
              profile: profile,
              readHealth: (_) async => _dual(),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('format-select-xray')));
    await tester.pump();
    expect(container.read(portalProfileSlotsProvider).simpleProfileId, isNull);

    final simple = tester
        .getSemantics(find.byKey(const Key('format-option-xray')))
        .getSemanticsData();
    expect(simple.flagsCollection.isEnabled, Tristate.isFalse);
    expect(simple.hasAction(SemanticsAction.tap), isFalse);
    handle.dispose();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('a WireGuard-only subscription offers no network option', (
    tester,
  ) async {
    final profile = Profile.normal(url: 'https://example.invalid/secret');
    await tester.pumpWidget(
      TestApp(
        locale: const Locale('en'),
        wrapInProviderScope: true,
        child: Scaffold(
          body: SubscriptionFormatsLights(
            profile: profile,
            readHealth: (_) async => (
              mihomo: const FormatHealth(6, null),
              xray: const FormatHealth(0, FormatProblem.missing),
              wireguard: const FormatHealth(2, null),
              amnezia: true,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Portal network'), findsNothing);
    expect(find.byKey(const Key('format-select-mihomo')), findsNothing);
    expect(find.text('Simple mode'), findsOneWidget);
    expect(find.text('AmneziaWG'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'a profile without Mihomo rules only offers its usable Simple format',
    (tester) async {
      final profile = Profile.normal(url: 'https://example.invalid/secret');
      await tester.pumpWidget(
        TestApp(
          locale: const Locale('en'),
          wrapInProviderScope: true,
          child: Scaffold(
            body: SubscriptionFormatsLights(
              profile: profile,
              readHealth: (_) async => (
                mihomo: const FormatHealth(16, FormatProblem.noRules),
                xray: const FormatHealth(17, null),
                wireguard: const FormatHealth(0, FormatProblem.missing),
                amnezia: false,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Portal network'), findsNothing);
      expect(find.byKey(const Key('format-info-mihomo')), findsNothing);
      formatLaunchLedger.note(
        profile.id,
        profile.lastUpdateDate,
        FormatKind.xray,
        LaunchVerdict.failed,
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('format-info-xray')));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.textContaining('core could not start'), findsOneWidget);
      expect(find.textContaining('example.invalid'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );

  testWidgets('the two options stack, mode over its core', (tester) async {
    final profile = Profile.normal(url: 'https://example.invalid/secret');
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(411, 900));
    await tester.pumpWidget(
      TestApp(
        locale: const Locale('en'),
        wrapInProviderScope: true,
        child: Scaffold(
          body: SubscriptionFormatsLights(
            profile: profile,
            readHealth: (_) async => (
              mihomo: const FormatHealth(16, null),
              xray: const FormatHealth(17, null),
              wireguard: const FormatHealth(0, FormatProblem.missing),
              amnezia: false,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);

    final networkMode = tester.getRect(find.text('Portal network'));
    final networkCore = tester.getRect(find.text('Mihomo'));
    final simpleMode = tester.getRect(find.text('Simple mode'));
    expect(
      networkCore.top,
      greaterThanOrEqualTo(networkMode.bottom),
      reason: 'the core reads under its mode',
    );
    expect(
      simpleMode.top,
      greaterThanOrEqualTo(networkCore.bottom),
      reason: 'the second option starts under the first',
    );
    expect(find.byKey(const Key('format-info-mihomo')), findsOneWidget);
    expect(find.byKey(const Key('format-info-xray')), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('placeholder formats are not offered as selectable indicators', (
    tester,
  ) async {
    final profile = Profile.normal(url: 'https://example.invalid/secret');
    await tester.pumpWidget(
      TestApp(
        locale: const Locale('en'),
        wrapInProviderScope: true,
        child: Scaffold(
          body: SubscriptionFormatsLights(
            profile: profile,
            readHealth: (_) async => (
              mihomo: mihomoHealth(stubYaml),
              xray: xrayHealth(base64Encode(utf8.encode(stubLink))),
              wireguard: const FormatHealth(0, FormatProblem.missing),
              amnezia: false,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Portal network'), findsNothing);
    expect(find.text('Simple mode'), findsNothing);
    expect(find.byKey(const Key('format-select-mihomo')), findsNothing);
    expect(find.byKey(const Key('format-select-xray')), findsNothing);
    expect(find.textContaining('example.invalid'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
