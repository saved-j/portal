import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/manager/theme_manager.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/portal_palette.dart';
import 'package:fl_clash/views/theme.dart';
import 'package:fl_clash/views/tools.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/test_app.dart';
import '../../helpers/test_profiles.dart';

double contrast(Color a, Color b) {
  final light = a.computeLuminance() + 0.05;
  final dark = b.computeLuminance() + 0.05;
  return light > dark ? light / dark : dark / light;
}

void main() {
  test('Space chrome follows appearance and restores both prior schemes', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final settings = container.read(themeSettingProvider.notifier);
    settings.update(
      (_) => defaultThemeProps.copyWith(style: ThemeStyle.enhanced),
    );
    final dark = genColorSchemeProvider(Brightness.dark);
    final light = genColorSchemeProvider(Brightness.light);
    final classic = (container.read(light), container.read(dark));
    final preview = genColorSchemeProvider(Brightness.dark, color: Colors.teal);
    final teal = container.read(preview);

    settings.update((s) => s.copyWith(style: ThemeStyle.space));
    expect(container.read(dark), PortalPalette.dark);
    expect(container.read(light), PortalPalette.light);
    expect(container.read(preview), teal);
    settings.update((s) => s.copyWith(pureBlack: true));
    expect(container.read(dark).surface, Colors.black);
    expect(container.read(light), PortalPalette.light);
    settings.update(
      (s) => s.copyWith(pureBlack: false, primaryColor: Colors.teal.toARGB32()),
    );
    expect(container.read(dark), teal);
    settings.update((_) => defaultThemeProps.copyWith(style: ThemeStyle.space));
    expect(container.read(dark), PortalPalette.dark);
    for (final style in [ThemeStyle.enhanced, ThemeStyle.original]) {
      settings.update((s) => s.copyWith(style: style));
      expect((container.read(light), container.read(dark)), classic);
    }
  });

  for (final brightness in Brightness.values) {
    for (final (screen, label) in const [
      (ToolsView(), 'Language'),
      (ThemeView(), 'Theme mode'),
    ]) {
      testWidgets(
        'Space keeps Classic label order and $label contrast in $brightness',
        (tester) async {
          const size = Size(1100, 1800);
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final container = ProviderContainer(
            overrides: [
              profilesProvider.overrideWith(TestProfiles.new),
              viewSizeProvider.overrideWithBuild((_, _) => size),
            ],
          );
          addTearDown(container.dispose);
          globalState.container = container;
          container
              .read(themeSettingProvider.notifier)
              .update((props) => props.copyWith(style: ThemeStyle.enhanced));
          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: Consumer(
                builder: (_, ref, _) => TestApp(
                  locale: const Locale('en'),
                  themeMode: brightness == Brightness.dark
                      ? ThemeMode.dark
                      : ThemeMode.light,
                  theme: watchAppTheme(ref, Brightness.light),
                  darkTheme: watchAppTheme(ref, Brightness.dark),
                  child: screen,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final labels = find.descendant(
            of: find.byWidget(screen),
            matching: find.byType(Text),
          );
          List<(String, Offset)> rows() => labels.evaluate().map((element) {
            final text = element.widget as Text;
            final box = element.findRenderObject()! as RenderBox;
            return (
              text.data ?? text.textSpan!.toPlainText(),
              box.localToGlobal(Offset.zero),
            );
          }).toList();
          final classic = rows();
          expect(classic.map((row) => row.$1), contains(label));
          container
              .read(themeSettingProvider.notifier)
              .update((props) => props.copyWith(style: ThemeStyle.space));
          await tester.pumpAndSettle();
          final space = rows();
          if (screen is ThemeView) {
            // Space inserts its approved parallax switch beneath the style
            // choices; later labels shift down, and the last row can scroll
            // outside this fixed-height capture.
            expect(space.take(4).toList(), classic.take(4).toList());
            expect(space[4].$1, 'Space · interactive parallax');
            expect(space[5].$1, 'Android tilt or mouse movement');
            expect(space.last, classic.last); // fixed app bar title
            expect(space[6].$1, 'Space · energy saver');
            expect(space[7].$1, 'Up to 15 fps with all effects');
            final remaining = space.skip(8).take(space.length - 9).toList();
            expect(
              remaining.map((row) => row.$1),
              classic.skip(4).take(remaining.length).map((row) => row.$1),
            );
            for (var index = 0; index < remaining.length; index++) {
              expect(remaining[index].$2.dx, classic[index + 4].$2.dx);
              expect(
                remaining[index].$2.dy - classic[index + 4].$2.dy,
                closeTo(140, .1),
              );
            }
          } else {
            expect(space, classic);
          }
          final item = find.text(label).first;
          final theme = Theme.of(tester.element(item));
          final scheme = theme.colorScheme;
          expect(scheme.brightness, brightness);
          expect(
            theme.scaffoldBackgroundColor,
            brightness == Brightness.dark
                ? const Color(0xff160337)
                : PortalPalette.light.surfaceContainer,
          );
          final text = tester
              .renderObject<RenderParagraph>(item)
              .text
              .style!
              .color!;
          for (final bg in [
            scheme.surface,
            scheme.surfaceContainer,
            scheme.surfaceContainerHigh,
            if (brightness == Brightness.light) scheme.surfaceBright,
          ]) {
            for (final ink in [
              text,
              scheme.onSurface,
              scheme.onSurfaceVariant,
              scheme.primary,
              scheme.tertiary,
            ]) {
              expect(
                contrast(Color.alphaBlend(ink, bg), bg),
                greaterThanOrEqualTo(4.5),
              );
            }
          }
          expect(
            contrast(scheme.primary, scheme.onPrimary),
            greaterThanOrEqualTo(4.5),
          );
          expect(
            contrast(scheme.primaryContainer, scheme.onPrimaryContainer),
            greaterThanOrEqualTo(4.5),
          );
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
        },
      );
    }
  }
}
