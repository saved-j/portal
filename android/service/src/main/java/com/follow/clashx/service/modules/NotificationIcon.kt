package com.follow.clashx.service.modules

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.util.Base64

/// How the shade's icon source can be rendered by the native notification layer.
internal enum class IconSourceFormat {
    /// No icon source: keep the generic funnel.
    NONE,

    /// A `data:image/<png|jpeg|webp|gif>;base64,...` URI: decodable to a raster here.
    RASTER_DATA_URI,

    /// A `data:image/svg+xml;base64,...` URI: not decodable by the native layer.
    SVG,

    /// A remote http(s) URL: the notification layer never fetches it.
    REMOTE,

    /// Anything else the native layer does not understand.
    UNSUPPORTED,
}

/// Classifies an icon source without decoding it, so the decision and the cache key stay pure
/// and JVM-testable. The source is never logged or returned — it may embed credentials.
internal fun classifyIconSource(src: String): IconSourceFormat = when {
    src.isBlank() -> IconSourceFormat.NONE
    src.startsWith("data:image/svg+xml", ignoreCase = true) -> IconSourceFormat.SVG
    src.startsWith("data:image/", ignoreCase = true) -> IconSourceFormat.RASTER_DATA_URI
    src.startsWith("http://", ignoreCase = true) || src.startsWith("https://", ignoreCase = true) ->
        IconSourceFormat.REMOTE

    else -> IconSourceFormat.UNSUPPORTED
}

/// The base64 body of a raster data URI, or null when [src] is not one.
internal fun rasterDataUriBase64(src: String): String? {
    if (classifyIconSource(src) != IconSourceFormat.RASTER_DATA_URI) return null
    val comma = src.indexOf(',')
    if (comma < 0) return null
    return src.substring(comma + 1).ifBlank { null }
}

/// Decodes a raster data URI to a small bounded bitmap, or null when the source is absent,
/// unsupported (SVG/remote) or malformed. The bitmap is scaled down so a large icon never
/// blows the RemoteViews binder budget or the cache.
internal fun decodeRasterIcon(src: String, maxPixel: Int = ICON_MAX_PIXEL): Bitmap? {
    val body = rasterDataUriBase64(src) ?: return null
    val bytes = try {
        Base64.decode(body, Base64.DEFAULT)
    } catch (_: IllegalArgumentException) {
        return null
    }
    val decoded = BitmapFactory.decodeByteArray(bytes, 0, bytes.size) ?: return null
    return bounded(decoded, maxPixel)
}

private fun bounded(bitmap: Bitmap, maxPixel: Int): Bitmap {
    val width = bitmap.width
    val height = bitmap.height
    if (width <= maxPixel && height <= maxPixel) return bitmap
    val scale = minOf(maxPixel.toFloat() / width, maxPixel.toFloat() / height)
    val scaled = Bitmap.createScaledBitmap(
        bitmap,
        (width * scale).toInt().coerceAtLeast(1),
        (height * scale).toInt().coerceAtLeast(1),
        true,
    )
    if (scaled !== bitmap) bitmap.recycle()
    return scaled
}

/// Decodes an icon only when its source changes, so a 1-second stats tick that re-posts the
/// same source never re-decodes and never touches the network. The decoder is injected so the
/// cache is JVM-testable without an Android Bitmap.
internal class IconBitmapCache(
    private val decode: (String) -> Bitmap?,
) {
    // null, not "": an empty source is a real "no icon" state that still decodes (to null) once,
    // and a "" key would collide with it so the very first empty resolve was never decoded.
    private var key: String? = null
    private var cached: Bitmap? = null

    fun resolve(src: String): Bitmap? {
        if (src == key) return cached
        key = src
        cached = decode(src)
        return cached
    }
}

/// The icon slot is 16dp; 64px covers it at 4x while staying far under the binder limit.
internal const val ICON_MAX_PIXEL = 64
