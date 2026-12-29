import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart'
    show ValueListenable, defaultTargetPlatform, TargetPlatform, kIsWeb, visibleForTesting;
import 'package:flutter/services.dart' show EventChannel, MethodChannel;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import 'portal_visual_focus.dart';
import '../../ui/portal_palette.dart';

part 'portal_scenery.dart';
part 'portal_landmarks.dart';
part 'portal_parallax.dart';

/// Only descendants of the Space hero use its dark palette. Dialogs and other
/// routes keep the app's selected brightness and ordinary controls.
class PortalSpaceScope extends InheritedWidget {
  const PortalSpaceScope({super.key, required super.child});

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PortalSpaceScope>() != null;

  @override
  bool updateShouldNotify(PortalSpaceScope oldWidget) => false;
}

/// The shader's 600 × 600 artboard has a 332 × 368 housing at (134, 127).
/// The housing fills the existing button, even when the circuit narrows it.
class PortalGlyph {
  PortalGlyph(this.bounds)
    : opening = Rect.fromLTRB(
        bounds.left + bounds.width * 67 / 332,
        bounds.top + bounds.height * 71 / 368,
        bounds.right - bounds.width * 67 / 332,
        bounds.bottom,
      );

  final Rect bounds;
  final Rect opening;

  Path get frame => Path()
    ..moveTo(bounds.left, bounds.bottom)
    ..lineTo(bounds.left, bounds.top)
    ..lineTo(bounds.right, bounds.top)
    ..lineTo(bounds.right, bounds.bottom)
    ..lineTo(opening.right, opening.bottom)
    ..lineTo(opening.right, opening.top)
    ..lineTo(opening.left, opening.top)
    ..lineTo(opening.left, opening.bottom)
    ..close();
}

/// Paint the entire scene behind the controls. The stage stays mounted when
/// connection changes insert or remove the circuit around the button.
class PortalStage extends StatefulWidget {
  const PortalStage({
    super.key,
    required this.gateSize,
    this.wallInset = 0,
    this.country,
    this.bytesPerSecond = 0,
    this.flight = false,
    required this.powered,
    required this.suspended,
    required this.child,
  });

  final Size gateSize;
  final String? country;
  final int bytesPerSecond;
  static bool hasLandmark(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_PortalPower>()?.landmark ??
      false;
  final double wallInset;
  final bool flight;
  final bool powered;
  final bool suspended;
  final Widget child;

  static double? powerOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_PortalPower>()?.value;

  @override
  State<PortalStage> createState() => _PortalStageState();
}

/// Only the readout follows the power ramp. Ambient motion never rebuilds it.
class _PortalPower extends InheritedWidget {
  final bool landmark;
  const _PortalPower(this.value, this.landmark, {required super.child});

  final double value;

  @override
  bool updateShouldNotify(_PortalPower oldWidget) =>
      value != oldWidget.value || landmark != oldWidget.landmark;
}

class _PortalStageState extends State<PortalStage>
    with PortalVisualGateAware<PortalStage> {
  static const _onDuration = Duration(milliseconds: 2250);
  static const _offDuration = Duration(milliseconds: 1650);
  static const _standbyPeriod = Duration(milliseconds: 100);

  // The painter listens directly. Ambient motion never rebuilds the panel.
  final _clock = ValueNotifier(Duration.zero);
  late final _ticker = Ticker(_tick, debugLabel: 'Portal Space');
  ValueListenable<bool>? _active;
  Timer? _standby;
  Timer? _economy;
  Duration? _economyPeriod;
  ScrollPosition? _scrollPosition;

  // Frame budgets: 30 fps on a fast display, 15 fps while the operating
  // system is saving battery. The thresholds sit a little under the nominal
  // period so a 60 Hz or 120 Hz vsync sequence still lands every 2nd/4th frame.
  static const _frameMinPeriod = Duration(milliseconds: 31);
  static const _saverMinPeriod = Duration(milliseconds: 62);
  // Unlocked cap: follows vsync up to 120 fps inclusive (>120 Hz displays land
  // on a lower even rate rather than exceeding 120).
  static const _unlockedMinPeriod = Duration(microseconds: 8000);
  Duration? _paintedAt;
  bool _stageOnScreen = true;
  ui.FragmentShader? _shader;
  bool _requested = false;
  bool _reducedMotion = false;
  bool _tickerEnabled = false;
  final _input = _PortalInput();
  @override
  void initState() {
    super.initState();
    portalParallax.addListener(_sync);
    portalSpaceSaver.addListener(_sync);
    portalPowerSaver.addListener(_onPowerSaverChanged);
    unawaited(watchPortalPowerSaver());
    unawaited(loadPortalParallax());
  }

  void _onPowerSaverChanged() {
    _paintedAt = null;
    _sync();
  }

  /// The app returned to the foreground (or the window regained focus):
  /// ask the platform once whether the battery saver is on.
  void _onActiveGateChanged() {
    if (_active?.value ?? false) unawaited(refreshPortalPowerSaver());
    _sync();
  }

  /// The stage stops animating when the page scrolls it off the screen.
  void _bindStageScroll() {
    final position = Scrollable.maybeOf(context)?.position;
    if (identical(position, _scrollPosition)) {
      _checkStageOnScreen();
      return;
    }
    _scrollPosition?.removeListener(_checkStageOnScreen);
    _scrollPosition = position;
    _scrollPosition?.addListener(_checkStageOnScreen);
    _checkStageOnScreen();
  }

  bool _stageIsOnScreen() {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize || !box.attached) return true;
    final ancestor = RenderAbstractViewport.maybeOf(box);
    if (ancestor is! RenderBox) return true;
    final viewport = ancestor as RenderBox;
    if (!viewport.hasSize || !viewport.attached) return true;
    final rect = box.localToGlobal(Offset.zero, ancestor: viewport) & box.size;
    final overlap = rect.intersect(Offset.zero & viewport.size);
    return overlap.width > 4 && overlap.height > 4;
  }

  void _checkStageOnScreen() {
    if (!mounted) return;
    final visible = _stageIsOnScreen();
    if (visible == _stageOnScreen) return;
    _stageOnScreen = visible;
    _sync();
  }

  bool _wasVisible = false;

  Duration _epoch = Duration.zero;
  Duration _since = Duration.zero;
  Duration _duration = Duration.zero;
  double _from = 0;
  double get _goal => widget.powered ? 1 : 0;
  late double _power = _goal;

  // Flutter caches the program by asset key. Each stage owns its mutable
  // shader and releases it on disposal. The vector painter covers loading
  // and renderers without runtime shader support.
  Future<void> _load() async {
    _requested = true;
    try {
      final program = await ui.FragmentProgram.fromAsset(
        'shaders/portal_space.frag',
      );
      if (!mounted) return;
      _shader = program.fragmentShader();
    } catch (error) {
      debugPrint('Portal Space shader unavailable: $error');
      return;
    }
    if (portalGateOpen) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final active = PortalVisualFocusScope.dataListenableOf(context);
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    if (!identical(active, _active)) {
      _active?.removeListener(_onActiveGateChanged);
      _active = active;
      _active?.addListener(_onActiveGateChanged);
    }
    _reducedMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    // A held frame stays untouched. On return show the actual state once,
    // without replaying a transition that happened in the background.
    if (portalGateOpen && !_wasVisible) _power = _goal;
    _wasVisible = portalGateOpen;
    if (!_requested && portalGateOpen && _active != null) unawaited(_load());
    _bindStageScroll();
    _sync();
  }

  @override
  void didUpdateWidget(PortalStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.powered != oldWidget.powered) {
      // PortalView.Scene.change interpolates linearly from the displayed
      // level, including when a second tap reverses an unfinished sweep.
      _from = _power;
      _since = _clock.value;
      _duration =
          (widget.powered ? _onDuration : _offDuration) *
          math.max(.12, (_goal - _from).abs());
    }
    _sync();
  }

  final _travel = PortalTravel();
  String? _lastRegion;
  void _tick(Duration elapsed, {bool fromTimer = false}) {
    // The 120 fps unlock is a phone-only option: desktop stays locked at 30.
    final unlockMobile = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    final budget = portalPowerSaver.value
        ? _saverMinPeriod
        : (unlockMobile && portalSpaceUnlock120.value
            ? _unlockedMinPeriod
            : _frameMinPeriod);
    final lastPaint = _paintedAt;
    if (!fromTimer && lastPaint != null && elapsed - lastPaint < budget) {
      return;
    }
    _paintedAt = elapsed;
    final dt = (_epoch + elapsed - _clock.value).inMicroseconds / 1e6;
    _travel.look = _input.advance(dt);
    if (widget.flight) _travel.advance(dt, widget.bytesPerSecond);
    _clock.value = _epoch + elapsed;
    if (_power == _goal) return;
    final t = (_clock.value - _since).inMicroseconds / _duration.inMicroseconds;
    setState(() => _power = t >= 1 ? _goal : _from + (_goal - _from) * t);
    if (_power == _goal) _sync();
  }

  void _sync() {
    // Stop both clocks synchronously, even when there is no next frame.
    final animate =
        (_active?.value ?? false) &&
        _tickerEnabled &&
        !widget.suspended &&
        _stageOnScreen;
    _input.sync(
      animate && widget.powered && !_reducedMotion && portalParallax.value,
    );
    if (!animate) {
      _input.reset();
      _travel.look = Offset.zero;
    }
    if (!animate && portalGateOpen) _power = _goal;
    final idle = animate && !widget.powered && _power == 0;
    if (!idle) {
      _standby?.cancel();
      _standby = null;
    }
    // Keep transitions on vsync. At steady power run the scene from a timer
    // (30 fps, or 15 fps in energy saver) and stop the display-rate ticker
    // entirely, so the engine does not keep presenting 120 Hz frames; only the
    // phone-only 120 fps unlock goes back to every vsync.
    final unlockMobile = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    final unlocked = unlockMobile && portalSpaceUnlock120.value;
    final saverOn = portalSpaceSaver.value || portalPowerSaver.value;
    final steady = animate && widget.powered && _power == _goal;
    if (steady && !(unlocked && !saverOn)) {
      _ticker.stop();
      final period = saverOn
          ? const Duration(milliseconds: 66)
          : const Duration(milliseconds: 33);
      if (_economy == null || _economyPeriod != period) {
        _economy?.cancel();
        final watch = Stopwatch()..start();
        _epoch = _clock.value;
        _paintedAt = null;
        _economyPeriod = period;
        _economy = Timer.periodic(period, (_) {
          // The timer period is the frame budget; advance by real elapsed.
          _tick(watch.elapsed, fromTimer: true);
        });
      }
      return;
    }
    _economy?.cancel();
    _economy = null;
    _economyPeriod = null;
    if (animate && !idle) {
      if (!_ticker.isActive) {
        _epoch = _clock.value;
        _paintedAt = null;
        _ticker.start();
      }
    } else {
      _ticker.stop();
      if (idle) {
        // Match PortalView's low-frequency standby instead of requesting
        // display-rate frames just to breathe the red protective field.
        _standby ??= Timer.periodic(_standbyPeriod, (_) {
          _clock.value += _standbyPeriod;
        });
      }
    }
  }

  @override
  void dispose() {
    portalParallax.removeListener(_sync);
    portalSpaceSaver.removeListener(_sync);
    _economy?.cancel();
    portalPowerSaver.removeListener(_onPowerSaverChanged);
    _scrollPosition?.removeListener(_checkStageOnScreen);
    _input.sync(false);
    _active?.removeListener(_onActiveGateChanged);
    _standby?.cancel();
    _ticker.dispose();
    _clock.dispose();
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final visual = PortalVisualFocusScope.visualStateOf(context);
    final gate = widget.gateSize;
    final blurred =
        widget.suspended ||
        (visual == PortalVisualState.dimmed && !portalGateOpen);
    if (portalGateOpen && !widget.suspended && widget.powered) {
      _lastRegion = widget.country;
    }
    final country = widget.flight ? null : _lastRegion;
    final scene = CustomPaint(
      painter: PortalStagePainter(
        shader: _shader,
        flight: widget.flight,
        travel: _travel,
        country: country,
        clock: _clock,
        power: _power,
      ),
    );
    return Stack(
      fit: StackFit.passthrough,
      clipBehavior: Clip.none,
      alignment: Alignment.topCenter,
      children: [
        if (visual != PortalVisualState.hidden)
          Positioned(
            top: 0,
            left: -widget.wallInset,
            right: -widget.wallInset,
            height: gate.height,
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: PortalWallPainter(
                    gate,
                    Color(PortalPalette.wall.cable),
                    PortalPalette.dashboard.primary,
                  ),
                ),
              ),
            ),
          ),
        if (visual != PortalVisualState.hidden)
          Positioned(
            top: -gate.height * 127 / 368,
            width: gate.width * 600 / 332,
            height: gate.height * 600 / 368,
            child: IgnorePointer(
              child: RepaintBoundary(
                child: blurred
                    ? ImageFiltered(
                        imageFilter: ui.ImageFilter.blur(
                          sigmaX: 1.6,
                          sigmaY: 1.6,
                        ),
                        child: scene,
                      )
                    : scene,
              ),
            ),
          ),
        _PortalPower(
          _power,
          PortalTravel.codes.contains(country),
          child: MouseRegion(
            opaque: false,
            onHover: (event) {
              final box = context.findRenderObject();
              if (box is RenderBox && box.hasSize && !box.size.isEmpty) {
                final pos = box.globalToLocal(event.position);
                _input.aim(
                  2 * pos.dx / box.size.width - 1,
                  2 * pos.dy / gate.height - 1,
                );
              }
            },
            onExit: (_) => _input.aim(0, 0),
            child: widget.child,
          ),
        ),
      ],
    );
  }
}

class PortalStagePainter extends CustomPainter {
  PortalStagePainter({
    required this.shader,
    this.travel,
    this.country,
    this.flight = false,
    required this.clock,
    required this.power,
  }) : super(repaint: clock);

  final PortalTravel? travel;
  final String? country;
  final ui.FragmentShader? shader;
  final bool flight;
  final ValueListenable<Duration> clock;
  final double power;

  double get time =>
      clock.value.inMicroseconds / Duration.microsecondsPerSecond;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final effect = shader;
    if (effect != null) {
      effect
        ..setFloat(0, size.width)
        ..setFloat(1, size.height)
        ..setFloat(2, time)
        ..setFloat(3, power);
      canvas.drawRect(Offset.zero & size, Paint()..shader = effect);
    }
    canvas.save();
    canvas.scale(size.width / 600, size.height / 600);
    if (effect == null) _paintFallback(canvas);
    if (power > .62 && (flight || country != null)) {
      final k = ((power - .54) / .42).clamp(0.0, 1.0);
      final opened = k * k * (3 - 2 * k);
      canvas.save();
      canvas.clipRect(
        Rect.fromLTRB(203, math.max(200.0, 518 - 345 * opened), 397, 493),
      );
      canvas.translate(201, 198);
      canvas.scale(.99);
      if (flight) {
        (travel ?? PortalTravel()).paint(canvas, time: time);
      } else {
        _city(canvas, time, country!, travel?.look ?? Offset.zero);
      }
      canvas.restore();
    }
    _signals(canvas);
    canvas.restore();
  }

  @override
  bool shouldRepaint(PortalStagePainter oldDelegate) =>
      oldDelegate.shader != shader ||
      oldDelegate.clock != clock ||
      oldDelegate.flight != flight ||
      oldDelegate.country != country ||
      oldDelegate.travel != travel ||
      oldDelegate.power != power;

  // Reuse the gated stage clock, including slow standby and reduced motion.
  void _signals(Canvas canvas) {
    final paint = Paint();
    void pair(
      double x,
      double y,
      Color hue,
      int index, {
      bool vertical = false,
    }) {
      final ramp = ((power - .055 * index) * 6).clamp(0.0, 1.0);
      final wave = .5 + .5 * math.sin(time * 1.65 - index * 1.8);
      final strength = .48 + .19 * wave + .33 * ramp;
      canvas.save();
      canvas.translate(x, y);
      if (vertical) canvas.rotate(math.pi / 2);
      final socket = ui.RSuperellipse.fromRectAndRadius(
        const Rect.fromLTWH(-17, -8, 34, 16),
        const Radius.circular(4),
      );
      canvas.drawRSuperellipse(socket, paint..color = const Color(0xFF110F3B));
      canvas.drawCircle(
        Offset.zero,
        31,
        paint
          ..shader = ui.Gradient.radial(Offset.zero, 31, [
            hue.withValues(alpha: .5 * strength),
            hue.withValues(alpha: 0),
          ]),
      );
      paint.shader = null;
      for (final dx in [-7.0, 7.0]) {
        canvas.drawRect(
          Rect.fromCenter(center: Offset(dx, 0), width: 9, height: 8),
          paint..color = Color.lerp(const Color(0xff302956), hue, strength)!,
        );
      }
      canvas.restore();
    }

    pair(56, 169, const Color(0xFFFF4777), 0, vertical: true);
    pair(86, 259, const Color(0xFFFFBF55), 1);
    pair(531, 365, const Color(0xFF70FFA7), 2, vertical: true);
  }

  // The fallback follows the same housing, red fade, travelling light and
  // bottom-up blue field, including during a reversal.
  void _paintFallback(Canvas canvas) {
    double ramp(double low, double high) {
      final t = ((power - low) / (high - low)).clamp(0.0, 1.0);
      return t * t * (3 - 2 * t);
    }

    final glyph = PortalGlyph(const Rect.fromLTRB(134, 127, 466, 495));
    final frame = glyph.frame;
    final opening = glyph.opening;
    final gate = ramp(.54, .96);
    final red = 1 - ramp(.24, .62);
    final front = 605 * ramp(.16, .76) - 65;
    final sweep = 495 - 345 * gate;
    final breath = .86 + .14 * math.sin(time * 1.65);
    final paint = Paint();
    final glow = Paint()
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 19);
    canvas.drawPath(
      frame,
      glow
        ..color = Color.lerp(
          const Color(0x885964B7),
          const Color(0xFF8500FF),
          power,
        )!,
    );
    final rim = Color.fromRGBO(255, 24, 39, red * breath);
    canvas.drawRect(
      const Rect.fromLTRB(170, 495, 430, 526),
      glow..color = Color.lerp(rim, const Color(0xFF00BEFF), gate)!,
    );
    canvas.drawRect(opening, paint..color = const Color(0xFF160422));
    canvas.save();
    canvas.clipRect(opening);
    canvas.drawRect(
      opening,
      paint..color = rim.withValues(alpha: .14 * red * breath),
    );
    canvas.drawRect(
      opening,
      glow
        ..style = PaintingStyle.stroke
        ..strokeWidth = 22
        ..color = rim,
    );
    canvas.drawRect(
      opening.deflate(2),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = rim,
    );
    if (gate > 0) {
      final field = Rect.fromLTRB(201, sweep, 399, 495);
      canvas.clipRect(field);
      canvas.drawRect(
        opening,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF04248F), Color(0xFF0085D4), Color(0xFF00F8FF)],
            stops: [0, .89, 1],
          ).createShader(opening),
      );
      final cyan = Paint()
        ..color = const Color(0xFF37FAFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5;
      canvas.drawCircle(const Offset(260, 246), 16, cyan);
      canvas.drawCircle(const Offset(374, 326), 55, cyan);
      canvas.drawLine(field.topLeft, field.topRight, cyan);
      for (var i = 0; i < 36; i++) {
        final age = (time * .45 + i * .17) % 1;
        canvas.drawRect(
          Rect.fromLTWH(201.0 + i * 43 % 193, 495 - age * 160, 5, 5),
          paint..color = Color.fromRGBO(0, 255, 255, 1 - age),
        );
      }
    }
    canvas.restore();
    canvas.drawPath(frame, paint..color = const Color(0xFF92939A));
    canvas.drawPath(
      frame,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..color = const Color(0xFF5C5962),
    );
    canvas.save();
    canvas.clipPath(frame);
    for (final x in [167.5, 432.5]) {
      canvas.drawRect(
        Rect.fromCenter(center: Offset(x, 471), width: 30, height: 6),
        paint..color = const Color(0xFFFFAA42),
      );
      final lit = Path()
        ..moveTo(x, 495)
        ..lineTo(x, math.max(162, 495 - front))
        ..relativeLineTo((x < 300 ? 1 : -1) * math.max(0, front - 333), 0);
      if (front > 0) {
        canvas.drawPath(
          lit,
          paint
            ..style = PaintingStyle.stroke
            ..strokeJoin = StrokeJoin.miter
            ..strokeWidth = 74
            ..color = const Color(0xFFFFFFFF),
        );
        paint.style = PaintingStyle.fill;
      }
    }
    canvas.restore();
  }
}

// Static wall. Horizontal units follow gate width, vertical units follow height.
// Edge glands deliberately terminate at the viewport, including desktop widths.
class PortalWallPainter extends CustomPainter {
  const PortalWallPainter(this.gate, this.cable, this.accent);
  final Size gate;
  final Color cable, accent;
  @override
  bool shouldRepaint(PortalWallPainter oldDelegate) =>
      oldDelegate.gate != gate ||
      oldDelegate.cable != cable ||
      oldDelegate.accent != accent;
  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || gate.isEmpty) return;
    final sx = gate.width / 332, sy = gate.height / 368;
    final left = 300 - size.width / (2 * sx), right = 600 - left;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate(size.width / 2, -127 * sy);
    canvas.scale(sx, sy);
    canvas.translate(-300, 0);
    final ink = Paint();
    void plate(
      double x,
      double y,
      double w,
      double h,
      Color color, {
      double radius = 3,
    }) {
      canvas.drawRSuperellipse(
        ui.RSuperellipse.fromRectAndRadius(
          Rect.fromLTWH(x, y, w, h),
          Radius.circular(radius),
        ),
        ink..color = color,
      );
    }

    final dim = cable.withValues(alpha: .26);
    for (final flip in [false, true]) {
      canvas.save();
      if (flip) {
        canvas.translate(600, 0);
        canvas.scale(-1, 1);
      }
      final level = flip ? 210.0 : 385.0;
      if (left < -85) {
        plate(left, level - 45, -left + 42, 2, dim);
        plate(40, level - 45, 2, 90, dim);
        plate(left, level + 44, -left + 42, 2, dim);
        plate(-68, level - 22, 84, 44, cable.withValues(alpha: .18), radius: 7);
        for (int i = 0; i < 5; i++) {
          plate(
            -55 + i * 13,
            level - 10,
            6,
            20,
            i < 2
                ? accent.withValues(alpha: .55)
                : cable.withValues(alpha: .72),
          );
        }
        for (int i = 0; i < 3; i++) {
          plate(left + 14 + i * 11, level - 15, 4, 30, dim);
        }
      }
      canvas.restore();
    }
    final lines = Path()
      ..moveTo(left - 12, 143)
      ..lineTo(30, 143)
      ..quadraticBezierTo(56, 143, 56, 169)
      ..quadraticBezierTo(56, 205, 94, 205)
      ..lineTo(150, 205)
      ..moveTo(left - 12, 233)
      ..lineTo(-18, 233)
      ..cubicTo(16, 233, 10, 259, 47, 259)
      ..lineTo(150, 259)
      ..moveTo(450, 430)
      ..lineTo(496, 430)
      ..quadraticBezierTo(531, 430, 531, 395)
      ..lineTo(531, 351)
      ..quadraticBezierTo(531, 318, 565, 318)
      ..lineTo(right + 12, 318);
    ink.style = PaintingStyle.stroke;
    ink.strokeJoin = StrokeJoin.round;
    canvas.drawPath(
      lines,
      ink
        ..strokeWidth = 26
        ..color = const Color(0x66060321),
    );
    canvas.drawPath(
      lines,
      ink
        ..strokeWidth = 21
        ..color = Color.lerp(cable, const Color(0xFF100B36), .37)!,
    );
    canvas.drawPath(
      lines,
      ink
        ..strokeWidth = 10
        ..color = cable.withValues(alpha: .42),
    );
    ink.style = PaintingStyle.fill;
    for (final y in [143.0, 233.0, 318.0]) {
      final x = y == 318 ? right - 32 : left;
      plate(x, y - 16, 32, 32, const Color(0xFF151039));
      plate(x + (y == 318 ? 0 : 24), y - 17, 8, 34, cable);
      plate(
        x + (y == 318 ? 13 : 8),
        y - 8,
        4,
        16,
        accent.withValues(alpha: .72),
      );
    }
    canvas.restore();
  }
}
