package com.follow.clashx.service.modules

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * The native shade renders the selected filter's own icon in place of the generic funnel when it
 * can decode it — a raster data URI — and keeps the funnel as the fallback for an absent,
 * remote or SVG source. The decode is cached by source, so a 1-second stats tick never re-decodes
 * and never touches the network. The source itself is never logged (it may embed credentials).
 */
class NotificationIconTest {
    @Test
    fun `classifies raster data uris, svg and remote sources`() {
        assertEquals(IconSourceFormat.RASTER_DATA_URI, classifyIconSource("data:image/png;base64,AAAA"))
        assertEquals(IconSourceFormat.RASTER_DATA_URI, classifyIconSource("data:image/jpeg;base64,AAAA"))
        assertEquals(IconSourceFormat.SVG, classifyIconSource("data:image/svg+xml;base64,AAAA"))
        assertEquals(IconSourceFormat.REMOTE, classifyIconSource("https://example.test/a.png"))
        assertEquals(IconSourceFormat.REMOTE, classifyIconSource("http://example.test/a.svg"))
        assertEquals(IconSourceFormat.NONE, classifyIconSource(""))
        assertEquals(IconSourceFormat.NONE, classifyIconSource("   "))
        assertEquals(IconSourceFormat.UNSUPPORTED, classifyIconSource("/local/a.png"))
    }

    @Test
    fun `extracts the base64 body only from a raster data uri`() {
        assertEquals("AAAA", rasterDataUriBase64("data:image/png;base64,AAAA"))
        assertNull(rasterDataUriBase64("data:image/svg+xml;base64,AAAA"))
        assertNull(rasterDataUriBase64("https://example.test/a.png"))
        assertNull(rasterDataUriBase64("data:image/png;base64,"))
        assertNull(rasterDataUriBase64(""))
    }

    @Test
    fun `decodes only when the source changes so a stats tick is free`() {
        var calls = 0
        val cache = IconBitmapCache { _ -> calls++; null }

        cache.resolve("data:image/png;base64,AAAA")
        cache.resolve("data:image/png;base64,AAAA")

        assertEquals(1, calls)

        cache.resolve("data:image/png;base64,BBBB")

        assertEquals(2, calls)
    }

    @Test
    fun `an empty source reuses the cache without decoding`() {
        var calls = 0
        val cache = IconBitmapCache { _ -> calls++; null }

        cache.resolve("")
        cache.resolve("")

        assertEquals(1, calls)
    }
}
