package com.follow.clashx.service

import com.follow.clashx.service.models.NotificationParams
import com.follow.clashx.service.modules.NotificationRefreshEvent
import com.follow.clashx.service.modules.NotificationRefreshGate
import com.follow.clashx.service.modules.NotificationUpdateKind
import com.follow.clashx.service.modules.notificationUpdateKind
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

@OptIn(ExperimentalCoroutinesApi::class)
class NotificationRefreshGateTest {
    @Test
    fun `network counters alone never re-enter startForeground`() {
        val first = NotificationParams(filter = "group", server = "A", stats = "1 KB")
        assertEquals(NotificationUpdateKind.CONTENT, notificationUpdateKind(first, first.copy(stats = "2 KB")))
        assertEquals(NotificationUpdateKind.FULL, notificationUpdateKind(first, first.copy(showStopAction = false)))
    }

    @Test
    fun `keyguard recovery reposts once per wake not once per duplicate broadcast`() {
        val initial = NotificationParams(stats = "1 KB")
        val gate = NotificationRefreshGate(initial, interactive = false)
        assertNull(gate.onScreenChanged(true))
        assertEquals(initial, gate.onUnlock())
        assertNull(gate.onUnlock())
        assertNull(gate.onScreenChanged(false))
        assertNull(gate.onScreenChanged(true))
        assertEquals(initial, gate.onUnlock())
    }

    @Test
    fun `streaming cannot starve the trailing post or replay it after screen off or stop`() = runTest {
        val first = NotificationParams(stats = "0 B", startedAtMillis = 123L)
        val gate = NotificationRefreshGate(first, interactive = true) { testScheduler.currentTime }
        val events = MutableSharedFlow<NotificationRefreshEvent>()
        val posts = mutableListOf<NotificationParams>()
        var current = first
        val collector = backgroundScope.launch {
            events.collectLatest { event ->
                gate.refresh(event) { current }?.let(posts::add)
            }
        }
        runCurrent()
        suspend fun update(params: NotificationParams) {
            current = params
            events.emit(NotificationRefreshEvent.Params)
            runCurrent()
        }
        for (i in 1..9) {
            advanceTimeBy(1_000)
            update(first.copy(stats = "$i KB"))
        }
        assertEquals(0, posts.size)
        advanceTimeBy(1_000)
        runCurrent()
        assertEquals(listOf(current), posts)
        update(first.copy(stats = "10 KB"))
        val test = current.copy(pingInFlight = true)
        update(test)
        assertEquals(test, posts.last())
        update(test.copy(stats = "11 KB"))
        events.emit(NotificationRefreshEvent.Screen(false))
        advanceTimeBy(60_000)
        assertEquals(2, posts.size)
        events.emit(NotificationRefreshEvent.Screen(true))
        runCurrent()
        assertEquals(current, posts.last())
        update(current.copy(stats = "12 KB"))
        collector.cancel()
        advanceTimeBy(60_000)
        assertEquals(3, posts.size)
    }

    @Test
    fun `actions bypass the deadline and include the latest burst counters`() {
        val first = NotificationParams(stats = "0 B", startedAtMillis = 123L)
        val gate = NotificationRefreshGate(first, interactive = true)
        val burst = (1..6).map { first.copy(stats = "$it KB") }
        assertEquals(emptyList<NotificationParams>(), burst.mapNotNull(gate::onParams))
        val test = burst.last().copy(pingInFlight = true)
        assertEquals(test, gate.onParams(test))
        assertNull(gate.onParams(test))
    }

    @Test
    fun `traffic never wakes the dark screen and Stop is not batched with traffic`() {
        val first = NotificationParams(stats = "0 B", startedAtMillis = 123L)
        val gate = NotificationRefreshGate(first, interactive = false)
        val burst = (1..6).map { first.copy(stats = "$it KB") }
        assertEquals(emptyList<NotificationParams>(), burst.mapNotNull(gate::onParams))
        val action = burst.last().copy(showStopAction = false)
        assertEquals(first.copy(showStopAction = false), gate.onParams(action))
        assertEquals(action, gate.onScreenChanged(true))
        assertNull(gate.onParams(action))
        assertNull(gate.onScreenChanged(false))
        val stopped = first.copy(startedAtMillis = 0L)
        assertEquals(stopped, gate.onParams(stopped))
        assertNull(gate.onScreenChanged(true))
    }

    @Test
    fun `off screen latency changes coalesce and screen on posts only the newest measurement`() {
        val first = NotificationParams(server = "route A", latency = "10 ms")
        val gate = NotificationRefreshGate(first, interactive = false)
        var measurements = 0
        fun measured(value: String): NotificationParams {
            measurements++
            return first.copy(latency = value)
        }

        assertNull(gate.onParams(measured("20 ms")))
        assertNull(gate.onParams(measured("30 ms")))
        assertEquals(first.copy(latency = "30 ms"), gate.onScreenChanged(true))
        assertNull(gate.onParams(first.copy(latency = "30 ms")))
        assertNull(gate.onScreenChanged(true))
        assertEquals(2, measurements) // The screen transition never requests another measurement.
    }

    @Test
    fun `interactive measurement posts immediately`() {
        val first = NotificationParams(latency = "10 ms")
        val gate = NotificationRefreshGate(first, interactive = true)
        assertEquals(first.copy(latency = "20 ms"), gate.onParams(first.copy(latency = "20 ms")))
    }

    @Test
    fun `status and actions post off screen without leaking a deferred latency`() {
        val first = NotificationParams(server = "route A", latency = "10 ms", showPing = true)
        val gate = NotificationRefreshGate(first, interactive = false)
        assertNull(gate.onParams(first.copy(latency = "20 ms")))
        assertEquals(
            first.copy(pingInFlight = true),
            gate.onParams(first.copy(latency = "20 ms", pingInFlight = true)),
        )
        assertEquals(first.copy(latency = "20 ms", pingInFlight = true), gate.onScreenChanged(true))
    }

    @Test
    fun `route changes post off screen and never replay the old route`() {
        val first = NotificationParams(server = "route A", latency = "10 ms")
        val gate = NotificationRefreshGate(first, interactive = false)
        assertNull(gate.onParams(first.copy(latency = "20 ms")))
        val next = first.copy(server = "route B", latency = "")
        assertEquals(next, gate.onParams(next))
        assertNull(gate.onScreenChanged(true))
    }

    @Test
    fun `screen on reads the newest already measured value even before params collection`() {
        val first = NotificationParams(latency = "10 ms")
        val gate = NotificationRefreshGate(first, interactive = false)
        val newest = first.copy(latency = "30 ms")
        assertEquals(newest, gate.onScreenChanged(true, newest))
        assertNull(gate.onParams(newest))
    }

    @Test
    fun `error-only updates are deferred until interaction`() {
        val first = NotificationParams(latency = "10 ms")
        val gate = NotificationRefreshGate(first, interactive = false)
        val failed = first.copy(latency = "", pingError = "Timeout")
        assertNull(gate.onParams(failed))
        assertEquals(failed, gate.onScreenChanged(true))
    }

    @Test
    fun `simple portal route and latency use a content-only update`() {
        val first = NotificationParams(server = "node-a", latency = "10 ms", showPing = true)
        assertEquals(NotificationUpdateKind.CONTENT, notificationUpdateKind(first, first.copy(server = "node-b", latency = "20 ms")))
        assertEquals(NotificationUpdateKind.CONTENT, notificationUpdateKind(first, first.copy(latency = "20 ms")))
        assertEquals(NotificationUpdateKind.CONTENT, notificationUpdateKind(first, first.copy(pingInFlight = true)))
        assertEquals(NotificationUpdateKind.FULL, notificationUpdateKind(first, first.copy(pingError = "failed")))
        assertEquals(NotificationUpdateKind.FULL, notificationUpdateKind(first, first.copy(filter = "group")))
        val network = first.copy(filter = "group")
        assertEquals(NotificationUpdateKind.FULL, notificationUpdateKind(network, network.copy(server = "node-b", stats = "↓ 2KB")))
    }

    @Test
    fun `simple portal server change with traffic keeps the content-only update`() {
        val first = NotificationParams(server = "node-a", latency = "10 ms", stats = "↓ 1KB")
        val next = first.copy(server = "node-b", latency = "", stats = "↓ 2KB")
        assertEquals(NotificationUpdateKind.CONTENT, notificationUpdateKind(first, next))
        assertEquals(NotificationUpdateKind.CONTENT, notificationUpdateKind(first, first.copy(stats = "↓ 2KB")))
    }

    @Test
    fun `simple portal server change clears old Test error without a full rebuild`() {
        val first = NotificationParams(server = "node-a", pingError = "failed")
        assertEquals(NotificationUpdateKind.CONTENT, notificationUpdateKind(first, first.copy(server = "node-b", pingError = "")))
    }

    @Test
    fun `unlock reposts the latest even without a new measurement`() {
        val first = NotificationParams(latency = "10 ms")
        val gate = NotificationRefreshGate(first, interactive = false)
        assertNull(gate.onParams(first.copy(latency = "20 ms")))
        assertEquals(first.copy(latency = "20 ms"), gate.onUnlock())
        assertNull(gate.onScreenChanged(true))
    }
}
