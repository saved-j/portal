import 'package:fl_clash/ui/context.dart';
import 'package:fl_clash/ui/shape.dart';
import 'package:fl_clash/ui/surface.dart';
import 'package:fl_clash/ui/typography.dart';
import 'package:material_ui/material_ui.dart';

class SegmentedControl<T> extends StatelessWidget {
  const SegmentedControl({
    super.key,
    required this.segments,
    required this.value,
    required this.onChanged,
    this.labelFontSize,
  });

  static const double _minHeight = 44;
  static const double _inset = 4;

  final List<(T, String)> segments;
  final T value;
  final ValueChanged<T>? onChanged;
  final double? labelFontSize;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final count = segments.length;
    final index = segments.indexWhere((segment) => segment.$1 == value);
    final base = Theme.of(context).textTheme.bodyMedium!;
    return Container(
      // The control hugs its labels: a minimum height for one line of text, and
      // it grows when a larger text scale wraps a label onto two lines. A fixed
      // height would crop the second line the owner asked for.
      constraints: const BoxConstraints(minHeight: _minHeight),
      padding: const EdgeInsets.all(_inset),
      decoration: ShapeDecoration(
        color: context.raisedSurfaceLevel.colorOf(colorScheme),
        shape: AppShape.full,
      ),
      child: Stack(
        // The row of segments sizes to its two-line labels, and a loose Stack
        // parks that shorter row at the top of the pill. Center the row inside
        // the pill so the labels' ink is centered vertically, not just inside
        // their own (shorter) cell.
        alignment: Alignment.center,
        children: [
          if (index >= 0)
            Positioned.fill(
              child: AnimatedAlign(
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOutCubic,
                alignment: AlignmentDirectional(
                  count == 1 ? 0 : index * 2 / (count - 1) - 1,
                  0,
                ),
                child: FractionallySizedBox(
                  widthFactor: 1 / count,
                  heightFactor: 1,
                  child: DecoratedBox(
                    decoration: ShapeDecoration(
                      color: onChanged == null
                          ? colorScheme.onSurface.withValues(alpha: 0.12)
                          : colorScheme.primary,
                      shape: AppShape.full,
                    ),
                  ),
                ),
              ),
            ),
          Row(
            children: [
              for (final (option, label) in segments)
                Expanded(
                  child: Semantics(
                    selected: option == value,
                    enabled: onChanged != null,
                    button: true,
                    child: FocusRing(
                      shape: AppShape.full,
                      standsOff: option == value,
                      child: Material(
                        type: MaterialType.transparency,
                        shape: AppShape.full,
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          customBorder: AppShape.full,
                          mouseCursor: option == value
                              ? SystemMouseCursors.basic
                              : null,
                          splashFactory: option == value
                              ? NoSplash.splashFactory
                              : null,
                          // A null onTap would unfocus the selected segment.
                          onTap: onChanged == null
                              ? null
                              : option == value
                              ? () {}
                              : () => onChanged!(option),
                          child: Center(
                            heightFactor: 1,
                            child: AnimatedDefaultTextStyle(
                              duration: const Duration(milliseconds: 200),
                              // The label keeps the subheadline face but not its
                              // forced line height: a two-line label drawn with
                              // `height` leading puts its glyph ink toward the
                              // top of the pill on Android, so the lines use the
                              // font's natural height and the Center above
                              // centers the ink itself on every platform.
                              style: TextStyle(
                                fontFamily: base.fontFamily,
                                fontFamilyFallback: base.fontFamilyFallback,
                                decoration: base.decoration,
                                fontSize:
                                    labelFontSize ??
                                    AppTextStyle.subheadline.size,
                                fontWeight: option == value
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                letterSpacing: 0,
                                color: onChanged == null
                                    ? colorScheme.onSurface.withValues(
                                        alpha: 0.38,
                                      )
                                    : option == value
                                    ? colorScheme.onPrimary
                                    : colorScheme.onSurfaceVariant,
                              ),
                              // Two lines, not one: a large text scale wraps the
                              // label instead of widening the control or clipping
                              // the owner's words behind an ellipsis.
                              child: Text(
                                label,
                                maxLines: 2,
                                softWrap: true,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
