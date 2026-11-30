import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:fl_clash/widgets/icon.dart';
import 'package:flutter_test/flutter_test.dart';

/// The native shade decodes only a bounded raster data URI, so the selected
/// filter's icon — which is often a remote URL or an SVG — is resolved on the
/// Flutter side into a small PNG data URI before it is synced. These tests pin
/// that resolution for all four source shapes (raster data URI, remote raster,
/// remote SVG, SVG data URI), for a failed resolution (fallback to ''), and
/// for the 1-second stats tick (a repeat resolve never re-fetches or
/// re-rasterizes). The real rasterizer and network read are injected, so the
/// tests never touch the engine or the network.
void main() {
  group('FilterIconResolver', () {
    late List<bool> rasterizedAsSvg;

    Future<Uint8List?> rasterize(Uint8List bytes, bool isSvg) async {
      rasterizedAsSvg.add(isSvg);
      return _onePixelPng;
    }

    setUp(() => rasterizedAsSvg = []);

    test('resolves a raster data URI to a bounded PNG data URI', () async {
      final resolver = FilterIconResolver(rasterize: rasterize);
      final src = 'data:image/png;base64,${base64Encode([1, 2, 3])}';

      final resolved = await resolver.resolve(src);

      expect(resolved, 'data:image/png;base64,${base64Encode(_onePixelPng)}');
      expect(rasterizedAsSvg, [false]);
    });

    test('resolves a remote raster to a bounded PNG data URI', () async {
      final resolver = FilterIconResolver(
        readRemote: (_) async => Uint8List.fromList([1, 2, 3]),
        rasterize: rasterize,
      );

      final resolved = await resolver.resolve('https://example.test/a.png');

      expect(resolved, startsWith('data:image/png;base64,'));
      expect(rasterizedAsSvg, [false]);
    });

    test('resolves a remote SVG to a bounded PNG data URI', () async {
      final resolver = FilterIconResolver(
        readRemote: (_) async => Uint8List.fromList([1, 2, 3]),
        rasterize: rasterize,
      );

      final resolved = await resolver.resolve('https://example.test/a.svg');

      expect(resolved, startsWith('data:image/png;base64,'));
      expect(rasterizedAsSvg, [true]);
    });

    test('resolves an SVG data URI to a bounded PNG data URI', () async {
      final resolver = FilterIconResolver(rasterize: rasterize);
      final src = 'data:image/svg+xml;base64,${base64Encode([1, 2, 3])}';

      final resolved = await resolver.resolve(src);

      expect(resolved, startsWith('data:image/png;base64,'));
      expect(rasterizedAsSvg, [true]);
    });

    test('falls back to empty when the bytes cannot be rasterized', () async {
      final resolver = FilterIconResolver(rasterize: (_, _) async => null);

      final resolved = await resolver.resolve(
        'data:image/png;base64,${base64Encode([1, 2, 3])}',
      );

      expect(resolved, isEmpty);
    });

    test('falls back to empty when the remote fetch yields nothing', () async {
      final resolver = FilterIconResolver(
        readRemote: (_) async => null,
        rasterize: rasterize,
      );

      final resolved = await resolver.resolve('https://example.test/a.png');

      expect(resolved, isEmpty);
      expect(rasterizedAsSvg, isEmpty);
    });

    test('falls back to empty for an empty source without fetching', () async {
      var reads = 0;
      final resolver = FilterIconResolver(
        readRemote: (_) async {
          reads++;
          return null;
        },
        rasterize: rasterize,
      );

      final resolved = await resolver.resolve('');

      expect(resolved, isEmpty);
      expect(reads, 0);
    });

    test('a repeat resolve of the same source never re-fetches or re-rasterizes',
        () async {
      var reads = 0;
      var rasterizes = 0;
      final resolver = FilterIconResolver(
        readRemote: (_) async {
          reads++;
          return Uint8List.fromList([1]);
        },
        rasterize: (_, _) async {
          rasterizes++;
          return _onePixelPng;
        },
      );
      const src = 'https://example.test/a.png';

      await resolver.resolve(src);
      await resolver.resolve(src);

      expect(reads, 1);
      expect(rasterizes, 1);
    });

    testWidgets('the production rasterizer decodes raster and SVG into PNG',
        (tester) async {
      final resolver = FilterIconResolver();
      final rasterUri = 'data:image/png;base64,${base64Encode(_onePixelPng)}';
      final svg = utf8.encode(
        '<svg xmlns="http://www.w3.org/2000/svg" width="16" height="8" '
        'viewBox="0 0 16 8"><rect width="16" height="8" fill="red"/></svg>',
      );
      final svgUri = 'data:image/svg+xml;base64,${base64Encode(svg)}';

      final completed = await tester.runAsync(() async {
        for (final (src, expectedWidth, expectedHeight) in [
          (rasterUri, 64, 64),
          (svgUri, 64, 32),
        ]) {
          final result = await resolver.resolve(src).timeout(
            const Duration(seconds: 15),
          );
          expect(result, startsWith('data:image/png;base64,'));
          final bytes = base64Decode(
            result.substring('data:image/png;base64,'.length),
          );
          expect(bytes.take(8).toList(), [137, 80, 78, 71, 13, 10, 26, 10]);
          final codec = await ui.instantiateImageCodec(bytes).timeout(
            const Duration(seconds: 15),
          );
          try {
            final frame = await codec.getNextFrame().timeout(
              const Duration(seconds: 15),
            );
            expect(frame.image.width, expectedWidth);
            expect(frame.image.height, expectedHeight);
            frame.image.dispose();
          } finally {
            codec.dispose();
          }
        }
        return true;
      });
      expect(completed, isTrue);
    });
  });
}

/// A valid 1x1 PNG, so the fake rasterizer returns bytes a real decoder would
/// accept while the tests never actually decode them.
final _onePixelPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);
