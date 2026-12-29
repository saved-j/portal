import 'dart:async';
import 'package:flutter/rendering.dart' show RenderSliver, MatrixUtils;

import 'package:fl_clash/common/context.dart';
import 'package:fl_clash/ui/context.dart';
import 'package:fl_clash/ui/dialog.dart';
import 'package:fl_clash/ui/haptics.dart';
import 'package:fl_clash/ui/liquid_glass.dart';
import 'package:fl_clash/ui/typography.dart';
import 'package:material_ui/material_ui.dart';

/// Findable by tests and by the parent integration: the dim layer, the
/// floating hint, the pinned OK button and the two Back-question answers.
const autoExclusionTutorialDimKey = Key('auto-exclusion-tutorial-dim');
const autoExclusionTutorialHintKey = Key('auto-exclusion-tutorial-hint');
const autoExclusionTutorialOkKey = Key('auto-exclusion-tutorial-ok');
const autoExclusionTutorialBackSaveKey = Key(
  'auto-exclusion-tutorial-back-save',
);
const autoExclusionTutorialBackDiscardKey = Key(
  'auto-exclusion-tutorial-back-discard',
);

enum AutoExclusionBackChoice { save, discard, stay }

/// The screen margin the hint panel and the pinned OK button respect.
const autoExclusionMargin = 16.0;

/// Without this much readable height the hint stays hidden.
const autoExclusionMinHintRoom = 60.0;

/// The Back question itself, in the app's own dialog language: the last
/// action is the default and comes out filled. True saves, false discards,
/// and a dismissed question stays.
Future<AutoExclusionBackChoice> autoExclusionAskSaveOrDiscard(
  BuildContext context, {
  required String title,
  required String saveLabel,
  required String discardLabel,
}) async {
  final saved = await showFloatingDialog<bool>(
    context: context,
    child: CommonDialog(
      title: title,
      actions: [
        TextButton(
          key: autoExclusionTutorialBackDiscardKey,
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(discardLabel),
        ),
        TextButton(
          key: autoExclusionTutorialBackSaveKey,
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(saveLabel),
        ),
      ],
    ),
  );
  return switch (saved) {
    true => AutoExclusionBackChoice.save,
    false => AutoExclusionBackChoice.discard,
    null => AutoExclusionBackChoice.stay,
  };
}

/// The AUTO exclusion mini-tutorial: a dimmed screen with a cutout over the
/// server list and a green frame around it, the explanation as an upper
/// overlay panel over the subscription info card and following it as the
/// list scrolls, and a Material OK button pinned to the screen's bottom-right
/// corner, liquid glass while transparency is on.
///
/// It is drawn over the dashboard rather than inside it, so the layout under
/// the dim is the real one; the checkboxes the parent adds to the server rows
/// stay live and reachable. The owner leaves by OK, which saves without a
/// question, or by the system Back, which asks «Сохранить изменения?» first.
///
/// The host supplies every word — [hint] and the labels — from its own
/// translations; when a label is omitted the app's current localization is
/// used. The card is located by [anchorKey] (a key on the card) or by
/// [anchorLink] (the link of a [CompositedTransformTarget] on the card), so
/// the hint can cover and follow it. The green spotlight frames
/// [serverListKey] (a key on the server list), falling back to the card only
/// when no list key is supplied. [scrollable] is the list the anchors live in
/// so the hint and spotlight follow its scrolls; when omitted, the scrollable
/// of the first mounted anchor is used. [onSave] and [onDiscard] are the
/// owner's two confirmed answers; each also tells the host to close the
/// overlay.
class AutoExclusionTutorial extends StatefulWidget {
  const AutoExclusionTutorial({
    super.key,
    required this.hint,
    required this.onSave,
    required this.onDiscard,
    this.anchorKey,
    this.anchorLink,
    this.serverListKey,
    this.scrollable,
    this.okLabel,
    this.backTitle,
    this.backSaveLabel,
    this.backDiscardLabel,
    this.dimColor = const Color(0xB8000000),
  });

  /// The explanation the parent localized, shown over the subscription card.
  final String hint;

  /// The owner confirmed saving: the parent persists the exclusions and
  /// closes the overlay. Called by OK and by the Back question's Yes.
  final VoidCallback onSave;

  /// The owner confirmed discarding: the parent drops the exclusions and
  /// closes the overlay. Called by the Back question's No.
  final VoidCallback onDiscard;

  /// A key on the subscription info card. When both [anchorKey] and
  /// [anchorLink] are given the key wins.
  final GlobalKey? anchorKey;

  /// The link of the subscription info card's [CompositedTransformTarget].
  final LayerLink? anchorLink;

  /// A key on the server list the green highlight frames. Only the part of
  /// the measured list visible on screen is framed, so tall scroll content
  /// never stretches the spotlight off screen. When omitted, the card anchor
  /// is framed instead.
  final GlobalKey? serverListKey;

  /// The scrollable the anchors live in; the overlay re-measures on its scrolls.
  /// When omitted, the scrollable of the first mounted anchor is used.
  final ScrollableState? scrollable;

  final String? okLabel;
  final String? backTitle;
  final String? backSaveLabel;
  final String? backDiscardLabel;
  final Color dimColor;

  @override
  AutoExclusionTutorialState createState() => AutoExclusionTutorialState();
}

class AutoExclusionTutorialState extends State<AutoExclusionTutorial> {
  ScrollPosition? _position;

  @override
  void initState() {
    super.initState();
    _syncScrollListener();
    // The card is measured only after the first layout: a LayerLink has no
    // leader before it, a just-attached key no box, and a lazy list no
    // element for the card yet. One rebuild after the frame puts the cutout
    // and the hint where the card really is, and picks up the list's scroll
    // position from the now-mounted anchor.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      _syncScrollListener();
      setState(() {});
    });
  }

  @override
  void didUpdateWidget(AutoExclusionTutorial oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scrollable != widget.scrollable ||
        oldWidget.anchorKey != widget.anchorKey ||
        oldWidget.serverListKey != widget.serverListKey) {
      _syncScrollListener();
    }
  }

  @override
  void dispose() {
    _position?.removeListener(_onScroll);
    super.dispose();
  }

  void _syncScrollListener() {
    final position = widget.scrollable?.position ?? _positionFromAnchor();
    if (identical(position, _position)) {
      return;
    }
    _position?.removeListener(_onScroll);
    _position = position;
    _position?.addListener(_onScroll);
  }

  ScrollPosition? _positionFromAnchor() {
    for (final key in [widget.anchorKey, widget.serverListKey]) {
      final context = key?.currentContext;
      if (context == null) {
        continue;
      }
      final position = Scrollable.maybeOf(context)?.position;
      if (position != null) {
        return position;
      }
    }
    return null;
  }

  void _onScroll() {
    if (!mounted) {
      return;
    }
    // Rebuild after the frame, not during it: a scroll jump re-lays out the
    // list in the same frame, and a build that measured the card before the
    // layout would paint the hint a frame behind the list. One callback per
    // notification is fine; the last one builds with the settled layout.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  /// Safe live RenderBox lookup: during a rebuild or a reparent a key's
  /// context can point at an inactive element for a frame; treat that frame
  /// as not measured yet, exactly as the first-run tour does.
  RenderBox? _renderBoxOf(GlobalKey? key) {
    final context = key?.currentContext;
    if (context == null || !context.mounted) {
      return null;
    }
    RenderObject? box;
    try {
      box = context.findRenderObject();
    } catch (_) {
      return null;
    }
    if (box is! RenderBox || !box.hasSize || !box.attached) {
      return null;
    }
    return box;
  }

  /// A keyed box in screen coordinates, or null until it is laid out.
  Rect? _keyGlobalRect(GlobalKey? key) {
    final object = key?.currentContext?.findRenderObject();
    if (object is RenderSliver && object.attached && object.geometry != null) {
      return MatrixUtils.transformRect(object.getTransformTo(null), object.paintBounds);
    }
    final box = _renderBoxOf(key);
    if (box == null) {
      return null;
    }
    return box.localToGlobal(Offset.zero) & box.size;
  }

  /// The card in screen coordinates, by key or by its layer link.
  Rect? _anchorGlobalRect() {
    if (widget.anchorKey != null) {
      return _keyGlobalRect(widget.anchorKey);
    }
    final leader = widget.anchorLink?.leader;
    final size = widget.anchorLink?.leaderSize;
    if (leader == null || size == null) {
      return null;
    }
    // The leader's offset is where the target lies on screen; the link's
    // recorded layout size is the target's, so the two make the card's
    // rectangle.
    final rect = leader.offset & size;
    return rect.isEmpty ? null : rect;
  }

  /// The server-list rect in overlay coordinates, clipped to the part that
  /// is visible on screen. Tall scroll content otherwise stretches the
  /// spotlight far below the viewport.
  Rect? _visibleListRect(Rect? list, Rect viewport) {
    if (list == null) {
      return null;
    }
    final clipped = list.intersect(viewport);
    return clipped.isEmpty ? null : clipped;
  }

  /// Where the overlay itself lies, to draw the cutout in its coordinates.
  Offset _overlayOrigin() {
    RenderObject? box;
    try {
      box = context.findRenderObject();
    } catch (_) {
      return Offset.zero;
    }
    return box is RenderBox ? box.localToGlobal(Offset.zero) : Offset.zero;
  }

  /// The Back question. The route the host pops, or the overlay the host
  /// removes, is the host's call: here the owner only answers, and the
  /// matching callback fires. Returns false when the owner stayed.
  Future<bool> confirmExit() async {
    final l10n = context.appLocalizations;
    final choice = await autoExclusionAskSaveOrDiscard(
      context,
      title: widget.backTitle ?? l10n.saveChanges,
      saveLabel: widget.backSaveLabel ?? l10n.yes,
      discardLabel: widget.backDiscardLabel ?? l10n.no,
    );
    if (!mounted) {
      return false;
    }
    switch (choice) {
      case AutoExclusionBackChoice.save:
        widget.onSave();
        return true;
      case AutoExclusionBackChoice.discard:
        widget.onDiscard();
        return true;
      case AutoExclusionBackChoice.stay:
        return false;
    }
  }

  /// OK is the one way out that never asks: it saves and exits at once.
  void _ok() {
    AppHaptics.tap();
    widget.onSave();
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final padding = MediaQuery.paddingOf(context);
    final origin = _overlayOrigin();
    final cardGlobal = _anchorGlobalRect();
    final card = cardGlobal?.shift(-origin);
    final listGlobal = widget.serverListKey != null
        ? _keyGlobalRect(widget.serverListKey)
        : cardGlobal;
    final safeViewport = Rect.fromLTRB(
      0,
      padding.top,
      screen.width,
      screen.height - padding.bottom,
    ).deflate(autoExclusionMargin);
    final list = _visibleListRect(listGlobal?.shift(-origin), safeViewport);
    // The cutout frames the visible server list rather than the card; the
    // hint is an upper layer panel over the card itself.
    final hole = list?.inflate(6);
    final safeTop = padding.top + autoExclusionMargin;
    final safeBottom = screen.height - padding.bottom - autoExclusionMargin;
    final safeHeight = (safeBottom - safeTop).clamp(0.0, double.infinity);
    final hintMaxHeight = (screen.height * 0.42).clamp(0.0, safeHeight);
    final cardOnScreen =
        card != null &&
        card.overlaps(
          Rect.fromLTRB(
            0,
            padding.top,
            screen.width,
            screen.height - padding.bottom,
          ),
        );
    final showHint = cardOnScreen && hintMaxHeight >= autoExclusionMinHintRoom;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        // The system Back asks before anything is lost. OK never lands here.
        if (!didPop) {
          unawaited(confirmExit());
        }
      },
      child: Material(
        type: MaterialType.transparency,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  key: autoExclusionTutorialDimKey,
                  painter: AutoExclusionDimPainter(
                    hole: hole,
                    color: widget.dimColor,
                  ),
                ),
              ),
            ),
            if (showHint)
              Positioned.fill(
                child: CustomSingleChildLayout(
                  delegate: _HintLayoutDelegate(
                    anchorCenterY: card.center.dy,
                    margin: autoExclusionMargin,
                    safeTop: safeTop,
                    safeBottom: safeBottom,
                    maxHeight: hintMaxHeight,
                  ),
                  child: _hintCard(context),
                ),
              ),
            Positioned(
              right: autoExclusionMargin,
              bottom: autoExclusionMargin,
              child: SafeArea(child: _okButton(context)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _hintCard(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      key: autoExclusionTutorialHintKey,
      color: theme.colorScheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(20),
      elevation: 8,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: SingleChildScrollView(
                child: Text(
                  widget.hint,
                  style: AppTextStyle.subheadline.of(context).copyWith(height: 1.35),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _okButton(BuildContext context) {
    final colorScheme = context.colorScheme;
    final glass = LiquidGlassScope.dockOf(context);
    final style =
        FilledButton.styleFrom(
          backgroundColor: colorScheme.primary,
          foregroundColor: colorScheme.onPrimary,
        ).merge(
          glass
              ? LiquidGlass.buttonStyle(
                  (_) =>
                      LiquidGlassStyle.tinted(colorScheme, colorScheme.primary),
                )
              : const ButtonStyle(),
        );
    return FilledButton(
      key: autoExclusionTutorialOkKey,
      style: style,
      onPressed: _ok,
      child: Text(widget.okLabel ?? context.appLocalizations.tutorialOk),
    );
  }
}

/// Lays the hint panel over the card: centered on the anchor and clamped to
/// the safe vertical bounds, so it follows scrolls without leaving the screen.
class _HintLayoutDelegate extends SingleChildLayoutDelegate {
  const _HintLayoutDelegate({
    required this.anchorCenterY,
    required this.margin,
    required this.safeTop,
    required this.safeBottom,
    required this.maxHeight,
  });

  final double anchorCenterY;
  final double margin;
  final double safeTop;
  final double safeBottom;
  final double maxHeight;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final width = (constraints.maxWidth - margin * 2).clamp(
      0.0,
      double.infinity,
    );
    return BoxConstraints(
      minWidth: width,
      maxWidth: width,
      maxHeight: maxHeight,
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final centered = anchorCenterY - childSize.height / 2;
    final lowestTop = safeBottom - childSize.height;
    final top = lowestTop <= safeTop
        ? safeTop
        : centered.clamp(safeTop, lowestTop);
    return Offset(margin, top);
  }

  @override
  bool shouldRelayout(_HintLayoutDelegate oldDelegate) =>
      oldDelegate.anchorCenterY != anchorCenterY ||
      oldDelegate.margin != margin ||
      oldDelegate.safeTop != safeTop ||
      oldDelegate.safeBottom != safeBottom ||
      oldDelegate.maxHeight != maxHeight;
}

/// The dimmed screen with a rounded cutout over the server list and a green
/// ring on it, the tour's own spotlight: the dim is painted but never touched,
/// so the list under it keeps scrolling and the checkboxes stay reachable.
class AutoExclusionDimPainter extends CustomPainter {
  AutoExclusionDimPainter({required this.hole, required this.color});

  final Rect? hole;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final outer = Path()..addRect(Offset.zero & size);
    if (hole == null) {
      canvas.drawPath(outer, Paint()..color = color);
      return;
    }
    final outline = RSuperellipse.fromRectAndRadius(
      hole!, const Radius.circular(18),
    );
    final inner = Path()..addRSuperellipse(outline);
    canvas.drawPath(
      Path.combine(PathOperation.difference, outer, inner),
      Paint()..color = color,
    );
    canvas.drawRSuperellipse(
      outline,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xFF00F5A0),
    );
    _arrow(canvas, size, hole!);
  }

  /// The yellow pointer beside the card, at its own height, so it never lands
  /// on the hint and never covers the text it belongs to.
  void _arrow(Canvas canvas, Size size, Rect hole) {
    const yellow = Color(0xFFFFD400);
    const half = 16.0;
    const shaft = 9.0;
    final cy = hole.center.dy;
    final spaceRight = size.width - (hole.right + 18);
    final spaceLeft = hole.left - 18;
    final right = spaceRight >= spaceLeft;
    final len = ((right ? spaceRight : spaceLeft) - 8).clamp(0.0, 92.0);
    if (len < 24) {
      return;
    }
    final headLen = (len * 0.45).clamp(14.0, 26.0);
    final tipX = right ? hole.right + 18 : hole.left - 18;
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
  }

  @override
  bool shouldRepaint(AutoExclusionDimPainter oldDelegate) =>
      oldDelegate.hole != hole || oldDelegate.color != color;
}
