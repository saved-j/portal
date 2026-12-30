import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Tooltip;

extension TooltipFinders on CommonFinders {
  // Flutter's byTooltip only sees material_ui tooltips via RawTooltip's
  // semantics, which may be intentionally excluded from the accessible name.
  Finder byMaterialUiTooltip(String message) => byWidgetPredicate(
    (widget) => widget is Tooltip && widget.message == message,
    description: 'material_ui Tooltip($message)',
  );
}
