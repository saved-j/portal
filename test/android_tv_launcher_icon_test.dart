import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

String _androidAttribute(String source, String element, String attribute) {
  final elementTag = RegExp('<$element\\b[^>]*>').firstMatch(source)!.group(0)!;
  return RegExp(
    'android:$attribute="([^"]+)"',
  ).firstMatch(elementTag)!.group(1)!;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('TV launcher icons meet density-specific minimum sizes', () async {
    const expectedSizes = {
      'mdpi': 80,
      'hdpi': 120,
      'xhdpi': 160,
      'xxhdpi': 240,
      'xxxhdpi': 320,
    };

    for (final MapEntry(key: density, value: size) in expectedSizes.entries) {
      final file = File(
        'android/app/src/main/res/'
        'mipmap-television-$density/ic_launcher.webp',
      );
      expect(file.existsSync(), isTrue, reason: 'missing ${file.path}');

      final codec = await ui.instantiateImageCodec(await file.readAsBytes());
      final frame = await codec.getNextFrame();
      expect(
        (frame.image.width, frame.image.height),
        (size, size),
        reason: file.path,
      );
      frame.image.dispose();
      codec.dispose();
    }
  });

  test('TV adaptive launcher icon stays centered in the safe zone', () async {
    final adaptiveIcon = File(
      'android/app/src/main/res/'
      'mipmap-television-anydpi-v26/ic_launcher.xml',
    ).readAsStringSync();
    expect(
      _androidAttribute(adaptiveIcon, 'foreground', 'drawable'),
      '@drawable/ic_launcher_foreground',
    );
    expect(
      _androidAttribute(adaptiveIcon, 'background', 'drawable'),
      '@color/ic_launcher_background',
    );

    // The foreground is a raster: the portal's lit pixels must sit inside the
    // adaptive-icon safe zone the launcher's circular mask keeps visible.
    final file = File(
      'android/app/src/main/res/drawable-mdpi/ic_launcher_foreground.png',
    );
    expect(file.existsSync(), isTrue, reason: 'missing ${file.path}');
    final codec = await ui.instantiateImageCodec(await file.readAsBytes());
    final frame = await codec.getNextFrame();
    final data = (await frame.image.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    ))!;
    final bytes = data.buffer.asUint8List();
    final width = frame.image.width;
    final height = frame.image.height;
    var minX = width, minY = height, maxX = -1, maxY = -1;
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final offset = (y * width + x) * 4;
        final luminance = 0.2126 * bytes[offset] +
            0.7152 * bytes[offset + 1] +
            0.0722 * bytes[offset + 2];
        if (luminance > 128) {
          if (x < minX) minX = x;
          if (x > maxX) maxX = x;
          if (y < minY) minY = y;
          if (y > maxY) maxY = y;
        }
      }
    }
    frame.image.dispose();
    codec.dispose();

    const safeZone = ui.Rect.fromLTWH(18, 18, 72, 72);
    final bounds = ui.Rect.fromLTRB(
      minX.toDouble(),
      minY.toDouble(),
      (maxX + 1).toDouble(),
      (maxY + 1).toDouble(),
    );
    expect(maxX, greaterThanOrEqualTo(minX), reason: 'portal has lit pixels');
    expect(bounds.left, greaterThanOrEqualTo(safeZone.left - 0.5));
    expect(bounds.top, greaterThanOrEqualTo(safeZone.top - 0.5));
    expect(bounds.right, lessThanOrEqualTo(safeZone.right + 0.5));
    expect(bounds.bottom, lessThanOrEqualTo(safeZone.bottom + 0.5));
    expect(bounds.center.dx, closeTo(safeZone.center.dx, 3));
    expect(bounds.center.dy, closeTo(safeZone.center.dy, 3));
  });
}
