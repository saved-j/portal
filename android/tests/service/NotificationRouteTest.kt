package com.follow.clashx.service

import com.follow.clashx.service.models.NotificationRoute
import com.follow.clashx.service.models.NotificationRouteLines
import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * The shade gets two readable lines — FILTER, then SERVER — because at accessibility font
 * scales one line holding the profile, the filter and the route overflowed. The producer still
 * posts the single line it always did ("filter · route"), so the split is pinned here: the
 * filter never carries the route, the route never carries the filter, and only the first
 * separator splits (a route may itself contain " · ").
 */
class NotificationRouteTest {
    @Test
    fun `a network line splits into the filter and the route`() {
        val lines = NotificationRoute.split(
            "VPN-Main · ⚡ Auto - Южная Корея",
            isSimplePortal = false,
        )

        assertEquals(
            NotificationRouteLines(filter = "VPN-Main", server = "⚡ Auto - Южная Корея"),
            lines,
        )
    }

    @Test
    fun `a flagged filter keeps its flag on the filter line`() {
        val lines = NotificationRoute.split(
            "🇰🇷 VPN-Main · ⚡ Auto - Южная Корея",
            isSimplePortal = false,
        )

        assertEquals("🇰🇷 VPN-Main", lines.filter)
        assertEquals("⚡ Auto - Южная Корея", lines.server)
    }

    @Test
    fun `only the first separator splits, so the route keeps its own middots`() {
        val lines = NotificationRoute.split(
            "VPN-Main · ⚡ Auto - A · B",
            isSimplePortal = false,
        )

        assertEquals("VPN-Main", lines.filter)
        assertEquals("⚡ Auto - A · B", lines.server)
    }

    @Test
    fun `a filter with no route still names the filter on its own line`() {
        val lines = NotificationRoute.split("VPN-Main", isSimplePortal = false)

        assertEquals("VPN-Main", lines.filter)
        assertEquals("", lines.server)
    }

    @Test
    fun `the simple portal has no filter line`() {
        val lines = NotificationRoute.split(
            "⚡ Auto - Южная Корея",
            isSimplePortal = true,
        )

        assertEquals("", lines.filter)
        assertEquals("⚡ Auto - Южная Корея", lines.server)
    }

    @Test
    fun `the simple portal keeps a route that contains the separator whole`() {
        val lines = NotificationRoute.split("Node · edge", isSimplePortal = true)

        assertEquals("", lines.filter)
        assertEquals("Node · edge", lines.server)
    }

    @Test
    fun `an empty filter leaves the route on the server line`() {
        val lines = NotificationRoute.split(" · ⚡ Auto - Южная Корея", isSimplePortal = false)

        assertEquals("", lines.filter)
        assertEquals("⚡ Auto - Южная Корея", lines.server)
    }

    @Test
    fun `empty input yields two empty lines`() {
        val lines = NotificationRoute.split("", isSimplePortal = false)

        assertEquals(NotificationRouteLines(filter = "", server = ""), lines)
    }
}
