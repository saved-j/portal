package com.follow.clashx

import com.follow.clashx.models.SharedState
import kotlinx.coroutines.test.runTest
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The shade's group Test must issue exactly one native call (forceNativeUrlTest)
 * and read the settled leaf's delay + record-id straight from that single result —
 * never a follow-up asyncTestDelay dial. This pins the corrected seam at the RPC
 * call count, which the 124 ServiceStateMachine tests do not cover.
 */
class PortalRuntimeCoordinatorGroupTest {
    @After
    fun reset() {
        PortalRuntimeCoordinator.loadState = { AndroidServiceStateHost.loadSharedState() }
        PortalRuntimeCoordinator.invoke = { data, callback ->
            ServiceController.invokeMethod(data, callback)
        }
    }

    @Test
    fun `the group test issues one forceNativeUrlTest call and carries its record`() = runTest {
        val calls = mutableListOf<String>()
        PortalRuntimeCoordinator.loadState = {
            SharedState(pingGroup = "Auto", pingServers = emptyList())
        }
        PortalRuntimeCoordinator.invoke = { data, callback ->
            calls += data
            callback(
                """{"result":{"measured":true,"repicked":true,"from":"node-a","to":"node-b","leaf":"node-b","delay":42,"record-id":"https://x@123"}}"""
                    .toByteArray(),
            )
            Result.success(Unit)
        }

        val outcome = PortalRuntimeCoordinator.ping()

        assertEquals(1, calls.size)
        assertTrue("the one call must be forceNativeUrlTest", calls[0].contains("\"forceNativeUrlTest\""))
        assertFalse("no follow-up asyncTestDelay dial", calls[0].contains("asyncTestDelay"))
        assertTrue(outcome.ok)
        assertEquals(42, outcome.latency)
        assertEquals("https://x@123", outcome.recordId)
        assertEquals("node-b", outcome.settledLeaf)
    }

    @Test
    fun `a single-server route issues one asyncTestDelay call and carries its value`() = runTest {
        val calls = mutableListOf<String>()
        PortalRuntimeCoordinator.loadState = {
            SharedState(pingGroup = "", pingServers = listOf("node-b"))
        }
        PortalRuntimeCoordinator.invoke = { data, callback ->
            calls += data
            callback("""{"result":{"value":828,"record-id":"https://x@456"}}""".toByteArray())
            Result.success(Unit)
        }

        val outcome = PortalRuntimeCoordinator.ping()

        assertEquals(1, calls.size)
        assertTrue("single-server must use asyncTestDelay", calls[0].contains("asyncTestDelay"))
        assertTrue(outcome.ok)
        assertEquals(828, outcome.latency)
        assertEquals("https://x@456", outcome.recordId)
    }

    @Test
    fun `the scoped group result prefers the core leaf field over to and from`() = runTest {
        PortalRuntimeCoordinator.loadState = {
            SharedState(pingGroup = "Auto", pingServers = emptyList())
        }
        PortalRuntimeCoordinator.invoke = { _, callback ->
            callback(
                """{"result":{"measured":true,"repicked":true,"from":"from-node","to":"to-node","leaf":"leaf-node","delay":42,"record-id":"https://x@123"}}"""
                    .toByteArray(),
            )
            Result.success(Unit)
        }

        val outcome = PortalRuntimeCoordinator.ping()

        assertTrue(outcome.ok)
        assertEquals("leaf-node", outcome.settledLeaf)
    }

    @Test
    fun `a failed next-server cycle commits neither the native name nor the Dart pick`() {
        val native = mutableListOf<String>()
        val dart = mutableListOf<String>()

        PortalRuntimeCoordinator.finishNextServerCommit(
            PortalOutcome(ok = false, reason = "refused"),
            "node-b",
            commitNative = { native += it },
            notifyDart = { dart += it },
        )
        assertTrue(native.isEmpty())
        assertTrue(dart.isEmpty())

        PortalRuntimeCoordinator.finishNextServerCommit(
            PortalOutcome(ok = true),
            "node-b",
            commitNative = { native += it },
            notifyDart = { dart += it },
        )
        assertEquals(listOf("node-b"), native)
        assertEquals(listOf("node-b"), dart)
    }
}
