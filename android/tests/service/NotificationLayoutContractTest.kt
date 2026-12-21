package com.follow.clashx.service

import java.io.File
import javax.xml.parsers.DocumentBuilderFactory
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test
import org.w3c.dom.Document
import org.w3c.dom.Element

/**
 * The layout contract behind the two-line shade. Both RemoteViews cap every route line and
 * ellipsize it, so a 2x or 3x font scale can never turn the filter/route pair into an
 * overflowing third row: the filter keeps its own row, the server keeps its own row, and the
 * profile-title slot is gone from both layouts. Pixel geometry itself is checked on a device
 * (docs/notification-big-font-check.md); these assertions are what a headless Gradle run can
 * prove here.
 */
class NotificationLayoutContractTest {
    private val android = "http://schemas.android.com/apk/res/android"

    @Test
    fun `the expanded view has a filter row above a server row`() {
        val doc = layout("notification_portal.xml")

        assertEquals("vertical", root(doc).getAttributeNS(android, "orientation"))

        val filter = view(doc, "notif_filter")!!
        val server = view(doc, "notif_server")!!
        assertNotEquals(parent(filter), parent(server))
        assertTrue(rowIndex(parent(filter)!!) < rowIndex(parent(server)!!))
    }

    @Test
    fun `the expanded filter line is capped at one line and the route at two`() {
        val doc = layout("notification_portal.xml")

        assertCappedLine(doc, "notif_filter", maxLines = "1")
        assertCappedLine(doc, "notif_server", maxLines = "2")
    }

    @Test
    fun `the expanded view keeps the filter icon beside the filter line`() {
        val doc = layout("notification_portal.xml")

        val icon = view(doc, "notif_filter_icon")
        assertNotNull(icon)
        assertEquals("ImageView", icon!!.tagName)
        assertEquals("center_vertical", icon.getAttributeNS(android, "layout_gravity"))
        val filter = view(doc, "notif_filter")!!
        assertSame(parent(filter), parent(icon))
    }

    @Test
    fun `the expanded view has no profile-title slot`() {
        val doc = layout("notification_portal.xml")

        assertNull(view(doc, "notif_title"))
    }

    @Test
    fun `the expanded stats line is a native chronometer`() {
        val doc = layout("notification_portal.xml")

        val stats = view(doc, "notif_stats")
        assertNotNull(stats)
        assertEquals("Chronometer", stats!!.tagName)
        assertEquals("1", stats.getAttributeNS(android, "maxLines"))
        assertEquals("end", stats.getAttributeNS(android, "ellipsize"))
        assertTrue(stats.getAttributeNS(android, "textAppearance").isNotEmpty())
    }

    @Test
    fun `the traffic line never squeezes the filter line`() {
        val doc = layout("notification_portal.xml")

        val filter = view(doc, "notif_filter")!!
        val info = view(doc, "notif_info")!!
        assertNotEquals(parent(filter), parent(info))
    }

    @Test
    fun `the expanded actions stay Stop on the left and Test on the right`() {
        val doc = layout("notification_portal.xml")

        assertEquals("true", view(doc, "notif_stop")!!.getAttributeNS(android, "layout_alignParentLeft"))
        assertEquals("true", view(doc, "notif_ping")!!.getAttributeNS(android, "layout_alignParentRight"))
    }

    @Test
    fun `the expanded view carries a circular progress beside the Test button`() {
        val doc = layout("notification_portal.xml")

        val progress = view(doc, "notif_ping_progress")
        assertNotNull(progress)
        assertEquals("ProgressBar", progress!!.tagName)
        val ping = view(doc, "notif_ping")!!
        assertSame(parent(ping), parent(progress))
    }

    @Test
    fun `the collapsed view has a filter row above a single server row`() {
        val doc = layout("notification_portal_compact.xml")

        assertEquals("vertical", root(doc).getAttributeNS(android, "orientation"))
        val filter = view(doc, "notif_compact_filter")!!
        val server = view(doc, "notif_compact_server")!!
        val filterRow = parent(filter)!!
        // The filter row and the server line are separate direct rows of the compact card.
        assertSame(root(doc), parent(filterRow))
        assertSame(root(doc), parent(server))
        assertTrue(rowIndex(filterRow) < rowIndex(server))
    }

    @Test
    fun `the collapsed view caps both lines and carries the filter icon`() {
        val doc = layout("notification_portal_compact.xml")

        assertCappedLine(doc, "notif_compact_filter", maxLines = "1")
        assertCappedLine(doc, "notif_compact_server", maxLines = "1")
        val icon = view(doc, "notif_compact_filter_icon")
        assertNotNull(icon)
        assertEquals("center_vertical", icon!!.getAttributeNS(android, "layout_gravity"))
        val filter = view(doc, "notif_compact_filter")!!
        assertSame(parent(filter), parent(icon))
    }

    @Test
    fun `the collapsed view has no profile-title slot`() {
        val doc = layout("notification_portal_compact.xml")

        assertNull(view(doc, "notif_title"))
        assertNull(view(doc, "notif_compact_title"))
    }

    /** Every route line scales with the system font and ellipsizes at its cap. */
    @Test
    fun `every route line scales with the font and ellipsizes at its cap`() {
        for (name in listOf("notification_portal.xml", "notification_portal_compact.xml")) {
            val doc = layout(name)
            for (id in listOf("notif_filter", "notif_server", "notif_compact_filter", "notif_compact_server")) {
                val view = view(doc, id) ?: continue
                assertEquals("end", view.getAttributeNS(android, "ellipsize"))
                assertTrue(view.getAttributeNS(android, "textAppearance").isNotEmpty())
                assertTrue(view.getAttributeNS(android, "maxLines").toInt() in 1..2)
            }
        }
    }

    private fun assertCappedLine(doc: Document, id: String, maxLines: String) {
        val view = view(doc, id)
        assertNotNull(view)
        assertEquals(maxLines, view!!.getAttributeNS(android, "maxLines"))
        assertEquals("end", view.getAttributeNS(android, "ellipsize"))
    }

    private fun layout(name: String): Document {
        val file = generateSequence(File("").absoluteFile) { it.parentFile }
            .map { File(it, "android/service/src/main/res/layout/$name") }
            .firstOrNull { it.isFile }
            ?: error("layout $name not found from ${File("").absolutePath}")
        return DocumentBuilderFactory.newInstance()
            .apply { isNamespaceAware = true }
            .newDocumentBuilder()
            .parse(file)
    }

    private fun root(doc: Document): Element = doc.documentElement

    private fun view(doc: Document, id: String): Element? {
        val nodes = doc.getElementsByTagName("*")
        for (i in 0 until nodes.length) {
            val element = nodes.item(i) as? Element ?: continue
            if (element.getAttributeNS(android, "id") == "@+id/$id") return element
        }
        return null
    }

    private fun parent(element: Element): Element? = element.parentNode as? Element

    private fun rowIndex(row: Element): Int {
        val children = row.parentNode.childNodes
        for (i in 0 until children.length) {
            if (children.item(i) === row) return i
        }
        return -1
    }
}
