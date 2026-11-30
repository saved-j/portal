package com.follow.clashx

import com.follow.clashx.models.SharedState
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The shade draws a generic filter icon when the selected filter has no flag of its own, and
 * keeps the flag (in the server line) when it does. This pins the `showFilterIcon` mapping so
 * a flagless filter can never fall back to showing its first letter.
 */
class NotificationFilterIconTest {
    @Test
    fun `a flagless selected filter requests the generic filter icon`() {
        val params = ServiceStateMachine.notificationParams(
            SharedState(showFilterIcon = true),
        )

        assertTrue(params.showFilterIcon)
    }

    @Test
    fun `a flagged filter keeps its flag and requests no generic icon`() {
        val params = ServiceStateMachine.notificationParams(
            SharedState(showFilterIcon = false),
        )

        assertFalse(params.showFilterIcon)
    }
}
