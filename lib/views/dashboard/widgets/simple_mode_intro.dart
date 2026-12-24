import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// The intro's own keys, distinct from the first-run tour's and the AUTO
/// exclusion editor's: the parent integration finds them by these values.
const simpleModeIntroKey = ValueKey('portal-simple-intro');
const simpleModeIntroCloseKey = ValueKey('portal-simple-intro-close');
const simpleModeIntroArrowsKey = Key('simple-mode-intro-arrows');
const simpleModeIntroCardKey = Key('simple-mode-intro-card');

/// The corner cross's layout: its circular tap target, the inset around it
/// and the gap the card keeps below it so the two never overlap.
const _closeTapSize = 48.0;
const _closeInset = 10.0;
const _cardGapBelowClose = 8.0;

/// Breathing room the card keeps above the highest control it points at.
const _targetGap = 12.0;

/// Paints the intro's markers: the screen dimmed except for rounded holes
/// around the two targets, a green ring on each and a yellow arrow standing
/// on it from above or below — whichever side has the room. Nothing catches
/// a pointer, so the controls under the intro stay live — a long press on
/// AUTO still opens its menu.
class SimpleModeIntroPainter extends CustomPainter {
  SimpleModeIntroPainter({
    required this.lightning,
    required this.auto,
    this.dimColor = const Color(0xB8000000),
  });

  /// The two targets, in the intro's own coordinates.
  final Rect lightning;
  final Rect auto;

  /// The shade the rest of the screen takes under the intro.
  final Color dimColor;

  /// How many arrows the latest paint actually drew; a target with no room
  /// beside it on a cramped screen gets its ring alone.
  int paintedArrows = 0;

  @override
  void paint(Canvas canvas, Size size) {
    paintedArrows = 0;
    _dim(canvas, size);
    _target(canvas, size, lightning);
    _target(canvas, size, auto);
  }

  /// The dimmed screen with the two target holes cut out of it, so the
  /// controls the intro points at stay bright while everything else fades.
  void _dim(Canvas canvas, Size size) {
    final outer = Path()..addRect(Offset.zero & size);
    final holes = Path();
    for (final rect in [lightning, auto]) {
      if (rect.isEmpty) {
        continue;
      }
      holes.addRRect(
        RRect.fromRectAndRadius(rect.inflate(6), const Radius.circular(18)),
      );
    }
    canvas.drawPath(
      Path.combine(PathOperation.difference, outer, holes),
      Paint()..color = dimColor,
    );
  }

  void _target(Canvas canvas, Size size, Rect rect) {
    if (rect.isEmpty) {
      return;
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.inflate(6), const Radius.circular(18)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xFF00F5A0),
    );
    _arrow(canvas, size, rect);
  }

  /// The pointer, standing this time: a ten-pixel shaft into a thirty-pixel
  /// head, drawn vertically from the side of the target that has the room,
  /// so it never competes with the card across the top.
  void _arrow(Canvas canvas, Size size, Rect rect) {
    const yellow = Color(0xFFFFD400);
    const half = 16.0;
    const shaft = 9.0;
    final cx = rect.center.dx;
    final spaceAbove = rect.top - 18;
    final spaceBelow = size.height - (rect.bottom + 18);
    final below = spaceBelow >= spaceAbove;
    final len = ((below ? spaceBelow : spaceAbove) - 8).clamp(0.0, 92.0);
    if (len < 24) {
      return;
    }
    final headLen = (len * 0.45).clamp(14.0, 26.0);
    final tipY = below ? rect.bottom + 18 : rect.top - 18;
    final dirY = below ? -1.0 : 1.0;
    final tailY = tipY - dirY * len;
    final head = Path()
      ..moveTo(cx, tipY)
      ..lineTo(cx - half, tipY - dirY * headLen)
      ..lineTo(cx + half, tipY - dirY * headLen)
      ..close();
    canvas.drawLine(
      Offset(cx, tailY),
      Offset(cx, tipY - dirY * (headLen - 2)),
      Paint()
        ..color = yellow
        ..strokeWidth = shaft
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawPath(head, Paint()..color = yellow);
    paintedArrows++;
  }

  @override
  bool shouldRepaint(SimpleModeIntroPainter oldDelegate) =>
      oldDelegate.lightning != lightning ||
      oldDelegate.auto != auto ||
      oldDelegate.dimColor != dimColor;
}

/// The first-entry Simple-mode intro: the explanation card pinned across the
/// top below the corner cross, the rest of the screen dimmed except the
/// lightning (manual ping) and Auto Fastest controls, a yellow arrow standing
/// beside each. An enlarged font scrolls inside the card instead of pushing
/// it over the controls it explains, and the card's height is capped just
/// above the highest target when there is room, so its own scrolls stay live
/// without covering either control. The painted markers let the press
/// through, so the owner's first long press on a real control opens its
/// menu, not a dead overlay; the card itself stays transparent to presses
/// while its text fits, or whenever the targets sit so high that the card
/// cannot avoid covering them, and answers only its own scrolls once the
/// text overflows the cap without touching them.
///
/// The parent owns the lifecycle: it inserts the intro into the root overlay
/// from [PortalModeSwitch], passes the two targets as screen-space rects it
/// re-measures on every rebuild, and removes the entry — the explicit
/// dismissal — when any menu opens or the cross is pressed. While the intro
/// lives, the parent also passes the dashboard's scroll position as
/// [scrollListenable]; after every scroll settles the intro calls
/// [onScrollChanged], and the parent rebuilds the entry there so the markers
/// land on the controls' settled positions. [body] is the parent's own
/// localized text.
class SimpleModeIntro extends StatefulWidget {
  const SimpleModeIntro({
    super.key,
    required this.body,
    required this.lightningRect,
    required this.autoRect,
    required this.onClose,
    this.closeTooltip,
    this.scrollListenable,
    this.onScrollChanged,
  });

  /// The parent-localized explanation.
  final String body;

  /// The lightning control, in screen coordinates.
  final Rect lightningRect;

  /// The Auto Fastest control, in screen coordinates.
  final Rect autoRect;

  /// Fired by the corner cross; the parent removes its overlay entry here.
  final VoidCallback onClose;

  final String? closeTooltip;

  /// The dashboard list's scroll position; the intro asks the parent to
  /// re-measure the targets on every change so the markers follow the real
  /// controls while the page scrolls.
  final Listenable? scrollListenable;

  /// Fired once per scroll, after the frame settles; the parent re-measures
  /// the targets and rebuilds its overlay entry here.
  final VoidCallback? onScrollChanged;

  @override
  SimpleModeIntroState createState() => SimpleModeIntroState();
}

class SimpleModeIntroState extends State<SimpleModeIntro> {
  Listenable? _scrollListenable;

  @override
  void initState() {
    super.initState();
    _syncScrollListener();
  }

  @override
  void didUpdateWidget(SimpleModeIntro oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scrollListenable != widget.scrollListenable) {
      _syncScrollListener();
    }
  }

  @override
  void dispose() {
    _scrollListenable?.removeListener(_onScroll);
    super.dispose();
  }

  void _syncScrollListener() {
    if (identical(widget.scrollListenable, _scrollListenable)) {
      return;
    }
    _scrollListenable?.removeListener(_onScroll);
    _scrollListenable = widget.scrollListenable;
    _scrollListenable?.addListener(_onScroll);
  }

  void _onScroll() {
    // The parent re-measures after the frame, not during it: a scroll jump
    // re-lays out the page in the same frame, and markers measured before
    // the layout would paint a frame behind the controls.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        widget.onScrollChanged?.call();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final screen = MediaQuery.sizeOf(context);
    // The parent measures the targets in screen coordinates; the root
    // overlay's origin is the screen origin. Hosted deeper, the difference
    // is removed here so the markers land on the real controls.
    var origin = Offset.zero;
    final box = context.findRenderObject();
    if (box is RenderBox) {
      origin = box.localToGlobal(Offset.zero);
    }
    final lightning = widget.lightningRect.shift(-origin);
    final auto = widget.autoRect.shift(-origin);
    final paddingTop = MediaQuery.paddingOf(context).top;
    // In a compact header the lightning can occupy the top-right corner.
    // Move the close control to the opposite corner rather than covering the
    // very button this intro asks the owner to hold.
    final closeOnLeft =
        lightning.top < paddingTop + 72 && lightning.right > screen.width - 90;
    // The card starts below the whole close control, so the cross never sits
    // over its first line. Keep this in step with the Positioned close below:
    // its SafeArea top inset, its surrounding padding and its square target.
    final cardTop =
        paddingTop + _closeInset + _closeTapSize + _cardGapBelowClose;
    // The card never spans more than two fifths of the screen, and it also
    // stops short of the highest target whenever there is room between the
    // close and that control. Bounding it above the targets keeps both the
    // markers clear and its own scrolls live at large font scales; only when
    // a target sits inside the header band is the card allowed to overlap it
    // (and then it stays transparent to presses below).
    final targetTops = [
      if (!lightning.isEmpty) lightning.top,
      if (!auto.isEmpty) auto.top,
    ];
    final highestTargetTop = targetTops.isEmpty
        ? double.infinity
        : targetTops.reduce(math.min);
    final roomAboveTargets = highestTargetTop - _targetGap - cardTop;
    final screenCap = screen.height * 0.42;
    final cardMaxHeight = roomAboveTargets > 0
        ? math.min(screenCap, roomAboveTargets)
        : screenCap;
    // Whether the text fits the capped card at its real width decides what
    // the card answers: while it fits, every press falls through to the
    // controls beneath, and only when it overflows does the card need its
    // own scrolls. A card that would cover one of the very controls it
    // explains stays out of their way as well, scrolls or no.
    final textStyle = theme.textTheme.bodyMedium?.copyWith(height: 1.35);
    final cardTextWidth = (screen.width - 68).clamp(0.0, double.infinity);
    final textPainter = TextPainter(
      text: TextSpan(text: widget.body, style: textStyle),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: cardTextWidth);
    final cardFits = textPainter.height + 28 <= cardMaxHeight;
    final cardHeight = math.min(textPainter.height + 28, cardMaxHeight);
    final cardRect = Rect.fromLTRB(
      16,
      cardTop,
      screen.width - 16,
      cardTop + cardHeight,
    );
    final coversTargets =
        cardRect.overlaps(lightning) || cardRect.overlaps(auto);
    textPainter.dispose();
    return Material(
      key: simpleModeIntroKey,
      type: MaterialType.transparency,
      child: Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(
            child: CustomPaint(
              key: simpleModeIntroArrowsKey,
              painter: SimpleModeIntroPainter(lightning: lightning, auto: auto),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            top: cardTop,
            child: IgnorePointer(
              ignoring: cardFits || coversTargets,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: cardMaxHeight),
                child: SingleChildScrollView(
                  child: Material(
                    key: simpleModeIntroCardKey,
                    color: theme.colorScheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(20),
                    elevation: 8,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                      child: Text(widget.body, style: textStyle),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: closeOnLeft ? 0 : null,
            right: closeOnLeft ? null : 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(_closeInset),
                child: Material(
                  color: Colors.black.withValues(alpha: 0.45),
                  shape: const CircleBorder(),
                  child: IconButton(
                    key: simpleModeIntroCloseKey,
                    constraints: const BoxConstraints.tightFor(
                      width: _closeTapSize,
                      height: _closeTapSize,
                    ),
                    tooltip:
                        widget.closeTooltip ??
                        MaterialLocalizations.of(context).closeButtonTooltip,
                    icon: const Icon(
                      Icons.close,
                      color: Colors.white,
                      size: 18,
                    ),
                    onPressed: widget.onClose,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
