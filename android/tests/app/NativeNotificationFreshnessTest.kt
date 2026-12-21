package com.follow.clashx

import com.follow.clashx.models.SetupParams
import com.follow.clashx.models.SharedState
import com.follow.clashx.service.models.NotificationParams
import com.follow.clashx.service.models.VpnOptions
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test

private const val FRESH_STARTED_AT = 1_700_000_000_000L

private class FreshnessHost : ServiceStateHost {
    override val scope: CoroutineScope = CoroutineScope(Job())
    override var runtime: ServiceRuntime? = ServiceRuntime(vpn = true, startedAtMillis = FRESH_STARTED_AT)
    override val homeDirPath: String = "/tmp/freshness"
    override val sdkInt: Int = 34

    var storedSharedState = SharedState()
    val notificationParams = mutableListOf<NotificationParams>()
    val persisted = mutableListOf<Pair<String?, String?>>()
    val nativeSubscriptions = mutableListOf<NativeSubscription>()

    override fun log(message: String) {}
    override fun showToast(message: String) {}
    override fun updateNotificationParams(params: NotificationParams) {
        notificationParams += params
    }

    override fun loadSharedState(): SharedState = storedSharedState
    override fun updateNativeSubscription(state: SharedState) {
        nativeSubscriptions += nativeSubscriptionOf(state)
    }

    override fun persistNotificationState(currentServer: String?, latency: String?) {
        persisted += currentServer to latency
    }

    override fun isVpnPermissionGranted(): Boolean = true
    override fun isLocalNetworkPermissionGranted(): Boolean = true
    override fun tile(): TileGateway? = null
    override fun app(): AppGateway? = null
    override fun notifyStopped() {}
    override fun notifyStopRequested() {}
    override suspend fun quickSetup(initParams: String, setupParams: String): Result<String> =
        Result.success("")

    override suspend fun startService(options: VpnOptions): Boolean = true
    override suspend fun stopService() {}
}

private fun freshnessState(
    nextAction: Boolean = false,
    currentServer: String = "VPN-Main · ⚡ Auto - node-a",
    pingServers: List<String> = listOf("node-a"),
    pingGroup: String = "Auto",
    latency: String = "⚡ 214 ms",
    pingFailedText: String = "Сбой",
    profileId: Long? = 7L,
    routeRevision: Long? = 10L,
    stateRevision: Long? = 100L,
) = SharedState(
    currentServer = currentServer,
    pingServers = pingServers,
    pingGroup = pingGroup,
    nextAction = nextAction,
    latency = latency,
    pingFailedText = pingFailedText,
    setupParams = SetupParams(testUrl = "https://example.test", selectedMap = emptyMap()),
    vpnOptions = VpnOptions(
        enable = true,
        port = 7890,
        ipv6 = false,
        dnsHijacking = false,
        accessControlProps = com.follow.clashx.service.models.AccessControlProps(
            enable = false,
            mode = com.follow.clashx.common.AccessControlMode.ACCEPT_SELECTED,
            acceptList = emptyList(),
            rejectList = emptyList(),
        ),
        allowBypass = false,
        systemProxy = true,
        bypassDomain = emptyList(),
        stack = "gvisor",
        routeAddress = emptyList(),
    ),
    profileId = profileId,
    routeRevision = routeRevision,
    stateRevision = stateRevision,
)

private fun scopeOf(generation: Long = 2, profile: Long? = 7, historyScope: String = "apply-2") =
    NativeCoreScope(generation, profile, historyScope)

private fun measureEvent(
    name: String,
    delay: Int,
    ok: Boolean = true,
    record: String = "https://example.test@$delay@1",
    scope: NativeCoreScope = scopeOf(),
) = NativeFreshnessEvent.Measure(scope, name, delay, ok, record)

private class FakeNativeCoreBridge : NativeCoreBridge {
    val listeners = mutableListOf<(ByteArray) -> Unit>()
    var bindCalls = 0
    var unbindCalls = 0
    val subscriptions = mutableListOf<NativeSubscription?>()

    override fun bind(listener: (ByteArray) -> Unit) {
        bindCalls++
        listeners += listener
    }

    override fun unbind() {
        unbindCalls++
    }

    override fun subscribe(subscription: NativeSubscription?) {
        subscriptions += subscription
    }
}

class NativeNotificationFreshnessTest {
    @Test
    fun resetCallbacksDoNotHoldBridgeMonitor() {
        val oldCore = NativeNotificationBridge.core
        try {
            NativeNotificationBridge.stopForMihomo()
            NativeNotificationBridge.core = FakeNativeCoreBridge()
            NativeNotificationBridge.installForMihomo {
                assertFalse("State callbacks must not invert the state-to-bridge lock order",
                    Thread.holdsLock(NativeNotificationBridge))
            }
            NativeNotificationBridge.stopForMihomo {
                assertFalse("Stop callbacks must not hold the bridge lock",
                    Thread.holdsLock(NativeNotificationBridge))
            }
        } finally {
            NativeNotificationBridge.stopForMihomo()
            NativeNotificationBridge.core = oldCore
        }
    }

    @Test
    fun queuedEventIsRejectedAfterListenerRestart() {
        val oldCore = NativeNotificationBridge.core
        val fake = FakeNativeCoreBridge()
        val queued = mutableListOf<() -> Unit>()
        var delivered = 0
        try {
            NativeNotificationBridge.stopForMihomo()
            NativeNotificationBridge.core = fake
            NativeNotificationBridge.dispatcher = { queued += it }
            NativeNotificationBridge.sink = { delivered++ }
            NativeNotificationBridge.installForMihomo()
            fake.listeners.last()("""{"generation":1,"events":[{"kind":"scope"}]}""".toByteArray())
            assertEquals(1, queued.size)
            NativeNotificationBridge.stopForMihomo()
            NativeNotificationBridge.installForMihomo()
            queued.single().invoke()
            assertEquals("Old queued events cannot enter a new run", 0, delivered)
        } finally {
            NativeNotificationBridge.stopForMihomo()
            NativeNotificationBridge.core = oldCore
        }
    }

    @Test
    fun nativeDisplayOwnershipDoesNotVetoNewVpnSettings() {
        val freshness = NativeNotificationFreshness()
        val original = freshnessState()
        freshness.mergeDartSharedState(SharedState(), original)
        val measured = freshness.recordNativeLatency(original, "⚡ 99 ms")
        val incoming = original.copy(
            stateRevision = 101L,
            vpnOptions = original.vpnOptions!!.copy(port = 7891),
            setupParams = original.setupParams!!.copy(testUrl = "https://other.example.test"),
        )
        val merged = freshness.mergeDartSharedState(measured, incoming)
        assertEquals("Native ownership applies to presentation, not core options", 7891, merged.vpnOptions!!.port)
        assertEquals("https://other.example.test", merged.setupParams!!.testUrl)
        assertEquals("⚡ 99 ms", merged.latency)
    }

    @After
    fun resetBridge() {
        NativeNotificationBridge.stopForMihomo()
        NativeNotificationBridge.sink = null
        NativeNotificationBridge.dispatcher = null
    }

    private fun machineWith(state: SharedState): Pair<ServiceStateMachine, FreshnessHost> {
        val host = FreshnessHost()
        host.storedSharedState = state
        val machine = ServiceStateMachine(host)
        machine.syncSharedState(state)
        host.notificationParams.clear()
        host.persisted.clear()
        return machine to host
    }

    @Test
    fun `a completed automatic measurement updates the notification while ui is absent`() {
        val (machine, host) = machineWith(freshnessState())

        machine.onNativeEvents(
            listOf(
                NativeFreshnessEvent.Scope(scopeOf()),
                measureEvent("node-a", 88, record = "https://example.test@88@1"),
            ),
        )

        val params = host.notificationParams.last()
        assertEquals("⚡ 88 ms", params.latency)
        assertEquals("", params.pingError)
        assertEquals("⚡ Auto - node-a", params.server)
        assertTrue(host.persisted.any { it.second == "⚡ 88 ms" })
    }

    @Test
    fun `the compact core payload parses into the native sink path`() {
        val payload = """
            {"generation":2,"profile":7,"scope":"apply-2","events":[
              {"kind":"scope"},
              {"kind":"route","picks":{"Auto":"node-a"}},
              {"kind":"measure","name":"node-a","delay":123,"ok":true,"record":"https://x@1"}
            ]}
        """.trimIndent().toByteArray()

        val events = NativeNotificationParser.parse(payload)

        assertNotNull(events)
        assertEquals(3, events!!.size)
        assertEquals(NativeFreshnessEvent.Scope::class, events[0]::class)
        assertEquals(mapOf("Auto" to "node-a"), (events[1] as NativeFreshnessEvent.Route).picks)
        val measured = events[2] as NativeFreshnessEvent.Measure
        assertEquals("node-a", measured.name)
        assertEquals(123, measured.delay)
        assertEquals("https://x@1", measured.recordId)

        val (machine, host) = machineWith(freshnessState())
        machine.onNativeEvents(events)
        assertEquals("⚡ 123 ms", host.notificationParams.last().latency)
    }

    @Test
    fun `the bridge delivers parsed events without a Flutter engine channel`() {
        val delivered = mutableListOf<NativeFreshnessEvent>()
        NativeNotificationBridge.dispatcher = { it() }
        NativeNotificationBridge.sink = { delivered += it }
        val payload = """
            {"generation":2,"profile":7,"scope":"apply-2","events":[
              {"kind":"measure","name":"node-a","delay":77,"ok":true,"record":"r"}
            ]}
        """.trimIndent().toByteArray()

        NativeNotificationBridge.onPayload(payload)

        assertEquals(1, delivered.size)
        assertEquals(77, (delivered.single() as NativeFreshnessEvent.Measure).delay)
        assertEquals(null, com.follow.clashx.plugins.ServicePlugin.appChannel)
    }

    @Test
    fun `stale generations and profiles cannot overwrite a newer native measurement`() {
        val (machine, host) = machineWith(freshnessState())
        machine.onNativeEvents(
            listOf(
                NativeFreshnessEvent.Scope(scopeOf(generation = 5, profile = 7, historyScope = "s5")),
                measureEvent("node-a", 70, record = "r5", scope = scopeOf(5, 7, "s5")),
            ),
        )
        assertEquals("⚡ 70 ms", host.notificationParams.last().latency)

        machine.onNativeEvents(
            listOf(measureEvent("node-a", 99, record = "r-old", scope = scopeOf(4, 7, "s4"))),
        )
        assertEquals("⚡ 70 ms", host.notificationParams.last().latency)

        machine.onNativeEvents(
            listOf(
                NativeFreshnessEvent.Scope(scopeOf(generation = 6, profile = 8, historyScope = "s6")),
            ),
        )
        assertEquals("", host.notificationParams.last().latency)

        machine.onNativeEvents(
            listOf(measureEvent("node-a", 55, record = "r-old2", scope = scopeOf(5, 7, "s5"))),
        )
        assertEquals("", host.notificationParams.last().latency)

        machine.onNativeEvents(
            listOf(measureEvent("node-a", 45, record = "r6", scope = scopeOf(6, 8, "s6"))),
        )
        assertEquals("⚡ 45 ms", host.notificationParams.last().latency)
    }

    @Test
    fun `a measurement for an old route leaf is rejected and a committed leaf updates the server line`() {
        val (machine, host) = machineWith(freshnessState())

        machine.onNativeEvents(listOf(measureEvent("node-b", 50, record = "rb")))
        assertTrue("an old-route reading must not rebuild the notification", host.notificationParams.isEmpty())

        machine.onNativeEvents(
            listOf(
                NativeFreshnessEvent.Route(scopeOf(), mapOf("Auto" to "node-b")),
            ),
        )
        val routeParams = host.notificationParams.last()
        assertEquals("⚡ Auto - node-b", routeParams.server)
        assertEquals("", routeParams.latency)
        assertTrue(host.persisted.any { it.first == "VPN-Main · ⚡ Auto - node-b" })

        machine.onNativeEvents(listOf(measureEvent("node-a", 40, record = "ra")))
        assertEquals("", host.notificationParams.last().latency)

        machine.onNativeEvents(listOf(measureEvent("node-b", 41, record = "rb2")))
        assertEquals("⚡ 41 ms", host.notificationParams.last().latency)
    }

    @Test
    fun `duplicate record ids are ignored while equal-valued new records advance internally without a rebuild`() {
        val (machine, host) = machineWith(freshnessState())

        machine.onNativeEvents(listOf(measureEvent("node-a", 100, record = "r1")))
        assertEquals("⚡ 100 ms", host.notificationParams.last().latency)
        val postsAfterFirst = host.notificationParams.size
        val persistedAfterFirst = host.persisted.size

        machine.onNativeEvents(listOf(measureEvent("node-a", 100, record = "r1")))
        assertEquals("a duplicate record must not persist or rebuild", persistedAfterFirst, host.persisted.size)
        assertEquals("a duplicate record must not rebuild", postsAfterFirst, host.notificationParams.size)

        machine.onNativeEvents(listOf(measureEvent("node-a", 100, record = "r2")))
        assertEquals("an equal-valued physical record is accepted internally", persistedAfterFirst + 1, host.persisted.size)
        assertEquals("an equal displayed value is not posted again", postsAfterFirst, host.notificationParams.size)
    }

    @Test
    fun `a failed or timed-out measurement shows the existing failure line instead of stale milliseconds`() {
        val (machine, host) = machineWith(freshnessState())

        machine.onNativeEvents(
            listOf(measureEvent("node-a", 0, ok = false, record = "fail-1")),
        )

        val failed = host.notificationParams.last()
        assertEquals("Сбой", failed.pingError)
        assertEquals("", failed.latency)

        machine.onNativeEvents(listOf(measureEvent("node-a", 66, record = "ok-2")))
        val recovered = host.notificationParams.last()
        assertEquals("", recovered.pingError)
        assertEquals("⚡ 66 ms", recovered.latency)
    }

    @Test
    fun `stale ui sync cannot overwrite newer native latency or route`() {
        val base = freshnessState()
        val (machine, host) = machineWith(base)
        machine.onNativeEvents(listOf(measureEvent("node-a", 88, record = "rn1")))
        assertEquals("⚡ 88 ms", host.notificationParams.last().latency)

        machine.syncSharedState(base)
        assertEquals("native latency survives an older Dart snapshot", "⚡ 88 ms", host.notificationParams.last().latency)

        machine.onNativeEvents(listOf(NativeFreshnessEvent.Route(scopeOf(), mapOf("Auto" to "node-b"))))
        assertEquals("⚡ Auto - node-b", host.notificationParams.last().server)
        assertEquals("", host.notificationParams.last().latency)

        machine.syncSharedState(base.copy(latency = "⚡ 150 ms"))
        assertEquals("native route survives an older Dart snapshot", "⚡ Auto - node-b", host.notificationParams.last().server)
        assertEquals("old milliseconds must not return after the route changed", "", host.notificationParams.last().latency)

        val fresh = base.copy(
            currentServer = "VPN-Main · ⚡ Auto - node-c",
            pingServers = listOf("node-c"),
            latency = "⚡ 300 ms",
            routeRevision = 11,
            stateRevision = 101,
        )
        machine.syncSharedState(fresh)
        assertEquals("a newer Dart route is accepted", "⚡ Auto - node-c", host.notificationParams.last().server)
        assertEquals("a newer Dart latency is accepted", "⚡ 300 ms", host.notificationParams.last().latency)
    }

    @Test
    fun `a committed simple portal node replaces the server name and clears the wrong-node ping`() {
        val base = freshnessState(
            nextAction = true,
            currentServer = "old-node",
            pingServers = emptyList(),
            pingGroup = "",
            latency = "⚡ 120 ms",
        )
        val (machine, host) = machineWith(base)

        machine.commitNativeRoute("new-node")

        val committed = host.notificationParams.last()
        assertEquals("", committed.filter)
        assertEquals("new-node", committed.server)
        assertEquals("", committed.latency)
        assertEquals("", committed.pingError)
        assertTrue(host.persisted.any { it.first == "new-node" })

        machine.syncSharedState(base)
        assertEquals("old Dart name must not overwrite the committed native node", "new-node", host.notificationParams.last().server)
        assertEquals("old-node ping must not return", "", host.notificationParams.last().latency)
    }

    @Test
    fun `a successful manual group result commits its leaf and its core echo is deduped by record id`() {
        val (machine, host) = machineWith(freshnessState())

        machine.beginPing()
        assertTrue(host.notificationParams.last().pingInFlight)

        machine.reportPingResult(
            ok = true,
            latency = 42,
            recordId = "https://example.test@42@1",
            leaf = "node-b",
        )
        val params = host.notificationParams.last()
        assertEquals("⚡ Auto - node-b", params.server)
        assertEquals("⚡ 42 ms", params.latency)
        assertEquals("", params.pingError)
        assertFalse(params.pingInFlight)
        val posts = host.notificationParams.size

        machine.onNativeEvents(
            listOf(measureEvent("node-b", 42, record = "https://example.test@42@1")),
        )
        assertEquals("the bridge echo must not rebuild the notification", posts, host.notificationParams.size)
    }

    @Test
    fun `the native subscription follows the selected group leaf and test url`() {
        val (machine, host) = machineWith(freshnessState())
        assertEquals(
            NativeSubscription("Auto", "node-a", "https://example.test"),
            host.nativeSubscriptions.last(),
        )

        machine.onNativeEvents(
            listOf(NativeFreshnessEvent.Route(scopeOf(), mapOf("Auto" to "node-b"))),
        )
        assertEquals(
            NativeSubscription("Auto", "node-b", "https://example.test"),
            host.nativeSubscriptions.last(),
        )
    }

    @Test
    fun `a new generation with the same profile clears dedupe and ping`() {
        val (machine, host) = machineWith(freshnessState())
        val firstScope = scopeOf(generation = 2, profile = 7, historyScope = "apply-same")
        machine.onNativeEvents(
            listOf(
                NativeFreshnessEvent.Scope(firstScope),
                measureEvent("node-a", 100, record = "r1", scope = firstScope),
            ),
        )
        assertEquals("⚡ 100 ms", host.notificationParams.last().latency)

        val nextScope = scopeOf(generation = 3, profile = 7, historyScope = "apply-same")
        machine.onNativeEvents(listOf(NativeFreshnessEvent.Scope(nextScope)))
        assertEquals("a new run must clear the old ping", "", host.notificationParams.last().latency)

        machine.onNativeEvents(
            listOf(measureEvent("node-a", 100, record = "r1", scope = nextScope)),
        )
        assertEquals("the new scope must clear the dedupe cache", "⚡ 100 ms", host.notificationParams.last().latency)
    }

    @Test
    fun `an old manual ping result cannot repoint the notification after a route change`() {
        val (machine, host) = machineWith(freshnessState())
        assertTrue(machine.beginPing())
        machine.onNativeEvents(listOf(NativeFreshnessEvent.Route(scopeOf(), mapOf("Auto" to "node-b"))))
        assertEquals("⚡ Auto - node-b", host.notificationParams.last().server)

        machine.reportPingResult(
            ok = true,
            latency = 42,
            recordId = "old-ping-record",
            leaf = "node-a",
        )

        assertEquals("an old ping must not repoint to the previous leaf", "⚡ Auto - node-b", host.notificationParams.last().server)
        assertEquals("an old ping must not write milliseconds for another route", "", host.notificationParams.last().latency)
    }

    @Test
    fun `an old dart snapshot and a legitimate same-name ui route are told apart by revision`() {
        val base = freshnessState()
        val (machine, host) = machineWith(base)
        machine.onNativeEvents(listOf(NativeFreshnessEvent.Route(scopeOf(), mapOf("Auto" to "node-b"))))
        assertEquals("⚡ Auto - node-b", host.notificationParams.last().server)

        machine.syncSharedState(base.copy(latency = "⚡ 150 ms", stateRevision = 101))
        assertEquals("the old dart route must not return", "⚡ Auto - node-b", host.notificationParams.last().server)
        assertEquals("the old dart ping must not return", "", host.notificationParams.last().latency)

        val legitimate = base.copy(
            currentServer = "VPN-Main · ⚡ Auto - node-a",
            pingServers = listOf("node-a"),
            latency = "⚡ 40 ms",
            routeRevision = 11,
            stateRevision = 102,
        )
        machine.syncSharedState(legitimate)
        assertEquals("a new explicit ui selection of the same server name must be accepted", "⚡ Auto - node-a", host.notificationParams.last().server)
        assertEquals("the legitimate selection carries its own fresh ping", "⚡ 40 ms", host.notificationParams.last().latency)
    }

    @Test
    fun `malformed native payload fields never escape the event bridge`() {
        val delivered = mutableListOf<List<NativeFreshnessEvent>>()
        NativeNotificationBridge.dispatcher = { it() }
        NativeNotificationBridge.sink = { delivered += it }
        val mixed = """
            {"generation":2,"profile":7,"scope":"apply-2","events":[
              {"kind":"route","picks":"not-an-object"},
              {"kind":"measure","name":["not-a-string"]},
              {"kind":"measure","name":"node-a","delay":"oops","ok":true,"record":"r"},
              {"kind":"measure","name":123,"delay":10,"ok":true,"record":"r"}
            ]}
        """.trimIndent().toByteArray()

        NativeNotificationBridge.onPayload(mixed)

        val events = delivered.flatten()
        assertTrue("malformed fields must not crash the bridge", events.isEmpty() || events.all { it is NativeFreshnessEvent.Measure })

        NativeNotificationBridge.onPayload("""{"generation":"not-a-number","events":[{"kind":"scope"}]}""".toByteArray())
        NativeNotificationBridge.onPayload("""{"generation":3,"events":"not-an-array"}""".toByteArray())
        NativeNotificationBridge.onPayload("""{"generation":3,"events":[{"kind":"measure","name":"node-a","delay":5,"ok":true,"record":null}]}""".toByteArray())
        assertTrue(delivered.flatten().none { it is NativeFreshnessEvent.Route })
    }

    @Test
    fun `preparation callbacks are accepted only while the native listener owns the run`() {
        val host = FreshnessHost()
        host.runtime = null
        host.storedSharedState = freshnessState()
        val machine = ServiceStateMachine(host)
        machine.syncSharedState(host.storedSharedState)
        host.notificationParams.clear()

        machine.onNativeEvents(listOf(measureEvent("node-a", 88, record = "ignored")))
        assertTrue("a callback with no owned listener must be ignored", host.notificationParams.isEmpty())

        machine.onNativeListenerState(active = true)
        machine.onNativeEvents(listOf(measureEvent("node-a", 88, record = "prepared")))
        assertEquals("⚡ 88 ms", host.notificationParams.last().latency)

        machine.onNativeListenerState(active = false)
        val posts = host.notificationParams.size
        machine.onNativeEvents(listOf(measureEvent("node-a", 99, record = "stopped")))
        assertEquals("a callback after the listener stopped must be ignored", posts, host.notificationParams.size)
        assertEquals("⚡ 88 ms", host.notificationParams.last().latency)
    }

    @Test
    fun `a mihomo run installs once and stop detaches without loading core when never installed`() {
        val previousCore = NativeNotificationBridge.core
        val fake = FakeNativeCoreBridge()
        NativeNotificationBridge.core = fake
        try {
            NativeNotificationBridge.stopForMihomo()
            NativeNotificationBridge.stopForMihomo()
            assertTrue("stop on an uninstalled bridge must not touch the core", fake.listeners.isEmpty())
            assertEquals(0, fake.unbindCalls)
            assertEquals(0, fake.subscriptions.size)

            var resets = 0
            NativeNotificationBridge.installForMihomo("prepare") { resets++ }
            NativeNotificationBridge.installForMihomo("start") { resets++ }
            assertEquals("prepare and start belong to one run", 1, fake.bindCalls)
            assertEquals(1, resets)
            assertTrue(NativeNotificationBridge.isInstalled)

            NativeNotificationBridge.stopForMihomo("stopped") { resets++ }
            assertFalse(NativeNotificationBridge.isInstalled)
            assertEquals(1, fake.unbindCalls)
            assertEquals(2, resets)
            NativeNotificationBridge.stopForMihomo("stopped-again")
            assertEquals("a stopped run never unbinds twice", 1, fake.unbindCalls)
        } finally {
            NativeNotificationBridge.stopForMihomo()
            NativeNotificationBridge.core = previousCore
        }
    }

    @Test
    fun `callbacks from a replaced run are rejected and the stored subscription follows a new run`() {
        val previousCore = NativeNotificationBridge.core
        val fake = FakeNativeCoreBridge()
        NativeNotificationBridge.core = fake
        val delivered = mutableListOf<NativeFreshnessEvent>()
        NativeNotificationBridge.dispatcher = { it() }
        NativeNotificationBridge.sink = { delivered += it }
        val payload = """{"generation":2,"profile":7,"scope":"s","events":[{"kind":"measure","name":"node-a","delay":55,"ok":true,"record":"r"}]}"""
            .toByteArray()
        try {
            NativeNotificationBridge.stopForMihomo()
            NativeNotificationBridge.updateSubscription(NativeSubscription("Auto", "node-a", "https://test/204"))
            assertTrue("a stopped bridge stores the subscription without touching the core", fake.subscriptions.isEmpty())

            NativeNotificationBridge.installForMihomo()
            assertEquals(NativeSubscription("Auto", "node-a", "https://test/204"), fake.subscriptions.last())
            val oldCallback = fake.listeners.last()
            NativeNotificationBridge.stopForMihomo()
            NativeNotificationBridge.installForMihomo()
            val freshCallback = fake.listeners.last()

            oldCallback(payload)
            assertTrue("an old run's callback must be dropped", delivered.isEmpty())
            freshCallback(payload)
            assertEquals(1, delivered.size)
            assertEquals(55, (delivered.single() as NativeFreshnessEvent.Measure).delay)
        } finally {
            NativeNotificationBridge.stopForMihomo()
            NativeNotificationBridge.core = previousCore
        }
    }

    @Test
    fun `a new run reset clears dedupe and rejects an old manual ping`() {
        val (machine, host) = machineWith(freshnessState())
        machine.onNativeEvents(
            listOf(
                NativeFreshnessEvent.Scope(scopeOf(generation = 2, profile = 7, historyScope = "apply-2")),
                measureEvent("node-a", 77, record = "same-record"),
            ),
        )
        assertEquals("⚡ 77 ms", host.notificationParams.last().latency)
        assertTrue(machine.beginPing())

        machine.resetNativeFreshness()
        machine.reportPingResult(ok = true, latency = 91, recordId = "old-run", leaf = "node-a")
        assertEquals("an old run's ping must not write a number", "⚡ 77 ms", host.notificationParams.last().latency)

        machine.onNativeEvents(
            listOf(
                NativeFreshnessEvent.Scope(scopeOf(generation = 2, profile = 7, historyScope = "apply-2")),
                measureEvent("node-a", 77, record = "same-record"),
            ),
        )
        assertEquals("the run reset must clear the record dedupe", "⚡ 77 ms", host.notificationParams.last().latency)
    }

    @Test
    fun `a first dart snapshot arriving after a native route cannot overwrite it`() {
        val legacyBase = freshnessState(
            profileId = null,
            routeRevision = null,
            stateRevision = null,
        )
        val (machine, host) = machineWith(legacyBase)
        machine.onNativeEvents(listOf(NativeFreshnessEvent.Route(scopeOf(), mapOf("Auto" to "node-b"))))
        assertEquals("⚡ Auto - node-b", host.notificationParams.last().server)

        machine.syncSharedState(freshnessState())
        assertEquals("an unproven first versioned dart snapshot must not replace the native route", "⚡ Auto - node-b", host.notificationParams.last().server)
        assertEquals("", host.notificationParams.last().latency)

        machine.syncSharedState(
            freshnessState(
                currentServer = "VPN-Main · ⚡ Auto - node-c",
                pingServers = listOf("node-c"),
                latency = "⚡ 44 ms",
                routeRevision = 11,
                stateRevision = 101,
            ),
        )
        assertEquals("a later explicit UI selection is still ordered after the rejected snapshot", "⚡ Auto - node-c", host.notificationParams.last().server)
        assertEquals("⚡ 44 ms", host.notificationParams.last().latency)
    }

    @Test
    fun `a new profile with the same server name is accepted by explicit profile identity`() {
        val base = freshnessState()
        val (machine, host) = machineWith(base)
        machine.onNativeEvents(listOf(NativeFreshnessEvent.Route(scopeOf(), mapOf("Auto" to "node-b"))))
        assertEquals("⚡ Auto - node-b", host.notificationParams.last().server)

        machine.syncSharedState(
            base.copy(
                latency = "⚡ 150 ms",
                stateRevision = 101,
            ),
        )
        assertEquals("the old profile snapshot must not overwrite", "⚡ Auto - node-b", host.notificationParams.last().server)

        machine.syncSharedState(
            base.copy(
                latency = "⚡ 33 ms",
                profileId = 8,
                routeRevision = 11,
                stateRevision = 102,
            ),
        )
        assertEquals("a new profile with the same server name is accepted", "⚡ Auto - node-a", host.notificationParams.last().server)
        assertEquals("⚡ 33 ms", host.notificationParams.last().latency)
    }

    @Test
    fun `a successful manual ping after a route switch uses the captured new run identity`() {
        val (machine, host) = machineWith(freshnessState())
        assertTrue(machine.beginPing())
        machine.onNativeEvents(listOf(NativeFreshnessEvent.Route(scopeOf(), mapOf("Auto" to "node-b"))))
        machine.reportPingResult(ok = true, latency = 42, recordId = "old", leaf = "node-a")
        assertEquals("⚡ Auto - node-b", host.notificationParams.last().server)
        assertEquals("", host.notificationParams.last().latency)

        assertTrue(machine.beginPing())
        machine.reportPingResult(ok = true, latency = 61, recordId = "new", leaf = "node-b")
        assertEquals("⚡ Auto - node-b", host.notificationParams.last().server)
        assertEquals("⚡ 61 ms", host.notificationParams.last().latency)
    }

    @Test
    fun `timed out manual results use the existing failure semantics`() {
        val (machine, host) = machineWith(freshnessState(latency = "⚡ 214 ms"))

        machine.reportPingResult(ok = true, latency = -1)

        assertEquals("Сбой", host.notificationParams.last().pingError)
        assertEquals("", host.notificationParams.last().latency)
        assertFalse(host.notificationParams.last().pingError.isEmpty())
    }
}
