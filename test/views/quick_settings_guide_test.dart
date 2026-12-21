// The Quick-Settings mini-infographic is the last lesson of the Android tour: it has to show
// the three steps, never keep a ticker alive for a screen nobody sees, and stay readable in a
// narrow card at any text size.
//
//   flutter test --no-pub test/views/quick_settings_guide_test.dart

import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/views/tutorial/quick_settings_guide.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/test_app.dart';

const _expected = <String, List<String>>{
  'en': [
    'Pull down the shade',
    'Tap the pencil',
    'Drag the П tile up',
    'The exact steps vary by phone.',
  ],
  'ru': [
    'Откройте шторку',
    'Нажмите карандаш',
    'Перетащите П наверх',
    'Точные шаги зависят от модели телефона.',
  ],
  'zh_CN': ['下拉通知栏', '点击铅笔', '将 П 磁贴拖到上方', '具体步骤因手机而异。'],
  'es': [
    'Baja la cortina',
    'Toca el lápiz',
    'Arrastra la ficha П arriba',
    'Los pasos varían según el teléfono.',
  ],
  'fr': [
    'Ouvrez le volet',
    'Touchez le crayon',
    'Glissez la tuile П vers le haut',
    'Les étapes varient selon le téléphone.',
  ],
  'ja': ['シェードを開く', '鉛筆をタップ', 'П タイルを上へドラッグ', '手順は機種によって異なります。'],
  'ko': ['알림창 내리기', '연필 누르기', 'П 타일을 위로 드래그', '정확한 단계는 휴대폰마다 다릅니다.'],
};

Locale _localeOf(String tag) =>
    tag == 'zh_CN' ? const Locale('zh', 'CN') : Locale(tag);

Future<void> _pumpGuide(
  WidgetTester tester, {
  Locale locale = const Locale('en'),
  double width = 320,
  double textScale = 1.0,
  bool disableAnimations = false,
  bool tickerEnabled = true,
}) async {
  tester.view.physicalSize = const Size(900, 1400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    TestApp(
      locale: locale,
      homeBuilder: (home) => MediaQuery(
        data: MediaQueryData(
          size: const Size(900, 1400),
          textScaler: TextScaler.linear(textScale),
          disableAnimations: disableAnimations,
        ),
        child: Material(
          color: Colors.transparent,
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              child: TickerMode(enabled: tickerEnabled, child: home),
            ),
          ),
        ),
      ),
      child: const QuickSettingsGuide(),
    ),
  );
  // Localizations load synchronously from the bundled messages; one more frame makes sure the
  // first painted frame exists before a test reads it.
  await tester.pump();
}

Future<void> _stopGuide(WidgetTester tester) async {
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
}

QuickSettingsGuidePainter _painter(WidgetTester tester) {
  final paint = tester.widget<CustomPaint>(
    find.byKey(QuickSettingsGuide.illustrationKey),
  );
  return paint.painter! as QuickSettingsGuidePainter;
}

FontWeight? _weight(WidgetTester tester, int step) {
  final text = tester.widget<Text>(
    find.byKey(QuickSettingsGuide.labelKey(step)),
  );
  return text.style?.fontWeight;
}

bool _allLabelsPresent(WidgetTester tester, List<String> labels) {
  for (final label in labels) {
    if (find.text(label).evaluate().isEmpty) {
      return false;
    }
  }
  return true;
}

void main() {
  testWidgets('fake clock advances the illustration through all three steps', (
    tester,
  ) async {
    await _pumpGuide(tester);
    try {
      expect(find.byKey(QuickSettingsGuide.animatedKey), findsOneWidget);
      expect(find.byKey(QuickSettingsGuide.staticKey), findsNothing);
      expect(_allLabelsPresent(tester, _expected['en']!), isTrue);

      final start = _painter(tester);
      expect(start.progress, closeTo(0, 0.001));
      expect(start.activeStep, 0);
      expect(_weight(tester, 0), FontWeight.w600);
      expect(_weight(tester, 1), FontWeight.w400);
      expect(tester.binding.transientCallbackCount, greaterThan(0));

      await tester.pump(const Duration(milliseconds: 600));
      final early = _painter(tester);
      expect(early.progress, greaterThan(start.progress));
      expect(early.progress, closeTo(600 / 7200, 0.01));
      expect(early.activeStep, 0);

      // 2.6 s in: the second step (pencil) is highlighted in both the drawing and the labels.
      await tester.pump(const Duration(milliseconds: 2000));
      final second = _painter(tester);
      expect(second.progress, closeTo(2600 / 7200, 0.01));
      expect(second.activeStep, 1);
      expect(_weight(tester, 0), FontWeight.w400);
      expect(_weight(tester, 1), FontWeight.w600);
      expect(_weight(tester, 2), FontWeight.w400);

      // 5.0 s in: the third step (add the tile).
      await tester.pump(const Duration(milliseconds: 2400));
      final third = _painter(tester);
      expect(third.progress, closeTo(5000 / 7200, 0.01));
      expect(third.activeStep, 2);
      expect(_weight(tester, 1), FontWeight.w400);
      expect(_weight(tester, 2), FontWeight.w600);

      // 7.4 s in: the loop starts over on the first step.
      await tester.pump(const Duration(milliseconds: 2400));
      final looped = _painter(tester);
      expect(looped.progress, lessThan(0.1));
      expect(looped.activeStep, 0);
      expect(_weight(tester, 0), FontWeight.w600);
    } finally {
      await _stopGuide(tester);
    }
  });

  testWidgets('reduced motion renders the static all-steps guide without ticks', (
    tester,
  ) async {
    await _pumpGuide(tester, disableAnimations: true);
    try {
      expect(find.byKey(QuickSettingsGuide.staticKey), findsOneWidget);
      expect(find.byKey(QuickSettingsGuide.animatedKey), findsNothing);
      expect(find.byKey(QuickSettingsGuide.illustrationKey), findsOneWidget);
      expect(find.byKey(QuickSettingsGuide.noteKey), findsOneWidget);
      expect(_allLabelsPresent(tester, _expected['en']!), isTrue);

      final painter = _painter(tester);
      expect(painter.staticAllSteps, isTrue);
      expect(painter.progress, 0);

      // Every step reads as active in static mode: no step is hidden behind the loop.
      for (var step = 0; step < 3; step++) {
        expect(_weight(tester, step), FontWeight.w600, reason: 'step $step');
      }
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.binding.hasScheduledFrame, isFalse);

      await tester.pump(const Duration(seconds: 2));
      expect(_painter(tester).progress, 0);
      expect(_painter(tester).staticAllSteps, isTrue);
      expect(tester.binding.transientCallbackCount, 0);

      // Turning motion back on starts the animation again.
      await _pumpGuide(tester, disableAnimations: false);
      expect(find.byKey(QuickSettingsGuide.animatedKey), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 300));
      expect(_painter(tester).progress, greaterThan(0));
      expect(tester.binding.transientCallbackCount, greaterThan(0));
    } finally {
      await _stopGuide(tester);
    }
  });

  testWidgets(
    'paused, hidden, inactive and detached app states stop the controller',
    (tester) async {
      await _pumpGuide(tester);
      try {
        await tester.pump(const Duration(milliseconds: 300));
        expect(_painter(tester).progress, greaterThan(0));

        for (final state in [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
          AppLifecycleState.detached,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(state);
          await tester.pump();
          final frozen = _painter(tester).progress;
          await tester.pump(const Duration(seconds: 1));
          expect(
            _painter(tester).progress,
            frozen,
            reason: 'no progress while $state',
          );
          expect(
            tester.binding.transientCallbackCount,
            0,
            reason: 'no live ticker while $state',
          );

          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 120));
          expect(
            _painter(tester).progress,
            greaterThan(frozen),
            reason: 'animation resumes after $state',
          );
          expect(tester.binding.transientCallbackCount, greaterThan(0));
        }
      } finally {
        await _stopGuide(tester);
      }
    },
  );

  testWidgets('TickerMode hidden stops the controller and showing it resumes', (
    tester,
  ) async {
    await _pumpGuide(tester);
    try {
      await tester.pump(const Duration(milliseconds: 300));
      expect(_painter(tester).progress, greaterThan(0));

      await _pumpGuide(tester, tickerEnabled: false);
      await tester.pump();
      final frozen = _painter(tester).progress;
      expect(tester.binding.transientCallbackCount, 0);
      await tester.pump(const Duration(seconds: 1));
      expect(_painter(tester).progress, frozen);
      expect(tester.binding.transientCallbackCount, 0);

      await _pumpGuide(tester, tickerEnabled: true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(_painter(tester).progress, greaterThan(frozen));
      expect(tester.binding.transientCallbackCount, greaterThan(0));
    } finally {
      await _stopGuide(tester);
    }
  });

  testWidgets('disposing the guide leaves no ticker or listener behind', (
    tester,
  ) async {
    await _pumpGuide(tester);
    await tester.pump(const Duration(milliseconds: 300));
    expect(_painter(tester).progress, greaterThan(0));
    expect(tester.binding.transientCallbackCount, greaterThan(0));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pump(const Duration(seconds: 1));
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'every shipped locale has its three labels and a stable transcript',
    (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        for (final entry in _expected.entries) {
          final locale = _localeOf(entry.key);
          final l10n = await AppLocalizations.load(locale);
          await _pumpGuide(tester, locale: locale);
          await tester.pump();

          final labels = entry.value;
          expect(
            _allLabelsPresent(tester, labels),
            isTrue,
            reason: '${entry.key} labels',
          );
          expect(
            l10n.quickSettingsGuidePull,
            labels[0],
            reason: '${entry.key} pull getter',
          );
          expect(
            l10n.quickSettingsGuidePencil,
            labels[1],
            reason: '${entry.key} pencil getter',
          );
          expect(
            l10n.quickSettingsGuideAdd,
            labels[2],
            reason: '${entry.key} add getter',
          );
          expect(
            l10n.quickSettingsGuideDeviceNote,
            labels[3],
            reason: '${entry.key} device note getter',
          );

          final node = tester.getSemantics(
            find.byKey(QuickSettingsGuide.semanticsKey),
          );
          final data = node.getSemanticsData();
          expect(
            data.label,
            labels.join('\n'),
            reason: '${entry.key} transcript',
          );
          expect(
            data.flagsCollection.isLiveRegion,
            isFalse,
            reason: '${entry.key} must not announce every frame',
          );

          // A tick must not rewrite the spoken transcript.
          await tester.pump(const Duration(milliseconds: 2500));
          final later = tester
              .getSemantics(find.byKey(QuickSettingsGuide.semanticsKey))
              .getSemanticsData()
              .label;
          expect(
            later,
            data.label,
            reason: '${entry.key} transcript is stable',
          );
        }
      } finally {
        await _stopGuide(tester);
        semantics.dispose();
      }
    },
  );

  testWidgets('compact card width fits about 160-200 dp at normal text size', (
    tester,
  ) async {
    try {
      for (final width in [280.0, 340.0, 400.0]) {
        await _pumpGuide(tester, width: width, locale: const Locale('ru'));
        await tester.pump();
        expect(tester.takeException(), isNull, reason: 'width $width');
        final size = tester.getSize(find.byType(QuickSettingsGuide));
        expect(size.width, lessThanOrEqualTo(width));
        expect(
          size.height,
          inInclusiveRange(150, 200),
          reason: 'width $width renders at ${size.height}',
        );
        expect(_allLabelsPresent(tester, _expected['ru']!), isTrue);
      }
    } finally {
      await _stopGuide(tester);
    }
  });

  testWidgets(
    'narrow width at 3x text scale wraps without overflow, animated and static',
    (tester) async {
      for (final disableAnimations in [false, true]) {
        await _pumpGuide(
          tester,
          width: 280,
          textScale: 3.0,
          locale: const Locale('ru'),
          disableAnimations: disableAnimations,
        );
        await tester.pump();
        expect(
          tester.takeException(),
          isNull,
          reason: 'initial layout, disableAnimations=$disableAnimations',
        );
        expect(_allLabelsPresent(tester, _expected['ru']!), isTrue);
        expect(find.byKey(QuickSettingsGuide.noteKey), findsOneWidget);
        final size = tester.getSize(find.byType(QuickSettingsGuide));
        expect(size.width, lessThanOrEqualTo(280));

        // Advancing through a full step must not overflow when labels change emphasis.
        await tester.pump(const Duration(milliseconds: 2600));
        expect(
          tester.takeException(),
          isNull,
          reason: 'after step change, disableAnimations=$disableAnimations',
        );
        await _stopGuide(tester);
      }
    },
  );
}
