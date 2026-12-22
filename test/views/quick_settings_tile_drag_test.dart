import 'dart:ui' as ui;

import 'package:fl_clash/views/tutorial/quick_settings_guide.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<double> _tileY(double phase) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..scale(4);
  QuickSettingsGuidePainter(
    progress: (3 + phase) / QuickSettingsGuide.stepCount,
    staticAllSteps: false,
    lineColor: Colors.black,
    accentColor: const Color(0xffff00ff),
    onAccentColor: Colors.white,
    screenColor: Colors.white,
    tileColor: const Color(0xffdddddd),
  ).paint(canvas, QuickSettingsGuidePainter.logicalSize);
  final picture = recorder.endRecording();
  final image = await picture.toImage(672, 424);
  final bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  var count = 0;
  var sumY = 0.0;
  // Only the phone's right-hand tile column; exclude the pencil and legend.
  for (var y = 20 * 4; y < 73 * 4; y++) {
    for (var x = 59 * 4; x < 76 * 4; x++) {
      final i = (y * image.width + x) * 4;
      if (bytes.getUint8(i) > 240 &&
          bytes.getUint8(i + 1) < 20 &&
          bytes.getUint8(i + 2) > 240 &&
          bytes.getUint8(i + 3) > 240) {
        count++;
        sumY += y / 4;
      }
    }
  }
  image.dispose();
  picture.dispose();
  expect(count, greaterThan(100), reason: 'a visible filled Portal tile');
  return sumY / count;
}

void main() {
  testWidgets('Portal tile is dragged from available tiles to the upper grid', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final start = await _tileY(0.08);
      final finish = await _tileY(0.78);
      expect(
        start,
        greaterThan(50),
        reason: 'starts in the lower available list',
      );
      expect(finish, lessThan(35), reason: 'ends in the upper active grid');
      expect(
        start - finish,
        greaterThan(20),
        reason: 'moves upward, not a plus tap',
      );
    });
  });
}
