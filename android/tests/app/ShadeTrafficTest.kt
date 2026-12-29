package com.follow.clashx

import com.follow.clashx.service.models.NotificationParams
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Test

@OptIn(ExperimentalCoroutinesApi::class)
class ShadeTrafficTest {
    @Test
    fun `dark tile start waits for wake and closing the screen cancels an outstanding sample`() = runTest {
        val interactive = MutableStateFlow(false)
        val params = MutableStateFlow(NotificationParams(server = "A"))
        var starts = 0
        var finishes = 0
        backgroundScope.launch {
            collectShadeTraffic(interactive, params) {
                starts++
                kotlinx.coroutines.delay(500)
                finishes++
            }
        }
        advanceTimeBy(60_000)
        assertEquals(0, starts)
        interactive.value = true
        runCurrent()
        assertEquals(1, starts)
        interactive.value = false
        advanceTimeBy(60_000)
        assertEquals(0, finishes)
        interactive.value = true
        advanceTimeBy(1_000)
        assertEquals(2, starts)
        assertEquals(1, finishes)
    }

    @Test
    fun `headless Home has no periodic reads or stats echo and wake takes one snapshot`() = runTest {
        val interactive = MutableStateFlow(true)
        val params = MutableStateFlow(NotificationParams(server = "A"))
        var reads = 0
        val collector = backgroundScope.launch {
            collectShadeTraffic(interactive, params) { reads++ }
        }
        runCurrent()
        assertEquals(1, reads)
        params.value = params.value.copy(stats = "1 KB")
        advanceTimeBy(720_000L)
        assertEquals(1, reads)
        interactive.value = false
        runCurrent()
        params.value = params.value.copy(server = "B")
        advanceTimeBy(720_000L)
        assertEquals(1, reads)
        interactive.value = true
        runCurrent()
        assertEquals(2, reads)
        params.value = params.value.copy(pingInFlight = true)
        runCurrent()
        params.value = params.value.copy(pingInFlight = false, latency = "20 ms")
        runCurrent()
        assertEquals(3, reads)
        collector.cancel()
        params.value = params.value.copy(server = "C")
        runCurrent()
        assertEquals(3, reads)
    }
}
