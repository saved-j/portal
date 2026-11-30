package com.follow.clashx

import com.follow.clashx.models.SharedState
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The shade's single button slot is mode-specific: the simple portal cycles the xray node
 * (NEXT_SERVER), the network mode always tests (PING). The action identity must come from the
 * mode Dart wrote into `nextAction`, never from whether a ping target happens to be present —
 * a network filter with no resolvable leaf still tests, it must not silently cycle the portal.
 */
class NotificationPingActionTest {
    @Test
    fun `the simple portal asks for the next-server action`() {
        val params = ServiceStateMachine.notificationParams(
            SharedState(nextAction = true, pingServers = emptyList()),
        )

        assertTrue(params.nextAction)
    }

    @Test
    fun `the network mode asks to test even with no ping target`() {
        val params = ServiceStateMachine.notificationParams(
            SharedState(nextAction = false, pingServers = emptyList()),
        )

        assertFalse(params.nextAction)
    }

    @Test
    fun `the action defaults to test, never to next-server`() {
        val params = ServiceStateMachine.notificationParams(SharedState())

        assertFalse(params.nextAction)
    }
}
