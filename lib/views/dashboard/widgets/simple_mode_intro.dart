import 'package:material_ui/material_ui.dart';

/// The intro's own keys, distinct from the first-run tour's and the AUTO
/// exclusion editor's: the parent integration finds them by these values.
const simpleModeIntroKey = ValueKey('portal-simple-intro');
const simpleModeIntroCloseKey = ValueKey('portal-simple-intro-close');
const simpleModeIntroArrowsKey = Key('simple-mode-intro-arrows');
const simpleModeIntroCardKey = Key('simple-mode-intro-card');

/// Paints the intro's arrow markers: a green ring around each target and a
/// yellow arrow pointing at it from whichever side has room. Nothing is
/// dimmed and nothing catches a pointer, so the controls under the intro
/// stay live — a long press on AUTO still opens its menu.
class SimpleModeIntroPainter extends CustomPainter {
  SimpleModeIntroPainter({required this.lightning, required this.auto});

  /// The two targets, in the intro's own coordinates.
  final Rect lightning;
  final Rect auto;

  /// How many arrows the latest paint actually drew; a target with no room
  /// beside it on a narrow screen gets its ring alone.
  int paintedArrows = 0;

  @override
  void paint(Canvas canvas, Size size) {
    paintedArrows = 0;
    _target(canvas, size, lightning);
    _target(canvas, size, auto);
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

  /// The pointer, as the tour draws it: a ten-pixel shaft into a thirty-pixel
  /// head, from the side of the target that has the room.
  void _arrow(Canvas canvas, Size size, Rect rect) {
    const yellow = Color(0xFFFFD400);
    const half = 16.0;
    const shaft = 9.0;
    final cy = rect.center.dy;
    final spaceRight = size.width - (rect.right + 18);
    final spaceLeft = rect.left - 18;
    final right = spaceRight >= spaceLeft;
    final len = ((right ? spaceRight : spaceLeft) - 8).clamp(0.0, 92.0);
    if (len < 24) {
      return;
    }
    final headLen = (len * 0.45).clamp(14.0, 26.0);
    final tipX = right ? rect.right + 18 : rect.left - 18;
    final dirX = right ? -1.0 : 1.0;
    final tailX = tipX - dirX * len;
    final head = Path()
      ..moveTo(tipX, cy)
      ..lineTo(tipX - dirX * headLen, cy - half)
      ..lineTo(tipX - dirX * headLen, cy + half)
      ..close();
    canvas.drawLine(
      Offset(tailX, cy),
      Offset(tipX - dirX * (headLen - 2), cy),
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
      oldDelegate.lightning != lightning || oldDelegate.auto != auto;
}

/// The first-entry Simple-mode intro: an arrow marker over the lightning
/// (manual ping) and one over Auto Fastest, the words under them, and a close
/// cross in the corner. The only thing that answers a pointer is the cross;
/// everything else is painted and lets the press through, so the owner's
/// first long press on a real control opens its menu, not a dead overlay.
///
/// The parent owns the lifecycle: it inserts the intro into the root overlay
/// from [PortalModeSwitch], passes the two targets as screen-space rects it
/// re-measures itself, and removes the entry — the explicit dismissal — when
/// any menu opens or the cross is pressed. [body] is the parent's own
/// localized text.
class SimpleModeIntro extends StatelessWidget {
  const SimpleModeIntro({
    super.key,
    required this.body,
    required this.lightningRect,
    required this.autoRect,
    required this.onClose,
    this.closeTooltip,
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
    final lightning = lightningRect.shift(-origin);
    final auto = autoRect.shift(-origin);
    // The words sit under the targets when both are high, above them when
    // either sits low, and never span more than two fifths of the screen.
    final targetsLow =
        lightning.bottom > screen.height * 0.6 ||
        auto.bottom > screen.height * 0.6;
    final paddingTop = MediaQuery.paddingOf(context).top;
    // In a compact header the lightning can occupy the top-right corner.
    // Move the close control to the opposite corner rather than covering the
    // very button this intro asks the owner to hold.
    final closeOnLeft =
        lightningRect.top < paddingTop + 72 &&
        lightningRect.right > screen.width - 90;
    final cardMaxHeight = screen.height * 0.42;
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
            top: targetsLow ? paddingTop + 16 : null,
            bottom: targetsLow ? null : 16,
            child: IgnorePointer(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: cardMaxHeight),
                child: Align(
                  alignment: targetsLow
                      ? Alignment.topCenter
                      : Alignment.bottomCenter,
                  child: SingleChildScrollView(
                    child: Material(
                      key: simpleModeIntroCardKey,
                      color: theme.colorScheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(20),
                      elevation: 8,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                        child: Text(
                          body,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            height: 1.35,
                          ),
                        ),
                      ),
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
                padding: const EdgeInsets.all(10),
                child: Material(
                  color: Colors.black.withValues(alpha: 0.45),
                  shape: const CircleBorder(),
                  child: IconButton(
                    key: simpleModeIntroCloseKey,
                    tooltip:
                        closeTooltip ??
                        MaterialLocalizations.of(context).closeButtonTooltip,
                    icon: const Icon(
                      Icons.close,
                      color: Colors.white,
                      size: 18,
                    ),
                    onPressed: onClose,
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
