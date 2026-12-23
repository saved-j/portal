package com.follow.clashx

import com.follow.clashx.plugins.ServicePlugin
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * A completed manual ping — app bolt or shade lightning — leaves one completion
 * stamp per core. The stamp is what the auto-ping countdown continues from,
 * including after a headless notification ping with no Flutter engine attached.
 */
class AutoPingManualClockTest {
    private val previousStore = AutoPingManualClock.store

    @After
    fun reset() {
        AutoPingManualClock.store = previousStore
        ServicePlugin.appChannel = null
    }

    private fun memoryStore(): MutableMap<String, Long> {
        val values = mutableMapOf<String, Long>()
        AutoPingManualClock.store = object : AutoPingManualClock.Store {
            override fun put(owner: String, atMillis: Long) {
                values[owner] = atMillis
            }

            override fun get(owner: String): Long? = values[owner]
        }
        return values
    }

    @Test
    fun `a headless notification completion is stored per core`() {
        val values = memoryStore()
        ServicePlugin.appChannel = null

        ServiceBroadcastReceiver.notePingCompleted("Xray", atMillis = 1_234L)

        assertEquals(1_234L, AutoPingManualClock.at("Xray"))
        assertNull("Mihomo keeps its own countdown", AutoPingManualClock.at("Mihomo"))
        assertEquals(1_234L, values["Xray"])
    }

    @Test
    fun `each core keeps its own latest completion and blank owners are ignored`() {
        memoryStore()

        ServiceBroadcastReceiver.notePingCompleted("Xray", atMillis = 1_000L)
        ServiceBroadcastReceiver.notePingCompleted("Mihomo", atMillis = 2_000L)
        ServiceBroadcastReceiver.notePingCompleted("Xray", atMillis = 3_000L)
        ServiceBroadcastReceiver.notePingCompleted(null, atMillis = 4_000L)
        ServiceBroadcastReceiver.notePingCompleted("", atMillis = 5_000L)

        assertEquals(3_000L, AutoPingManualClock.at("Xray"))
        assertEquals(2_000L, AutoPingManualClock.at("Mihomo"))
    }
}
