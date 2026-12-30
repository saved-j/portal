import 'package:fl_clash/common/app_localizations.dart';
import 'package:fl_clash/common/app_ports.dart';
import 'package:fl_clash/common/path.dart';
import 'package:fl_clash/common/preferences.dart';
import 'package:fl_clash/common/preferences_store.dart';
import 'package:fl_clash/core/portal_feed.dart' show FeedStrikes;
import 'package:fl_clash/core/xray_subscription.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/manager/theme_manager.dart';
import 'package:fl_clash/manager/window_manager.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/pages/home.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/ui/theme_cross_fade.dart';
import 'package:fl_clash/views/dashboard/hero.dart';
import 'package:fl_clash/views/dashboard/portal_controls.dart';
import 'package:fl_clash/views/dashboard/portal_gateway.dart';
import 'package:fl_clash/views/dashboard/portal_stage.dart';
import 'package:fl_clash/views/navigation.dart';
import 'package:fl_clash/views/theme.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

import '../helpers/app_paths.dart';
import '../helpers/glyph_finders.dart';
import '../helpers/scratch_temp.dart';
import '../helpers/test_profiles.dart';

const _profile = Profile(
  id: 1,
  type: ProfileType.file,
  label: 'Test',
  autoUpdateDuration: Duration.zero,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('window');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  Future<void> event(String name) => messenger.handlePlatformMessage(
    channel.name,
    channel.codec.encodeMethodCall(MethodCall('onEvent', {'name': name})),
    (_) {},
  );

  Future<void> openPreferences() async {
    SharedPreferences.resetStatic();
    SharedPreferencesStorePlatform.instance = AtomicFilePreferencesStore(
      appPath.sharedPreferencesPath,
    );
    await preferences.rebind();
  }

  setUp(() async {
    final dir = scratchTempDir('classic-home');
    addTearDown(() => trashDir(dir));
    await useAppPaths(dir);
    navigationPort = navigation;
    addTearDown(() => navigationPort = null);
    addTearDown(SharedPreferences.resetStatic);
    await openPreferences();
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => switch (call.method) {
        'isVisible' => true,
        'isMaximized' ||
        'isAlwaysOnTop' ||
        'isFullScreen' ||
        'isMinimized' => false,
        _ => null,
      },
    );
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  });

  for (final (size, mode, dpr) in const [
    (defaultWindowSize, Mode.rule, 1.0),
    (Size(380, 640), Mode.global, 1.25),
    (Size(1200, 800), Mode.rule, 1.5),
    (Size(1200, 800), Mode.global, 1.0),
  ]) {
    testWidgets(
      'Windows: Classic paints after switch, reload and maximize at $size ($mode)',
      (tester) async {
        tester.view.physicalSize = size * dpr;
        tester.view.devicePixelRatio = dpr;
        addTearDown(tester.view.reset);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        final surface = GlobalKey();

        // Space can have a permanent animation. Advance the route and one
        // dependent frame rather than waiting for all tickers to settle.
        Future<void> advance() async {
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 500));
          await tester.pump();
        }

        late ProviderContainer container;
        Future<void> launch(Config config) async {
          container = ProviderContainer(
            overrides: [
              ...buildConfigOverrides(config),
              profilesProvider.overrideWith(() => TestProfiles([_profile])),
              initProvider.overrideWithBuild((_, _) => true),
              profilePortalRowsProvider.overrideWith(
                (_) async => const [PortalRow(name: 'Test node', type: 'ss')],
              ),
              xrayServersProvider.overrideWith(
                (_) async => const [
                  XrayServerConfig(
                    name: 'Simple node',
                    protocol: 'vless',
                    port: 443,
                    config: {},
                  ),
                ],
              ),
              profilePortalGroupsProvider.overrideWith((_) async => const []),
              portalAvailabilityProvider.overrideWith(
                (_) => (
                  engine: (
                    available: true,
                    strikes: const FeedStrikes(),
                    reason: '',
                  ),
                  xray: (
                    available: true,
                    strikes: const FeedStrikes(),
                    reason: '',
                  ),
                ),
              ),
            ],
          );
          globalState.container = container;
          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: RepaintBoundary(key: surface, child: const _App()),
            ),
          );
          await advance();
          expect(tester.takeException(), isNull);
          expect(container.read(viewSizeProvider), size);
        }

        Future<void> checkClassic() async {
          expect(tester.takeException(), isNull);
          expect(
            tester.widget<HeroDashboard>(find.byType(HeroDashboard)).space,
            isFalse,
          );
          expect(find.byType(PortalStage), findsNothing);
          final gateway = find.byType(PortalGatewayCore);
          expect(gateway, findsOneWidget);
          final bounds = tester.getRect(gateway).intersect(Offset.zero & size);
          expect(bounds.isEmpty, isFalse);
          // Sample the window, not the gateway's own layer: an occluded or
          // offstage dashboard can have a perfectly valid render tree.
          final boundary = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(surface),
          );
          final contrast = await tester.runAsync(() async {
            final image = await boundary.toImage();
            try {
              final pixels = (await image.toByteData())!;
              var min = 255, max = 0;
              for (
                var y = bounds.top.ceil();
                y < bounds.bottom.floor();
                y += 3
              ) {
                for (
                  var x = bounds.left.ceil();
                  x < bounds.right.floor();
                  x += 3
                ) {
                  final red = pixels.getUint8(4 * (y * image.width + x));
                  if (red < min) min = red;
                  if (red > max) max = red;
                }
              }
              return max - min;
            } finally {
              image.dispose();
            }
          });
          expect(contrast, greaterThan(40));
        }

        await launch(
          Config(
            currentProfileId: _profile.id,
            networkProfileId: _profile.id,
            simpleProfileId: _profile.id,
            simpleProfileFormat: SimplePortalFormat.xray,
            themeProps: defaultThemeProps.copyWith(
              style: ThemeStyle.space,
              themeMode: mode == Mode.rule ? ThemeMode.light : ThemeMode.dark,
            ),
            patchClashConfig: defaultClashConfig.copyWith(mode: mode),
            appSettingProps: defaultAppSettingProps.copyWith(
              tutorialSeen: true,
              portalSimpleIntroSeen: true,
              portalPingRulesEnabled: false,
              portalPingXrayEnabled: false,
            ),
          ),
        );
        try {
          expect(find.byType(PortalStage), findsOneWidget);
          await tester.tap(
            find.descendant(
              of: find.byType(HeroDashboard),
              matching: find.byGlyph(AppGlyphs.settings),
            ),
          );
          await advance();
          await tester.ensureVisible(find.text(currentAppLocalizations.theme));
          await tester.tap(find.text(currentAppLocalizations.theme));
          await advance();
          await tester.pump(const Duration(milliseconds: 500));
          await tester.ensureVisible(find.text('Portal Classic'));
          await tester.pump();
          await tester.tap(find.text('Portal Classic'));
          await advance();
          expect(
            container.read(themeSettingProvider).style,
            ThemeStyle.enhanced,
          );
          Navigator.of(tester.element(find.byType(ThemeView))).pop();
          await advance();
          container
              .read(currentPageLabelProvider.notifier)
              .toPage(PageLabel.dashboard);
          await advance();
          await checkClassic();

          final config = container.read(configProvider);
          expect(
            await tester.runAsync(() => preferences.saveConfig(config)),
            isTrue,
          );
          await tester.pumpWidget(const SizedBox.shrink());
          container.dispose();
          await tester.runAsync(openPreferences);
          final saved = (await preferences.getConfigMap())!;
          expect((saved['themeProps'] as Map)['style'], 'enhanced');
          await launch(Config.realFromJson(saved));
          await checkClassic();

          // A taskbar restore can send SIZE_MAXIMIZED without a show or
          // restore. The tree still exists even when its pixels disappear.
          await event('minimize');
          await tester.pump(const Duration(seconds: 1));
          await event('maximize');
          await event('focus');
          await advance();
          await checkClassic();
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          container.dispose();
        }
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );
  }
}

class _App extends ConsumerWidget {
  const _App();

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp(
    navigatorKey: globalState.navigatorKey,
    locale: const Locale('ru'),
    localizationsDelegates: const [
      AppLocalizations.delegate,
      AppUiLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    supportedLocales: AppLocalizations.delegate.supportedLocales,
    themeMode: ref.watch(themeSettingProvider).themeMode,
    theme: watchAppTheme(ref, Brightness.light),
    darkTheme: watchAppTheme(ref, Brightness.dark),
    themeAnimationStyle: AnimationStyle.noAnimation,
    builder: (_, child) => ThemeCrossFade(
      child: ThemeManager(child: WindowManager(child: child!)),
    ),
    home: const HomePage(),
  );
}
