package com.follow.clashx

import com.follow.clashx.models.SharedState
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Test

/**
 * Both modes use PING. The legacy shared-state mode bit must never select NEXT_SERVER.
 */
class NotificationPingActionTest {
    @Test
    fun `the simple portal asks for ping instead of next-server`() {
        val params = ServiceStateMachine.notificationParams(
            SharedState(nextAction = true, pingText = "Next server", pingServers = emptyList()),
        )

        assertFalse(params.nextAction)
        assertEquals("⚡", params.pingText)
    }

    @Test
    fun `the network mode asks to test even with no ping target`() {
        val params = ServiceStateMachine.notificationParams(
            SharedState(nextAction = false, pingText = "Test", pingServers = emptyList()),
        )

        assertFalse(params.nextAction)
        assertEquals("Test", params.pingText)
    }

    @Test
    fun `the action defaults to test, never to next-server`() {
        val params = ServiceStateMachine.notificationParams(SharedState())

        assertFalse(params.nextAction)
    }
}
