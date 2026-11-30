import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:fl_clash/common/cache.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/plugins/app.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/ui/ui.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_svg/svg.dart';

const _maxCachedIconBytes = 16 << 20;

// The precache and the widget must resolve equal providers to share one
// ImageCache entry; 192 physical pixels cover a 48 dp icon box at 4x.
const _iconDecodeExtent = 192;

ImageProvider _iconImage(Uint8List bytes) {
  return ResizeImage(
    MemoryImage(bytes),
    width: _iconDecodeExtent,
    height: _iconDecodeExtent,
    policy: ResizeImagePolicy.fit,
  );
}

class _IconBytesCache {
  _IconBytesCache(this.maxBytes);

  final int maxBytes;
  final _entries = <String, Uint8List?>{};
  var _bytes = 0;

  bool contains(String key) => _entries.containsKey(key);

  Uint8List? operator [](String key) {
    if (!_entries.containsKey(key)) {
      return null;
    }
    return _entries[key] = _entries.remove(key);
  }

  void operator []=(String key, Uint8List? value) {
    remove(key);
    final size = value?.lengthInBytes ?? 0;
    if (size > maxBytes) {
      return;
    }
    _entries[key] = value;
    _bytes += size;
    while (_bytes > maxBytes) {
      remove(_entries.keys.first);
    }
  }

  void remove(String key) {
    _bytes -= _entries.remove(key)?.lengthInBytes ?? 0;
  }
}

final _decodedIcons = _IconBytesCache(_maxCachedIconBytes);
final _remoteIcons = _IconBytesCache(_maxCachedIconBytes);

Uint8List? _decodeIcon(String src) {
  if (!src.contains('base64,')) {
    return null;
  }
  if (_decodedIcons.contains(src)) {
    return _decodedIcons[src];
  }
  return _decodedIcons[src] = src.getBase64;
}

class CommonTargetIcon extends StatelessWidget {
  final String src;

  /// Shown while [src] is empty, loading or unreadable.
  final Widget? fallback;

  const CommonTargetIcon({super.key, required this.src, this.fallback});

  Widget _defaultIcon() {
    return fallback ?? const _ImagePlaceholder();
  }

  Widget _buildIcon() {
    if (src.isEmpty) {
      return _defaultIcon();
    }

    final base64 = _decodeIcon(src);
    if (base64 != null) {
      return _BytesImage(
        bytes: base64,
        isSvg: src.isSvg,
        fallback: _defaultIcon(),
      );
    }

    return ImageCacheWidget(src: src, defaultWidget: _defaultIcon());
  }

  @override
  Widget build(BuildContext context) {
    return _buildIcon();
  }
}

class _ImagePlaceholder extends StatelessWidget {
  const _ImagePlaceholder();

  @override
  Widget build(BuildContext context) {
    final size = IconTheme.of(context).size ?? 24;
    final colorScheme = context.colorScheme;
    return SizedBox.square(
      dimension: size,
      child: Center(
        child: GlyphIcon(
          AppGlyphs.photos,
          size: size * 0.7,
          color: Color.alphaBlend(
            colorScheme.onSurfaceVariant.opacity50,
            colorScheme.surface,
          ),
        ),
      ),
    );
  }
}

/// Stands for a proxy group without an icon: the first letter or digit of
/// its name, past any leading emoji the name already shows.
class GroupMonogram extends StatelessWidget {
  final String name;

  const GroupMonogram(this.name, {super.key});

  static final _letter = RegExp(r'[\p{L}\p{N}]', unicode: true);

  String get _mark {
    final letter = _letter.firstMatch(name)?.group(0);
    if (letter != null) {
      return letter.toUpperCase();
    }
    return name.characters.firstOrNull ?? '';
  }

  @override
  Widget build(BuildContext context) {
    final iconTheme = IconTheme.of(context);
    final size = iconTheme.size ?? 24;
    final mark = _mark;
    if (mark.isEmpty) {
      return const _ImagePlaceholder();
    }
    return SizedBox.square(
      dimension: size,
      child: Center(
        child: EmojiText(
          mark,
          maxLines: 1,
          style: AppTextStyle.custom(
            context,
            size: size * 0.62,
            leading: size * 0.62,
            weight: FontWeight.w600,
          ).copyWith(color: iconTheme.color),
        ),
      ),
    );
  }
}

class _BytesImage extends StatelessWidget {
  const _BytesImage({
    required this.bytes,
    required this.isSvg,
    required this.fallback,
    this.onError,
  });

  final Uint8List bytes;
  final bool isSvg;
  final Widget fallback;
  final VoidCallback? onError;

  Widget _buildFallback() {
    onError?.call();
    return fallback;
  }

  @override
  Widget build(BuildContext context) {
    return isSvg
        ? SvgPicture.memory(bytes, errorBuilder: (_, _, _) => _buildFallback())
        : Image(
            image: _iconImage(bytes),
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => _buildFallback(),
          );
  }
}

final _cacheManager = CacheManager(
  Config(
    DefaultCacheManager.key,
    fileService: HttpFileService()..concurrentFetches = maxConcurrentIconLoads,
  ),
);

Stream<Uint8List> _readCachedIcon(String src) {
  return _cacheManager
      .getFileStreamV2(src)
      .asyncMap((data) => data.file.readAsBytes());
}

var _readRemoteIcon = _readCachedIcon;

@visibleForTesting
set readRemoteIcon(Stream<Uint8List> Function(String src)? value) {
  _readRemoteIcon = value ?? _readCachedIcon;
}

Stream<Uint8List> _loadRemoteIcon(String src) {
  return _readRemoteIcon(src).map((bytes) {
    final current = _remoteIcons[src];
    final next = current != null && listEquals(current, bytes)
        ? current
        : bytes;
    return _remoteIcons[src] = next;
  });
}

Future<void> _decodeAhead(Uint8List bytes) {
  final completer = Completer<void>();
  final stream = _iconImage(bytes).resolve(ImageConfiguration.empty);
  late final ImageStreamListener listener;
  void finish() {
    stream.removeListener(listener);
    completer.complete();
  }

  // Each frame handed to a listener is its own handle on the decoded image,
  // which the image cache cannot release while one is left undisposed.
  listener = ImageStreamListener((image, _) {
    image.dispose();
    finish();
  }, onError: (_, _) => finish());
  stream.addListener(listener);
  return completer.future;
}

Future<void> precacheTargetIcons(Iterable<String> srcs) async {
  final pending = srcs
      .toSet()
      .where(
        (src) =>
            src.isNotEmpty &&
            !src.contains('base64,') &&
            !_remoteIcons.contains(src),
      )
      .map((src) async {
        try {
          await for (final bytes in _loadRemoteIcon(src)) {
            if (!src.isSvg) {
              await _decodeAhead(bytes);
            }
          }
        } catch (error) {
          commonPrint.log('Failed to precache icon ${redactUrl(src)}');
        }
      });
  await Future.wait(pending);
}

class ImageCacheWidget extends StatefulWidget {
  final String src;
  final Widget defaultWidget;

  const ImageCacheWidget({
    super.key,
    required this.src,
    required this.defaultWidget,
  });

  @override
  State<ImageCacheWidget> createState() => _ImageCacheWidgetState();
}

class _ImageCacheWidgetState extends State<ImageCacheWidget> {
  late final ValueNotifier<Uint8List?> _bytesNotifier;
  StreamSubscription? _streamSubscription;
  var _loadEnded = false;

  @override
  void initState() {
    super.initState();
    _bytesNotifier = ValueNotifier(_remoteIcons[widget.src]);
    _getImageFormCache();
  }

  @override
  void didUpdateWidget(covariant ImageCacheWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.src != widget.src) {
      _bytesNotifier.value = _remoteIcons[widget.src];
      _loadEnded = false;
      _getImageFormCache();
    }
  }

  void _getImageFormCache() {
    final src = widget.src;
    _streamSubscription?.cancel();
    _streamSubscription = null;
    if (src.isEmpty) {
      return;
    }
    _streamSubscription = _loadRemoteIcon(src).listen(
      (bytes) {
        if (mounted) {
          _bytesNotifier.value = bytes;
        }
      },
      onError: (Object error) {
        commonPrint.log('Failed to read icon $src: $error');
      },
      onDone: () {
        if (mounted && _bytesNotifier.value == null) {
          setState(() => _loadEnded = true);
        }
      },
    );
  }

  @override
  void dispose() {
    _streamSubscription?.cancel();
    _bytesNotifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Uint8List?>(
      valueListenable: _bytesNotifier,
      builder: (context, bytes, _) {
        if (bytes == null) {
          return _loadEnded || widget.src.isEmpty
              ? widget.defaultWidget
              : SizedBox.square(dimension: IconTheme.of(context).size ?? 24);
        }
        return _BytesImage(
          bytes: bytes,
          isSvg: widget.src.isSvg,
          fallback: widget.defaultWidget,
          onError: () => _remoteIcons.remove(widget.src),
        );
      },
    );
  }
}

class PackageIcon extends StatefulWidget {
  final String packageName;
  final double size;

  const PackageIcon({super.key, required this.packageName, required this.size});

  @override
  State<PackageIcon> createState() => _PackageIconState();
}

class _PackageIconState extends State<PackageIcon> {
  ImageProvider? _icon;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _showCachedIcon();
    _loadIcon();
  }

  @override
  void didUpdateWidget(covariant PackageIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.packageName != widget.packageName) {
      _showCachedIcon();
      _loadIcon();
    }
  }

  void _showCachedIcon() {
    _generation++;
    _icon = app?.getCachedPackageIcon(widget.packageName);
  }

  void _loadIcon() {
    final generation = _generation;
    app?.getPackageIcon(widget.packageName).then((icon) {
      if (!mounted ||
          generation != _generation ||
          icon == null ||
          icon == _icon) {
        return;
      }
      setState(() {
        _icon = icon;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final icon = _icon;
    if (icon == null) {
      return SizedBox(width: widget.size, height: widget.size);
    }
    return Image(
      image: icon,
      gaplessPlayback: true,
      width: widget.size,
      height: widget.size,
    );
  }
}

// ---- The selected filter's icon, resolved for the native shade (R-075) ----

/// The filter icon slot in the expanded shade is 16dp; 64px covers it at 4x
/// and keeps the PNG data URI far under the RemoteViews binder budget.
const _filterIconMaxPixel = 64;

/// Resolves a filter icon source — a raster/SVG data URI or a remote raster/SVG
/// URL — into a bounded PNG data URI the native notification layer decodes
/// directly, or '' when the source is empty or cannot be resolved. The source
/// is never logged or returned: it may embed a subscription key.
///
/// The remote read and the rasterizer are injectable so the decision path is
/// unit-testable without the engine or the network; the defaults share the
/// dashboard's caches.
class FilterIconResolver {
  FilterIconResolver({
    Future<Uint8List?> Function(String src)? readRemote,
    Future<Uint8List?> Function(Uint8List bytes, bool isSvg)? rasterize,
  })  : _readRemote = readRemote ?? _readRemoteIconFirst,
        _rasterize = rasterize ?? _rasterizePng;

  final Future<Uint8List?> Function(String src) _readRemote;
  final Future<Uint8List?> Function(Uint8List bytes, bool isSvg) _rasterize;

  // source -> resolved PNG data URI. '' records a source that resolved to
  // nothing, so a failed or empty source is not re-resolved on the next tick.
  final _resolved = <String, String>{};

  /// The bounded PNG data URI for [src], or '' when [src] is empty or cannot
  /// be resolved. Memoized by source: a repeat resolve returns the cached
  /// result without re-fetching or re-rasterizing (R-075's 1-second tick).
  Future<String> resolve(String src) async {
    if (src.isEmpty) return '';
    final cached = _resolved[src];
    if (cached != null) return cached;
    final result = await _resolveUncached(src);
    _resolved[src] = result;
    return result;
  }

  Future<String> _resolveUncached(String src) async {
    try {
      final bytes = await _iconBytes(src);
      if (bytes == null) return '';
      final png = await _rasterize(bytes, src.isSvg);
      if (png == null || png.isEmpty) return '';
      return 'data:image/png;base64,${base64Encode(png)}';
    } catch (_) {
      // A transport or decoder exception can itself contain the original URL.
      // Avoid logging it: subscription icon URLs may embed credentials.
      return '';
    }
  }

  Future<Uint8List?> _iconBytes(String src) async {
    if (src.contains('base64,')) {
      // A data URI (raster or SVG) is decoded here, never fetched.
      return src.getBase64;
    }
    if (src.isUrl) {
      return _readRemote(src);
    }
    // A local asset path or anything else the shade cannot fetch is no source.
    return null;
  }
}

/// The resolver the shade uses; its remote reads and rasterization share the
/// dashboard's caches. Tests build their own resolver with injected fakes.
final filterIconResolver = FilterIconResolver();

/// The first bytes of a remote icon, through the same CacheManager and
/// in-memory cache the dashboard reads. An empty or failed stream yields null.
Future<Uint8List?> _readRemoteIconFirst(String src) async {
  try {
    await for (final bytes in _loadRemoteIcon(src)) {
      return bytes;
    }
  } catch (_) {}
  return null;
}

/// Rasterizes [bytes] to a PNG no larger than [_filterIconMaxPixel] on a side,
/// or null when it cannot. [isSvg] selects the SVG path.
Future<Uint8List?> _rasterizePng(Uint8List bytes, bool isSvg) async {
  try {
    return isSvg
        ? await _rasterizeSvgPng(bytes)
        : await _rasterizeRasterPng(bytes);
  } catch (_) {
    return null;
  }
}

Future<Uint8List?> _rasterizeRasterPng(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  try {
    final frame = await codec.getNextFrame();
    final image = frame.image;
    try {
      final (width, height) = _fitFilterIcon(
        image.width.toDouble(),
        image.height.toDouble(),
      );
      if (width == image.width && height == image.height) {
        return await _pngBytes(image);
      }
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      canvas.drawImageRect(
        image,
        ui.Rect.fromLTWH(
          0,
          0,
          image.width.toDouble(),
          image.height.toDouble(),
        ),
        ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
        ui.Paint()..filterQuality = ui.FilterQuality.high,
      );
      final scaled = await recorder.endRecording().toImage(width, height);
      try {
        return await _pngBytes(scaled);
      } finally {
        scaled.dispose();
      }
    } finally {
      image.dispose();
    }
  } finally {
    codec.dispose();
  }
}

Future<Uint8List?> _rasterizeSvgPng(Uint8List bytes) async {
  // SvgBytesLoader compiles raw XML to vector_graphics bytes; BytesLoader
  // alone assumes the bytes were already compiled and rejects subscription SVGs.
  final info = await vg.loadPicture(SvgBytesLoader(bytes), null);
  final picture = info.picture;
  final size = info.size;
  final (width, height) = _fitFilterIcon(size.width, size.height);
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  if (size.width.isFinite &&
      size.height.isFinite &&
      size.width > 0 &&
      size.height > 0) {
    // The picture's coordinate space is the SVG's intrinsic size, so one
    // uniform scale maps it onto the bounded target (as vector_graphics
    // rasterizes its own widgets).
    final scale = math.min(width / size.width, height / size.height);
    canvas.scale(scale);
  }
  canvas.drawPicture(picture);
  picture.dispose();
  final image = await recorder.endRecording().toImage(width, height);
  try {
    return await _pngBytes(image);
  } finally {
    image.dispose();
  }
}

Future<Uint8List?> _pngBytes(ui.Image image) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data?.buffer.asUint8List();
}

/// The largest whole size no bigger than [_filterIconMaxPixel] on a side that
/// keeps the same aspect ratio; a missing or non-positive size defaults to a
/// square.
(int, int) _fitFilterIcon(double width, double height) {
  if (!width.isFinite || !height.isFinite || width <= 0 || height <= 0) {
    return (_filterIconMaxPixel, _filterIconMaxPixel);
  }
  final scale = math.min(
    _filterIconMaxPixel / width,
    _filterIconMaxPixel / height,
  );
  int fit(double dimension) {
    final value = (dimension * scale).round();
    if (value < 1) return 1;
    if (value > _filterIconMaxPixel) return _filterIconMaxPixel;
    return value;
  }

  return (fit(width), fit(height));
}
