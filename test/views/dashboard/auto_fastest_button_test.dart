import 'dart:ui' show SemanticsAction, Tristate;

import 'package:fl_clash/ui/button.dart';
import 'package:fl_clash/ui/liquid_glass.dart';
import 'package:fl_clash/views/dashboard/widgets/auto_fastest_button.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The new two-line AUTO control must keep the old toggle semantics, the old
/// reduced-motion calm, and the old green — while the ON state visibly
/// shimmers and pulses instead of sitting still.
void main() {
  const onColor = AutoFastestButton.onColor;

  Widget app(
    AutoFastestButton button, {
    bool reduceMotion = false,
    bool glass = false,
  }) => MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: reduceMotion),
      child: LiquidGlassScope(
        enabled: true,
        child: TonalButtonTheme(
          glass: glass,
          child: Center(child: button),
        ),
      ),
    ),
  );

  AutoFastestButton button({
    bool enabled = false,
    VoidCallback? onTap,
    VoidCallback? onLongPress,
    GestureLongPressStartCallback? onLongPressStart,
    String primary = 'Auto',
    String secondary = 'Fastest',
    String? semanticLabel,
  }) => AutoFastestButton(
    primaryLabel: primary,
    secondaryLabel: secondary,
    enabled: enabled,
    onTap: onTap ?? () {},
    onLongPress: onLongPress ?? () {},
    onLongPressStart: onLongPressStart,
    semanticLabel: semanticLabel,
  );

  testWidgets('draws the localized label on two lines', (tester) async {
    await tester.pumpWidget(
      app(button(primary: 'Авто', secondary: 'быстрейший')),
    );
    expect(find.text('Авто'), findsOneWidget);
    expect(find.text('быстрейший'), findsOneWidget);
  });

  testWidgets('keeps the AUTO toggle semantics and its label', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(app(button(enabled: true)));
    final data = tester
        .getSemantics(find.byType(AutoFastestButton))
        .getSemanticsData();
    expect(data.label, 'Auto Fastest');
    expect(data.flagsCollection.isToggled, Tristate.isTrue);
    expect(data.hasAction(SemanticsAction.tap), isTrue);
    handle.dispose();
  });

  testWidgets('reports OFF through the toggle semantics', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(app(button()));
    final data = tester
        .getSemantics(find.byType(AutoFastestButton))
        .getSemanticsData();
    expect(data.flagsCollection.isToggled, Tristate.isFalse);
    handle.dispose();
  });

  testWidgets('an explicit accessible label wins over the two lines', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(app(button(semanticLabel: 'AUTO')));
    final data = tester
        .getSemantics(find.byType(AutoFastestButton))
        .getSemanticsData();
    expect(data.label, 'AUTO');
    handle.dispose();
  });

  testWidgets('tap and long press reach their callbacks', (tester) async {
    var taps = 0;
    var holds = 0;
    await tester.pumpWidget(
      app(button(onTap: () => taps++, onLongPress: () => holds++)),
    );
    await tester.tap(find.byType(AutoFastestButton));
    await tester.pump();
    expect(taps, 1);
    await tester.longPress(find.byType(AutoFastestButton));
    await tester.pump();
    expect(holds, 1);
  });

  testWidgets('the long press start hands over where it was held', (
    tester,
  ) async {
    Offset? at;
    await tester.pumpWidget(
      app(button(onLongPressStart: (details) => at = details.globalPosition)),
    );
    await tester.longPress(find.byType(AutoFastestButton));
    await tester.pump();
    expect(at, isNotNull);
  });

  testWidgets('the ON state shimmers and pulses', (tester) async {
    await tester.pumpWidget(app(button(enabled: true)));
    await tester.pump();
    expect(find.byType(ShaderMask), findsOneWidget);
    expect(find.byKey(AutoFastestButton.glowKey), findsOneWidget);

    BoxShadow glow() =>
        (tester
                    .widget<Container>(find.byKey(AutoFastestButton.glowKey))
                    .decoration!
                as BoxDecoration)
            .boxShadow!
            .first;
    final before = glow();
    await tester.pump(const Duration(milliseconds: 400));
    final after = glow();
    expect(after.blurRadius, isNot(before.blurRadius));
    // A repeating animation keeps frames scheduled between pumps.
    expect(tester.binding.hasScheduledFrame, isTrue);
  });

  testWidgets('reduced motion keeps the static green glow of old', (
    tester,
  ) async {
    await tester.pumpWidget(app(button(enabled: true), reduceMotion: true));
    await tester.pump();
    expect(find.byType(ShaderMask), findsNothing);
    expect(find.byKey(AutoFastestButton.glowKey), findsNothing);
    final text = tester.widget<Text>(find.text('Auto'));
    expect(text.style?.color, onColor);
    expect(text.style?.shadows, isNotEmpty);
    // Nothing repeats: the frame clock settles and stays settled.
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('the OFF state is dim, still, and shadowless', (tester) async {
    await tester.pumpWidget(app(button()));
    await tester.pump();
    expect(find.byType(ShaderMask), findsNothing);
    expect(find.byKey(AutoFastestButton.glowKey), findsNothing);
    final context = tester.element(find.byType(AutoFastestButton));
    final dim = Theme.of(
      context,
    ).colorScheme.onSurfaceVariant.withValues(alpha: 0.4);
    final text = tester.widget<Text>(find.text('Auto'));
    expect(text.style?.color, dim);
    expect(text.style?.shadows, isEmpty);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('sits on liquid glass where the bar is glass', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      app(button(enabled: true, onTap: () => taps++), glass: true),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byType(AutoFastestButton));
    await tester.pump();
    expect(taps, 1);
    expect(tester.takeException(), isNull);
  });
}
