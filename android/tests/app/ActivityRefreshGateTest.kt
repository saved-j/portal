package com.follow.clashx

import org.junit.Assert.assertEquals
import org.junit.Test

class ActivityRefreshGateTest {
    @Test
    fun `tilt and fast display need a resumed focused interactive window`() {
        val transitions = mutableListOf<Boolean>()
        val gate = ActivityRefreshGate { transitions.add(it) }
        gate.update(resumed = true, focused = false, interactive = true)
        gate.update(resumed = true, focused = true, interactive = false)
        assertEquals(emptyList<Boolean>(), transitions)
        gate.update(true, true, true)
        gate.update(true, true, true)
        gate.update(true, false, true) // shade covering the still-resumed Activity
        gate.update(true, true, true)
        gate.update(true, true, false) // screen off before onPause
        gate.update(false, true, false)
        gate.update(false, true, true) // screen on behind Home
        gate.update(true, true, true)
        gate.update(false, true, true)
        assertEquals(listOf(true, false, true, false, true, false), transitions)
    }
}
