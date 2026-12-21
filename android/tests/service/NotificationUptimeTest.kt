package com.follow.clashx.service

import com.follow.clashx.service.modules.notificationStatsDisplay
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The shade's elapsed time is an Android Chronometer: the service's wall-clock start time is
 * translated into the monotonic elapsedRealtime base Chronometer counts from, and a stopped run
 * carries no running timer. This is the mapping that keeps the notification's uptime alive
 * while Dart is in the background without any per-second RemoteViews rebuild.
 */
class NotificationUptimeTest {
    @Test
    fun `a running notification formats traffic with the chronometer placeholder`() {
        val display = notificationStatsDisplay(
            stats = "↓ 1 MB · ↑ 2 MB",
            startedAtMillis = 1_000_000L,
            wallNowMillis = 1_060_000L,
            elapsedNowMillis = 500_000L,
        )

        assertEquals("↓ 1 MB · ↑ 2 MB · ⏱ %s", display.format)
        assertEquals(440_000L, display.base)
        assertTrue(display.started)
    }

    @Test
    fun `a stopped notification keeps traffic only and stops the timer`() {
        val display = notificationStatsDisplay(
            stats = "↓ 1 MB · ↑ 2 MB",
            startedAtMillis = 0L,
            wallNowMillis = 1_060_000L,
            elapsedNowMillis = 500_000L,
        )

        assertEquals("↓ 1 MB · ↑ 2 MB", display.format)
        assertFalse(display.started)
    }

    @Test
    fun `a running notification without traffic still shows uptime`() {
        val display = notificationStatsDisplay(
            stats = "",
            startedAtMillis = 1_000_000L,
            wallNowMillis = 1_060_000L,
            elapsedNowMillis = 500_000L,
        )

        assertEquals("⏱ %s", display.format)
        assertTrue(display.started)
    }

    @Test
    fun `a cold start after upgrade does not duplicate persisted legacy uptime`() {
        val display = notificationStatsDisplay(
            stats = "↓ 1 MB · ↑ 2 MB · ⏱ 12м 5с",
            startedAtMillis = 1_000_000L,
            wallNowMillis = 1_060_000L,
            elapsedNowMillis = 500_000L,
        )

        assertEquals("↓ 1 MB · ↑ 2 MB · ⏱ %s", display.format)
        assertTrue(display.started)
    }

    @Test
    fun `a start in the future clamps to the current elapsedRealtime base`() {
        val display = notificationStatsDisplay(
            stats = "↓ 0 B · ↑ 0 B",
            startedAtMillis = 1_100_000L,
            wallNowMillis = 1_000_000L,
            elapsedNowMillis = 500_000L,
        )

        assertEquals("↓ 0 B · ↑ 0 B · ⏱ %s", display.format)
        assertEquals(500_000L, display.base)
        assertTrue(display.started)
    }
}
