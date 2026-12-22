import 'dart:math' as math;

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/ui/shape.dart';
import 'package:fl_clash/ui/typography.dart';
import 'package:material_ui/material_ui.dart';

/// A compact line-art mini-infographic for the final Android tour step: pull down the
/// Quick Settings shade, tap the pencil, scroll down, then add the Portal tile.
///
/// It is a generic Android schematic, not a screenshot of any vendor's shade. The widget is
/// self-contained: it never calls app or system settings, asks for no tap, and localizes every
/// word it shows. A light looping gesture animation stops its controller whenever the app is
/// not resumed, its [TickerMode] is disabled, or reduced motion is requested; reduced motion
/// draws every step at once as a readable static guide.
class QuickSettingsGuide extends StatefulWidget {
  const QuickSettingsGuide({super.key});

  /// Length of one full pass through the four steps.
  static const Duration period = Duration(milliseconds: 9600);

  /// Number of steps drawn by the guide.
  static const int stepCount = 4;

  static const Key animatedKey = ValueKey('quick-settings-guide-animated');
  static const Key staticKey = ValueKey('quick-settings-guide-static');
  static const Key illustrationKey = ValueKey(
    'quick-settings-guide-illustration',
  );
  static const Key noteKey = ValueKey('quick-settings-guide-note');
  static const Key semanticsKey = ValueKey('quick-settings-guide-semantics');

  static Key labelKey(int step) => ValueKey('quick-settings-guide-label-$step');

  @override
  State<QuickSettingsGuide> createState() => _QuickSettingsGuideState();
}

class _QuickSettingsGuideState extends State<QuickSettingsGuide>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _controller;
  final ValueNotifier<int> _activeStep = ValueNotifier<int>(0);
  bool _reducedMotion = false;
  bool _tickerEnabled = true;
  bool _lifecycleResumed = true;

  @override
  void initState() {
    super.initState();
    final lifecycleState = WidgetsBinding.instance.lifecycleState;
    _lifecycleResumed =
        lifecycleState == null || lifecycleState == AppLifecycleState.resumed;
    _controller = AnimationController(
      vsync: this,
      duration: QuickSettingsGuide.period,
    )..addListener(_onFrame);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reducedMotion = MediaQuery.disableAnimationsOf(context);
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    _syncTicker();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _lifecycleResumed = state == AppLifecycleState.resumed;
    _syncTicker();
  }

  /// Runs the controller only when every condition allows motion; otherwise the ticker is
  /// genuinely stopped, not muted, so a backgrounded or hidden card schedules no frames.
  void _syncTicker() {
    if (!mounted) {
      return;
    }
    final shouldRun = !_reducedMotion && _tickerEnabled && _lifecycleResumed;
    if (shouldRun) {
      if (!_controller.isAnimating) {
        _controller.repeat();
        _onFrame();
      }
    } else if (_controller.isAnimating) {
      _controller.stop();
    }
  }

  void _onFrame() {
    if (_reducedMotion) {
      return;
    }
    final phase = _controller.value * QuickSettingsGuide.stepCount;
    final step = math.min(
      QuickSettingsGuide.stepCount - 1,
      math.max(0, phase.floor()),
    );
    if (_activeStep.value != step) {
      _activeStep.value = step;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.removeListener(_onFrame);
    _controller.dispose();
    _activeStep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.appLocalizations;
    final theme = Theme.of(context);
    final transcript = [
      l10n.quickSettingsGuidePull,
      l10n.quickSettingsGuidePencil,
      l10n.quickSettingsGuideScroll,
      l10n.quickSettingsGuideAdd,
      l10n.quickSettingsGuideDeviceNote,
    ].join('\n');
    // One stable, complete transcript: no live region and no per-step semantics updates, so a
    // screen reader hears the whole lesson once instead of a new node every tick.
    return Semantics(
      key: QuickSettingsGuide.semanticsKey,
      container: true,
      label: transcript,
      child: ExcludeSemantics(
        child: _buildGuide(
          context: context,
          theme: theme,
          l10n: l10n,
          staticAllSteps: _reducedMotion,
        ),
      ),
    );
  }

  Widget _buildGuide({
    required BuildContext context,
    required ThemeData theme,
    required AppLocalizations l10n,
    required bool staticAllSteps,
  }) {
    final colors = theme.colorScheme;
    final labels = [
      l10n.quickSettingsGuidePull,
      l10n.quickSettingsGuidePencil,
      l10n.quickSettingsGuideScroll,
      l10n.quickSettingsGuideAdd,
    ];
    return Container(
      key: staticAllSteps
          ? QuickSettingsGuide.staticKey
          : QuickSettingsGuide.animatedKey,
      decoration: ShapeDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.45),
        shape: AppShape.md,
      ),
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final textScale = MediaQuery.textScalerOf(context).scale(12) / 12;
          final useColumns = constraints.maxWidth >= 220 && textScale <= 1.6;
          final painter = QuickSettingsGuidePainter(
            progress: 0,
            staticAllSteps: staticAllSteps,
            lineColor: colors.onSurfaceVariant,
            accentColor: colors.primary,
            onAccentColor: colors.onPrimary,
            screenColor: colors.surface,
            tileColor: colors.onSurfaceVariant.withValues(alpha: 0.12),
          );

          Widget buildLabels(int activeStep, bool allActive) {
            Widget labelAt(int index) => _StepLabel(
              index: index,
              text: labels[index],
              emphasized: allActive || index == activeStep,
              column: useColumns,
            );
            if (useColumns) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < QuickSettingsGuide.stepCount; i++) ...[
                    if (i > 0) const SizedBox(width: 4),
                    Expanded(child: labelAt(i)),
                  ],
                ],
              );
            }
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < QuickSettingsGuide.stepCount; i++) ...[
                  if (i > 0) const SizedBox(height: 8),
                  labelAt(i),
                ],
              ],
            );
          }

          final Widget artwork;
          if (staticAllSteps) {
            artwork = RepaintBoundary(
              child: SizedBox(
                height: 92,
                width: double.infinity,
                child: CustomPaint(
                  key: QuickSettingsGuide.illustrationKey,
                  painter: painter,
                ),
              ),
            );
          } else {
            artwork = RepaintBoundary(
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, _) => SizedBox(
                  height: 92,
                  width: double.infinity,
                  child: CustomPaint(
                    key: QuickSettingsGuide.illustrationKey,
                    painter: QuickSettingsGuidePainter(
                      progress: _controller.value,
                      staticAllSteps: false,
                      lineColor: colors.onSurfaceVariant,
                      accentColor: colors.primary,
                      onAccentColor: colors.onPrimary,
                      screenColor: colors.surface,
                      tileColor: colors.onSurfaceVariant.withValues(
                        alpha: 0.12,
                      ),
                    ),
                  ),
                ),
              ),
            );
          }

          final Widget labelArea = staticAllSteps
              ? buildLabels(0, true)
              : ValueListenableBuilder<int>(
                  valueListenable: _activeStep,
                  builder: (context, activeStep, _) =>
                      buildLabels(activeStep, false),
                );

          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              artwork,
              const SizedBox(height: 4),
              labelArea,
              const SizedBox(height: 4),
              Text(
                l10n.quickSettingsGuideDeviceNote,
                key: QuickSettingsGuide.noteKey,
                textAlign: TextAlign.center,
                style: AppTextStyle.custom(context, size: 10, leading: 11.5)
                    .copyWith(
                      color: colors.onSurfaceVariant.withValues(alpha: 0.88),
                    ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _StepLabel extends StatelessWidget {
  const _StepLabel({
    required this.index,
    required this.text,
    required this.emphasized,
    required this.column,
  });

  final int index;
  final String text;
  final bool emphasized;
  final bool column;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final textScaler = MediaQuery.textScalerOf(context);
    final badgeScale = (textScaler.scale(10.5) / 10.5).clamp(1.0, 2.4);
    final badgeDiameter = 18.0 * badgeScale;
    final badge = Container(
      width: badgeDiameter,
      height: badgeDiameter,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: emphasized ? colors.primary : Colors.transparent,
        border: emphasized
            ? null
            : Border.all(
                color: colors.onSurfaceVariant.withValues(alpha: 0.5),
                width: 1.2,
              ),
      ),
      child: Text(
        '${index + 1}',
        style:
            AppTextStyle.custom(
              context,
              size: 10,
              leading: 10,
              weight: FontWeight.w700,
            ).copyWith(
              color: emphasized ? colors.onPrimary : colors.onSurfaceVariant,
            ),
      ),
    );
    final labelStyle =
        (column
                ? AppTextStyle.caption2.of(context, emphasized: emphasized)
                : AppTextStyle.caption1.of(context, emphasized: emphasized))
            .copyWith(
              color: emphasized ? colors.onSurface : colors.onSurfaceVariant,
            );
    if (column) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          badge,
          const SizedBox(height: 3),
          Text(
            text,
            key: QuickSettingsGuide.labelKey(index),
            textAlign: TextAlign.center,
            style: labelStyle,
          ),
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(padding: const EdgeInsets.only(top: 2), child: badge),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            key: QuickSettingsGuide.labelKey(index),
            style: labelStyle,
          ),
        ),
      ],
    );
  }
}

/// Paints the generic phone and the four gestures
/// (pull down, pencil, scroll down, drag tile up). Every coordinate is in a 168 x 106 logical canvas that is
/// scaled to fit the available slot, so the drawing stays sharp at any card width.
@visibleForTesting
class QuickSettingsGuidePainter extends CustomPainter {
  const QuickSettingsGuidePainter({
    required this.progress,
    required this.staticAllSteps,
    required this.lineColor,
    required this.accentColor,
    required this.onAccentColor,
    required this.screenColor,
    required this.tileColor,
  });

  /// Loop position in `[0, 1)`. Ignored when [staticAllSteps] is true.
  final double progress;

  /// Draws the complete lesson with every step highlighted and no gesture at all.
  final bool staticAllSteps;

  final Color lineColor;
  final Color accentColor;
  final Color onAccentColor;
  final Color screenColor;
  final Color tileColor;

  static const Size logicalSize = Size(168, 106);

  @visibleForTesting
  int get activeStep {
    if (staticAllSteps) {
      return -1;
    }
    return math.min(
      QuickSettingsGuide.stepCount - 1,
      math.max(
        0,
        (progress.clamp(0.0, 0.999999) * QuickSettingsGuide.stepCount).floor(),
      ),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(
      size.width / logicalSize.width,
      size.height / logicalSize.height,
    );
    if (scale <= 0) {
      return;
    }
    canvas.save();
    canvas.translate(
      (size.width - logicalSize.width * scale) / 2,
      (size.height - logicalSize.height * scale) / 2,
    );
    canvas.scale(scale);

    final rawPhase = staticAllSteps
        ? 3.0
        : progress.clamp(0.0, 0.999999) * QuickSettingsGuide.stepCount;
    final active = math.min(
      QuickSettingsGuide.stepCount - 1,
      math.max(0, rawPhase.floor()),
    );
    final local = staticAllSteps ? 1.0 : rawPhase - rawPhase.floor();

    _paintPhone(canvas, active: active, local: local);
    _paintLegend(canvas, active: active, local: local);
    canvas.restore();
  }

  Paint _stroke(Color color, double width) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = color;

  Paint _fill(Color color) => Paint()
    ..style = PaintingStyle.fill
    ..color = color;

  void _paintPhone(
    Canvas canvas, {
    required int active,
    required double local,
  }) {
    const phoneRect = Rect.fromLTWH(26, 2, 58, 102);
    final phoneShape = RSuperellipse.fromRectAndRadius(
      phoneRect,
      const Radius.circular(13),
    );
    canvas.drawRSuperellipse(phoneShape, _fill(screenColor));
    canvas.drawRSuperellipse(phoneShape, _stroke(lineColor, 1.7));

    final screenRect = phoneRect.deflate(4.5);
    final screenShape = RSuperellipse.fromRectAndRadius(
      screenRect,
      const Radius.circular(8.5),
    );
    canvas.save();
    canvas.clipRSuperellipse(screenShape);

    double shadeFactor;
    if (staticAllSteps) {
      shadeFactor = 0.74;
    } else if (active == 0) {
      final pull = Curves.easeOutCubic.transform((local / 0.6).clamp(0.0, 1.0));
      shadeFactor = 0.04 + 0.66 * pull;
    } else if (active == 1) {
      shadeFactor = 0.70;
    } else if (active == 2) {
      shadeFactor = 0.74;
    } else {
      final close = Curves.easeInCubic.transform(
        ((local - 0.88) / 0.12).clamp(0.0, 1.0),
      );
      shadeFactor = 0.74 * (1 - close);
    }

    final shadeHeight = screenRect.height * shadeFactor;
    final shadeRect = Rect.fromLTWH(
      screenRect.left + 2,
      screenRect.top,
      screenRect.width - 4,
      shadeHeight,
    );
    final pencilCenter = Offset(shadeRect.right - 8.5, shadeRect.top + 8.4);
    const gap = 2.5;
    final gridLeft = shadeRect.left + 4.5;
    final gridTop = shadeRect.top + 14.2;
    final tileWidth = (shadeRect.width - 9 - gap) / 2;
    final portalCenter = Offset(
      gridLeft + tileWidth + gap + tileWidth / 2,
      gridTop + 4,
    );

    if (shadeHeight > 0.5) {
      final shadeShape = RSuperellipse.fromRectAndCorners(
        shadeRect,
        bottomLeft: const Radius.circular(6),
        bottomRight: const Radius.circular(6),
      );
      canvas.drawRSuperellipse(
        shadeShape,
        _fill(accentColor.withValues(alpha: 0.10)),
      );
      canvas.drawRSuperellipse(
        shadeShape,
        _stroke(lineColor.withValues(alpha: 0.35), 1.0),
      );
      canvas.save();
      canvas.clipRSuperellipse(shadeShape);
      _paintShadeContents(
        canvas,
        shadeRect: shadeRect,
        pencilCenter: pencilCenter,
        gridLeft: gridLeft,
        gridTop: gridTop,
        tileWidth: tileWidth,
        portalCenter: portalCenter,
        active: active,
        local: local,
      );
      canvas.restore();
    }

    // The phone's small gesture bar stays visible under the shade.
    final barRect = Rect.fromCenter(
      center: Offset(screenRect.center.dx, screenRect.bottom - 4.2),
      width: 12,
      height: 2.2,
    );
    canvas.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(barRect, const Radius.circular(1.1)),
      _fill(lineColor.withValues(alpha: 0.4)),
    );

    if (!staticAllSteps) {
      _paintFinger(
        canvas,
        active: active,
        local: local,
        screenRect: screenRect,
        shadeHeight: shadeHeight,
        pencilCenter: pencilCenter,
        portalCenter: portalCenter,
      );
    }
    canvas.restore();

    // Bezel notch, drawn over the clipped screen so it never fights the shade handle.
    final notchRect = Rect.fromCenter(
      center: Offset(phoneRect.center.dx, phoneRect.top + 3.4),
      width: 10,
      height: 2.0,
    );
    canvas.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(notchRect, const Radius.circular(1)),
      _fill(lineColor.withValues(alpha: 0.45)),
    );
  }

  void _paintShadeContents(
    Canvas canvas, {
    required Rect shadeRect,
    required Offset pencilCenter,
    required double gridLeft,
    required double gridTop,
    required double tileWidth,
    required Offset portalCenter,
    required int active,
    required double local,
  }) {
    const gap = 2.5;
    const tileHeight = 8.0;
    final shadeTop = shadeRect.top;

    final handleRect = Rect.fromCenter(
      center: Offset(shadeRect.center.dx, shadeTop + 4.6),
      width: 9,
      height: 2.2,
    );
    canvas.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(handleRect, const Radius.circular(1.1)),
      _fill(lineColor.withValues(alpha: 0.55)),
    );

    final pencilActive = staticAllSteps || active == 1;
    const pencilRadius = 4.4;
    if (!staticAllSteps && active == 1) {
      final pulse = 0.5 + 0.5 * math.sin(local * math.pi * 4);
      canvas.drawCircle(
        pencilCenter,
        pencilRadius + 2.0 + 2.4 * pulse,
        _fill(accentColor.withValues(alpha: 0.10 + 0.08 * pulse)),
      );
    }
    if (pencilActive) {
      canvas.drawCircle(pencilCenter, pencilRadius, _fill(accentColor));
      _paintPencil(canvas, pencilCenter, 6.6, onAccentColor, 1.3);
    } else {
      canvas.drawCircle(
        pencilCenter,
        pencilRadius,
        _stroke(lineColor.withValues(alpha: 0.45), 1.0),
      );
      _paintPencil(
        canvas,
        pencilCenter,
        6.2,
        lineColor.withValues(alpha: 0.7),
        1.2,
      );
    }

    final editing =
        staticAllSteps || active >= 2 || (active == 1 && local >= 0.7);
    for (var row = 0; row < 3; row++) {
      for (var col = 0; col < 2; col++) {
        if (editing && row == 0 && col == 1) {
          continue;
        }
        final rect = Rect.fromLTWH(
          gridLeft + col * (tileWidth + gap),
          gridTop + row * (tileHeight + gap),
          tileWidth,
          tileHeight,
        );
        canvas.drawRSuperellipse(
          RSuperellipse.fromRectAndRadius(rect, const Radius.circular(2.4)),
          _fill(tileColor),
        );
      }
    }

    // Available app tiles exist only in edit mode, after the pencil press.
    if (!editing) return;

    final destination = Rect.fromCenter(
      center: portalCenter,
      width: tileWidth,
      height: tileHeight,
    );
    final source = destination.shift(const Offset(0, 40));
    final separatorY = gridTop + 34;
    canvas.drawLine(
      Offset(gridLeft, separatorY),
      Offset(shadeRect.right - 4.5, separatorY),
      _stroke(lineColor.withValues(alpha: 0.35), 0.8),
    );
    canvas.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(destination, const Radius.circular(2.6)),
      _stroke(lineColor.withValues(alpha: 0.4), 0.8),
    );
    // The lower list scrolls into view before the Portal tile can be held.
    final scroll = staticAllSteps || active == 3
        ? 32.0
        : active == 2
        ? 32.0 * Curves.easeInOutCubic.transform((local / 0.7).clamp(0.0, 1.0))
        : 0.0;
    canvas.save();
    canvas.clipRect(
      Rect.fromLTRB(
        gridLeft,
        separatorY + 2,
        shadeRect.right,
        shadeRect.bottom,
      ),
    );
    for (var row = 0; row < 3; row++) {
      for (var col = 0; col < 2; col++) {
        final rect = Rect.fromLTWH(
          gridLeft + col * (tileWidth + gap),
          gridTop + 40 + row * (tileHeight + gap) - scroll,
          tileWidth,
          tileHeight,
        );
        canvas.drawRSuperellipse(
          RSuperellipse.fromRectAndRadius(rect, const Radius.circular(2.4)),
          _fill(tileColor),
        );
      }
    }
    canvas.restore();
    if (!staticAllSteps && active < 2) return;
    final center = _dragCenter(portalCenter, active, local);
    final tile = Rect.fromCenter(
      center: center,
      width: tileWidth,
      height: tileHeight,
    );
    canvas.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(tile, const Radius.circular(2.6)),
      _fill(accentColor),
    );
    _paintPortalLetter(canvas, center, 4.6, onAccentColor, 1.2);
    if (staticAllSteps) {
      _paintPortalLetter(canvas, source.center, 4.6, accentColor, 1.2);
      _paintUpArrow(
        canvas,
        Offset(portalCenter.dx, portalCenter.dy + 20),
        accentColor,
        24,
      );
    }
  }

  // Hold the lower tile, drag it upward, then release it in the active grid.
  // Both tile and fingertip use the same trajectory.
  Offset _dragCenter(Offset destination, int active, double local) {
    final t = staticAllSteps
        ? 1.0
        : active == 3
        ? Curves.easeInOutCubic.transform(
            ((local - 0.20) / 0.48).clamp(0.0, 1.0),
          )
        : 0.0;
    if (!staticAllSteps && active == 2) {
      final scroll = Curves.easeInOutCubic.transform(
        (local / 0.7).clamp(0.0, 1.0),
      );
      return destination + Offset(0, 72 - 32 * scroll);
    }
    return destination + Offset(0, 40 * (1 - t));
  }

  void _paintFinger(
    Canvas canvas, {
    required int active,
    required double local,
    required Rect screenRect,
    required double shadeHeight,
    required Offset pencilCenter,
    required Offset portalCenter,
  }) {
    Offset finger;
    var alpha = 0.0;
    var rippleCenter = Offset.zero;
    var rippleT = -1.0;
    var pull = 0.0;

    if (active == 0) {
      pull = Curves.easeOutCubic.transform((local / 0.6).clamp(0.0, 1.0));
      finger = Offset(
        screenRect.center.dx,
        screenRect.top + 11 + (shadeHeight - 6) * pull,
      );
      alpha =
          (local / 0.08).clamp(0.0, 1.0) *
          (1 - ((local - 0.82) / 0.18).clamp(0.0, 1.0));
    } else if (active == 1) {
      finger = pencilCenter + const Offset(3.2, 4.6);
      alpha =
          ((local - 0.12) / 0.10).clamp(0.0, 1.0) *
          (1 - ((local - 0.72) / 0.16).clamp(0.0, 1.0));
      rippleCenter = pencilCenter;
      rippleT = ((local - 0.34) / 0.36).clamp(-1.0, 1.0);
    } else if (active == 2) {
      final swipe = Curves.easeInOutCubic.transform(
        (local / 0.7).clamp(0.0, 1.0),
      );
      finger = Offset(screenRect.center.dx, screenRect.top + 62 - 22 * swipe);
      alpha =
          (local / 0.1).clamp(0.0, 1.0) *
          (1 - ((local - 0.7) / 0.2).clamp(0.0, 1.0));
    } else {
      finger =
          _dragCenter(portalCenter, active, local) + const Offset(2.8, 5.0);
      alpha =
          ((local - 0.04) / 0.10).clamp(0.0, 1.0) *
          (1 - ((local - 0.72) / 0.12).clamp(0.0, 1.0));
    }

    if (alpha <= 0.01) {
      return;
    }

    if (active == 0) {
      // Two small chevrons above the fingertip read as "drag down".
      for (var i = 0; i < 2; i++) {
        final cy = finger.dy - 10.5 - i * 4.4;
        final breathe = 0.65 + 0.35 * math.sin(local * math.pi * 6 + i);
        final chevronPaint = _stroke(
          accentColor.withValues(alpha: alpha * (0.55 - i * 0.2) * breathe),
          1.4,
        );
        final path = Path()
          ..moveTo(finger.dx - 3.4, cy)
          ..lineTo(finger.dx, cy + 2.6)
          ..lineTo(finger.dx + 3.4, cy);
        canvas.drawPath(path, chevronPaint);
      }
    } else if (rippleT >= 0) {
      canvas.drawCircle(
        rippleCenter,
        4.5 + 7.0 * rippleT,
        _stroke(
          accentColor.withValues(alpha: (1 - rippleT) * 0.45 * alpha),
          1.3,
        ),
      );
    }

    canvas.drawCircle(
      finger,
      8.2,
      _fill(accentColor.withValues(alpha: 0.16 * alpha)),
    );
    canvas.drawCircle(finger, 3.9, _fill(accentColor.withValues(alpha: alpha)));
    canvas.drawCircle(
      finger,
      3.9,
      _stroke(screenColor.withValues(alpha: alpha), 1.3),
    );
  }

  void _paintLegend(
    Canvas canvas, {
    required int active,
    required double local,
  }) {
    const cx = 128.0;
    const ys = [14.0, 40.0, 66.0, 92.0];
    const radius = 10.0;
    final dashPaint = _stroke(lineColor.withValues(alpha: 0.3), 1.2);
    _drawDashedLine(
      canvas,
      Offset(cx, ys[0] + radius + 1),
      Offset(cx, ys[1] - radius - 1),
      dashPaint,
    );
    _drawDashedLine(
      canvas,
      Offset(cx, ys[2] + radius + 1),
      Offset(cx, ys[3] - radius - 1),
      dashPaint,
    );
    _drawDashedLine(
      canvas,
      Offset(cx, ys[1] + radius + 1),
      Offset(cx, ys[2] - radius - 1),
      dashPaint,
    );
    for (var i = 0; i < QuickSettingsGuide.stepCount; i++) {
      final center = Offset(cx, ys[i]);
      final highlighted = staticAllSteps || i == active;
      if (highlighted) {
        if (!staticAllSteps && i == active) {
          final pulse = 0.5 + 0.5 * math.sin(local * math.pi * 2);
          canvas.drawCircle(
            center,
            radius + 2.0 + 1.8 * pulse,
            _stroke(accentColor.withValues(alpha: 0.16 + 0.10 * pulse), 1.4),
          );
        }
        canvas.drawCircle(center, radius, _fill(accentColor));
        canvas.drawCircle(center, radius, _stroke(accentColor, 1.2));
      } else {
        canvas.drawCircle(
          center,
          radius,
          _fill(screenColor.withValues(alpha: 0.55)),
        );
        canvas.drawCircle(
          center,
          radius,
          _stroke(lineColor.withValues(alpha: 0.45), 1.4),
        );
      }
      final glyphColor = highlighted
          ? onAccentColor
          : lineColor.withValues(alpha: 0.8);
      if (i == 0) {
        _paintDownArrow(canvas, center, glyphColor);
      } else if (i == 1) {
        _paintPencil(canvas, center, 15.0, glyphColor, 1.7);
      } else if (i == 2) {
        _paintDownArrow(canvas, center, glyphColor);
        for (var line = 0; line < 3; line++) {
          final y = center.dy - 4 + line * 4;
          canvas.drawLine(
            Offset(cx - 7, y),
            Offset(cx - 4, y),
            _stroke(glyphColor, 1),
          );
        }
      } else {
        _paintAddTile(canvas, center, glyphColor);
      }
    }
  }

  void _paintDownArrow(Canvas canvas, Offset center, Color color) {
    final path = Path()
      ..moveTo(center.dx, center.dy - 6.0)
      ..lineTo(center.dx, center.dy + 4.4)
      ..moveTo(center.dx - 4.3, center.dy + 0.2)
      ..lineTo(center.dx, center.dy + 4.7)
      ..lineTo(center.dx + 4.3, center.dy + 0.2);
    canvas.drawPath(path, _stroke(color, 2.0));
  }

  void _paintPencil(
    Canvas canvas,
    Offset center,
    double size,
    Color color,
    double strokeWidth,
  ) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-math.pi / 4);
    final half = size * 0.2;
    final top = -size * 0.5;
    final tipBase = size * 0.22;
    final tip = size * 0.5;
    final paint = _stroke(color, strokeWidth);
    final body = Path()
      ..moveTo(-half, tipBase)
      ..lineTo(-half, top)
      ..lineTo(half, top)
      ..lineTo(half, tipBase)
      ..moveTo(-half, tipBase)
      ..lineTo(0, tip)
      ..lineTo(half, tipBase);
    canvas.drawPath(body, paint);
    canvas.drawLine(
      Offset(-half, top + size * 0.17),
      Offset(half, top + size * 0.17),
      paint,
    );
    canvas.restore();
  }

  void _paintAddTile(Canvas canvas, Offset center, Color color) {
    final tileCenter = center + const Offset(-3, 3);
    final rect = Rect.fromCenter(center: tileCenter, width: 12, height: 12);
    canvas.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(rect, const Radius.circular(3)),
      _stroke(color, 1.5),
    );
    _paintPortalLetter(canvas, tileCenter, 6, color, 1.5);
    _paintUpArrow(canvas, center + const Offset(7, -1), color, 14);
  }

  // Cyrillic capital Pe, drawn as a vector so it stays legible at tile scale.
  void _paintPortalLetter(
    Canvas canvas,
    Offset center,
    double size,
    Color color,
    double strokeWidth,
  ) {
    final half = size / 2;
    final path = Path()
      ..moveTo(center.dx - half, center.dy + half)
      ..lineTo(center.dx - half, center.dy - half)
      ..lineTo(center.dx + half, center.dy - half)
      ..lineTo(center.dx + half, center.dy + half);
    canvas.drawPath(path, _stroke(color, strokeWidth));
  }

  void _paintUpArrow(Canvas canvas, Offset center, Color color, double height) {
    final top = center.dy - height / 2;
    final path = Path()
      ..moveTo(center.dx, center.dy + height / 2)
      ..lineTo(center.dx, top)
      ..moveTo(center.dx - 3, top + 3)
      ..lineTo(center.dx, top)
      ..lineTo(center.dx + 3, top + 3);
    canvas.drawPath(path, _stroke(color, 1.3));
  }

  void _drawDashedLine(Canvas canvas, Offset from, Offset to, Paint paint) {
    const dash = 1.6;
    const gap = 1.6;
    final total = (to - from).distance;
    if (total <= 0) {
      return;
    }
    final direction = (to - from) / total;
    var distance = 0.0;
    while (distance < total) {
      final end = math.min(distance + dash, total);
      canvas.drawLine(
        from + direction * distance,
        from + direction * end,
        paint,
      );
      distance += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant QuickSettingsGuidePainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.staticAllSteps != staticAllSteps ||
        oldDelegate.lineColor != lineColor ||
        oldDelegate.accentColor != accentColor ||
        oldDelegate.onAccentColor != onAccentColor ||
        oldDelegate.screenColor != screenColor ||
        oldDelegate.tileColor != tileColor;
  }
}
