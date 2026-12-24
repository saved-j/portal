import 'dart:math' as math;

import 'package:fl_clash/ui/button.dart';
import 'package:fl_clash/ui/context.dart';
import 'package:fl_clash/ui/liquid_glass.dart';
import 'package:material_ui/material_ui.dart';

/// The simple portal's AUTO control, now a two-line label.
///
/// Line one carries the mode word (e.g. `Авто` / `Auto`), line two its
/// promise (`быстрейший` / `Fastest`); both arrive localized from the caller
/// so the widget itself stays free of ARB and riverpod. While ON the label
/// shimmers — a bright band sweeps the letters — and a green glow breathes
/// behind it, so the armed state reads at a glance instead of sitting in a
/// single static green. Reduced motion keeps the old calm: a still green
/// with the classic soft shadow.
///
/// The callers keep their gesture semantics: a tap toggles the automatic
/// selection, a long press opens the exclusions menu, and the screen reader
/// hears the toggle state plus the given [semanticLabel].
class AutoFastestButton extends StatefulWidget {
  const AutoFastestButton({
    super.key,
    required this.primaryLabel,
    required this.secondaryLabel,
    required this.enabled,
    required this.onTap,
    this.onLongPress,
    this.onLongPressStart,
    this.semanticLabel,
    this.width = 56,
    this.height = 48,
  }) : assert(
         onLongPress != null || onLongPressStart != null,
         'a long press handler is required',
       );

  /// The top line of the label, localized by the caller (e.g. `Auto`).
  final String primaryLabel;

  /// The bottom line of the label, localized by the caller (e.g. `Fastest`).
  final String secondaryLabel;

  /// Whether automatic fastest-server selection is armed.
  final bool enabled;

  /// The tap: toggle the automatic selection.
  final VoidCallback onTap;

  /// The long press: the exclusions menu.
  final VoidCallback? onLongPress;

  /// The long press with where it landed, for a menu anchored at the thumb;
  /// takes the gesture as soon as it is recognized, as the old button did.
  final GestureLongPressStartCallback? onLongPressStart;

  /// The accessible label; when null the two lines joined stand in, so the
  /// parent may keep the historical `AUTO` name for screen readers.
  final String? semanticLabel;

  /// The hit area's width; the label scales down to fit.
  final double width;

  /// The hit area's height, matching the bar's other buttons.
  final double height;

  /// The armed green, shared with the portal bar.
  static const Color onColor = Color(0xFF00F5A0);

  /// Finds the breathing glow behind the ON label.
  static const Key glowKey = ValueKey('auto-fastest-glow');

  /// Finds the shimmer sweep over the ON label.
  static const Key shimmerKey = ValueKey('auto-fastest-shimmer');

  @override
  State<AutoFastestButton> createState() => _AutoFastestButtonState();
}

class _AutoFastestButtonState extends State<AutoFastestButton>
    with SingleTickerProviderStateMixin {
  /// One cycle sweeps the bright band across the label and breathes the
  /// glow once, so the whole state reads as alive without ever resting.
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  /// The pulse runs only while armed and motion is welcome; any other state
  /// parks it at its start so nothing ticks in the background.
  void _syncPulse(bool animate) {
    if (animate) {
      if (!_pulse.isAnimating) {
        _pulse.repeat();
      }
    } else if (_pulse.isAnimating) {
      _pulse.stop();
      _pulse.value = 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final enabled = widget.enabled;
    // Reduced motion keeps the static green the old button always drew.
    final reduceMotion = context.disableAnimations;
    final animate = enabled && !reduceMotion;
    _syncPulse(animate);

    const onColor = AutoFastestButton.onColor;
    final offColor = colorScheme.onSurfaceVariant.withValues(alpha: 0.4);
    final base = theme.textTheme.labelSmall;

    final label = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          widget.primaryLabel,
          style: base?.copyWith(
            fontWeight: FontWeight.w700,
            fontSize: 12,
            height: 1.1,
            color: enabled ? onColor : offColor,
            // The classic static glow stays for reduced motion.
            shadows: enabled && reduceMotion
                ? const [Shadow(color: Color(0x9900F5A0), blurRadius: 8)]
                : const [],
          ),
        ),
        Text(
          widget.secondaryLabel,
          style: base?.copyWith(
            fontWeight: FontWeight.w600,
            fontSize: 10,
            height: 1.05,
            color: enabled
                ? onColor.withValues(alpha: 0.78)
                : offColor.withValues(alpha: 0.75),
          ),
        ),
      ],
    );

    // The label scales down to the hit area instead of overflowing it.
    Widget content = FittedBox(fit: BoxFit.scaleDown, child: label);

    if (animate) {
      content = AnimatedBuilder(
        animation: _pulse,
        child: content,
        builder: (context, child) {
          final t = _pulse.value;
          // The bright band crosses the label once per cycle, entering
          // before the left edge and leaving past the right one.
          final center = (t * 1.9 - 0.45).clamp(0.0, 1.0);
          final head = (center - 0.35).clamp(0.0, center);
          final tail = (center + 0.35).clamp(center, 1.0);
          return ShaderMask(
            key: AutoFastestButton.shimmerKey,
            blendMode: BlendMode.srcIn,
            shaderCallback: (bounds) => LinearGradient(
              colors: const [
                Color(0xFF00F5A0),
                Color(0xFFB9FFE4),
                Color(0xFF00F5A0),
              ],
              stops: [head, center, tail],
            ).createShader(bounds),
            child: child,
          );
        },
      );
      // The glow breathes with the same tick: a slow sine swells and
      // settles the halo behind the label.
      content = AnimatedBuilder(
        animation: _pulse,
        child: content,
        builder: (context, child) {
          final breath = 0.5 + 0.5 * math.sin(_pulse.value * 2 * math.pi);
          return Container(
            key: AutoFastestButton.glowKey,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: onColor.withValues(alpha: 0.18 + 0.34 * breath),
                  blurRadius: 3 + 9 * breath,
                  spreadRadius: 1 + 2 * breath,
                ),
              ],
            ),
            child: child,
          );
        },
      );
    }

    Widget body = SizedBox(
      width: widget.width,
      height: widget.height,
      child: Center(child: content),
    );

    // Where the bar stands on glass the button stands on glass too, tinted
    // green while armed and plain otherwise.
    if (TonalButtonTheme.glassOf(context)) {
      body = LiquidGlass(
        style: enabled
            ? LiquidGlassStyle.tinted(colorScheme, onColor)
            : LiquidGlassStyle.regular(colorScheme),
        child: body,
      );
    }

    return Semantics(
      label:
          widget.semanticLabel ??
          '${widget.primaryLabel} ${widget.secondaryLabel}',
      toggled: enabled,
      button: true,
      // Assistive tech activates the toggle here, the same action the old
      // IconButton offered; physical taps stay with the detector below.
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      // The two lines are decoration here; the node's own label is what a
      // screen reader hears, uncluttered by the shimmer's pixels.
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        onLongPressStart: widget.onLongPressStart,
        child: body,
      ),
    );
  }
}
