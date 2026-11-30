package com.follow.clashx

import com.follow.clashx.models.SharedState
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The notification's two lines are FILTER and SERVER. The profile name is gone: on a phone with
 * an accessibility font scale it took the whole first line and pushed the route into one
 * unreadable row. These tests pin the mapping from the shared state to the two lines, for both
 * portals, and prove no profile name survives anywhere in the notification payload.
 */
class NotificationTwoLineTest {
    @Test
    fun `a network filter and its route land on their own lines`() {
        val params = ServiceStateMachine.notificationParams(
            SharedState(
                currentProfileName = "домик + VPN-Main",
                currentServer = "VPN-Main · ⚡ Auto - Южная Корея",
            ),
        )

        assertEquals("VPN-Main", params.filter)
        assertEquals("⚡ Auto - Южная Корея", params.server)
    }

    @Test
    fun `the profile name never reaches the notification payload`() {
        val params = ServiceStateMachine.notificationParams(
            SharedState(
                currentProfileName = "домик + VPN-Main",
                currentServer = "VPN-Main · ⚡ Auto - Южная Корея",
            ),
        )

        assertFalse(params.filter.contains("домик"))
        assertFalse(params.server.contains("домик"))
        assertFalse(params.toString().contains("домик"))
    }

    @Test
    fun `the simple portal puts its xray node on the server line`() {
        val params = ServiceStateMachine.notificationParams(
            SharedState(
                currentProfileName = "домик + VPN-Main",
                nextAction = true,
                currentServer = "⚡ Auto - Южная Корея",
            ),
        )

        assertTrue(params.filter.isEmpty())
        assertEquals("⚡ Auto - Южная Корея", params.server)
    }

    @Test
    fun `a flagged filter keeps its flag on the filter line`() {
        val params = ServiceStateMachine.notificationParams(
            SharedState(
                currentServer = "🇰🇷 VPN-Main · ⚡ Auto - Южная Корея",
                showFilterIcon = false,
            ),
        )

        assertEquals("🇰🇷 VPN-Main", params.filter)
        assertEquals("⚡ Auto - Южная Корея", params.server)
    }

    @Test
    fun `a flagless filter line is the filter name and the icon request survives`() {
        val params = ServiceStateMachine.notificationParams(
            SharedState(
                currentServer = "VPN-Main · ⚡ Auto - Южная Корея",
                showFilterIcon = true,
            ),
        )

        assertEquals("VPN-Main", params.filter)
        assertTrue(params.showFilterIcon)
    }
}
