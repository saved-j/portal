package com.follow.clashx

import com.follow.clashx.common.GlobalState
import com.follow.clashx.common.PortalOwner
import com.follow.clashx.common.PortalRuntime
import com.follow.clashx.common.PortalRuntimeState
import com.follow.clashx.common.RunIntentArbiter
import com.follow.clashx.models.SharedState
import com.follow.clashx.service.models.NotificationParams
import com.follow.clashx.service.models.NotificationRoute
import com.follow.clashx.service.models.VpnOptions
import com.google.gson.Gson
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.async
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import java.util.Locale
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicLong
import kotlin.coroutines.resume

enum class RunState {
    STARTED,
    STARTING,
    STOPPING,
    STOPPED,
}

internal typealias RunRequest = RunIntentArbiter.Token

internal const val MISSING_CONFIG_MESSAGE = "No configuration found."
internal const val INVALID_CONFIG_MESSAGE = "Invalid configuration."
internal const val VPN_PERMISSION_MESSAGE = "VPN permission required."
internal const val START_FAILED_MESSAGE = "Failed to start service."
internal const val PING_FAILED_MESSAGE = "Test failed"

private enum class StartOutcome {
    STARTED,
    FAILED,
    SUPERSEDED,
}

/**
 * Callers request a transition; the newest request always wins. No step assigns [runState]:
 * [publish] derives it from the latest intent, the transition in flight and what the host really
 * runs, so no path can leave it claiming a service that is not there.
 */
internal class ServiceStateMachine(private val host: ServiceStateHost) {
    private val transitionLock = Mutex()
    private val startPreparationLock = Mutex()
    private val mutableRunState = MutableStateFlow(RunState.STOPPED)
    private val arbiter = RunIntentArbiter()
    private val restartsRequested = AtomicLong()
    private var restartsServed = 0L

    @Volatile
    private var sharedState = SharedState()

    private val freshness = NativeNotificationFreshness()

    private var pendingPingIdentity: NativePingIdentity? = null
    private var pingResultInvalidated = false
    private var pingToken = 0L
    private var deferredPing = false

    @Volatile
    private var nativeListenerActive = false

    @Volatile
    private var lastNotificationParams: NotificationParams? = null

    private var xrayStatsEpoch = 0L
    private var xrayStats: String? = null

    private var lastUp = 0L
    private var lastDown = 0L

    /** The UI and a headless snapshot may return out of order. Counters are cumulative per TUN. */
    @Synchronized
    fun reportXrayTraffic(generation: Long, fdEpoch: Long, up: Long, down: Long) {
        val current = PortalRuntimeState.current()
        if (current !is PortalRuntime.Active || current.owner != PortalOwner.Xray ||
            current.generation != generation || current.fdEpoch != fdEpoch ||
            up < 0 || down < 0) return
        val sameTunnel = xrayStatsEpoch == fdEpoch && xrayStats != null
        if (sameTunnel && (up < lastUp || down < lastDown || (up == lastUp && down == lastDown))) return
        lastUp = up
        lastDown = down
        val stats = "↓ ${trafficText(down)} · ↑ ${trafficText(up)}"
        if (sameTunnel && xrayStats == stats) return
        xrayStatsEpoch = fdEpoch
        xrayStats = stats
        publishNotification()
    }

    private fun trafficText(bytes: Long): String {
        val units = arrayOf("B", "KB", "MB", "GB", "TB")
        var size = bytes.toDouble()
        var index = 0
        while (size >= 1024 && index < units.lastIndex) {
            size /= 1024
            index++
        }
        val value = String.format(Locale.US, "%.1f", size).trimEnd('0').trimEnd('.')
        return "$value${units[index]}"
    }

    /// The failure line the notification shows after a failed Test; empty while none is pending.
    @Volatile
    private var pingError = ""

    /// Whether a shade Test is awaiting its native answer: it guards the spinner and the
    /// repeated taps, and [reportPingResult] clears it on success, error and timeout alike.
    private val pingInFlight = AtomicBoolean(false)

    @Volatile
    private var pendingVpnPreparation: (() -> Unit)? = null

    // A stop cancels only a consent it can see, so a start checks and asks under the same lock.
    private val vpnPreparationLock = Any()

    @Volatile
    private var transition: RunState? = null

    // Commands mint requests under it, so none checked against a handed-off start loses a stop.
    private val commandLock = Any()

    // Starts handed to Flutter and not answered yet; a stopped one refuses the command it returns as.
    private val flutterStarts = mutableListOf<RunRequest>()

    private val mutableVpnDemanded = MutableStateFlow(false)

    val runState = mutableRunState.asStateFlow()

    val vpnDemandedBySystem = mutableVpnDemanded.asStateFlow()

    val isRunRequested: Boolean
        get() = arbiter.isRunningRequested

    suspend fun handleToggleAction() {
        if (isRunRequested) {
            handleStopAction()
        } else {
            handleStartAction()
        }
    }

    suspend fun awaitRunTime(): Long = transitionLock.withLock {
        host.runtime?.startedAtMillis?.takeIf { isRunRequested } ?: 0L
    }

    fun captureRequestToken(): RunRequest = arbiter.current()

    /**
     * Settles the state after the bound service was lost. [token] is the request that was current
     * when the loss was observed, so a start that raced ahead of this callback keeps its intent.
     */
    suspend fun handleServiceLost(token: RunRequest) {
        val dropped = transitionLock.withLock {
            if (host.runtime != null) {
                return@withLock false
            }
            arbiter.resetToStopped(token).also { publish() }
        }
        if (dropped) {
            host.notifyStopped()
        }
    }

    suspend fun handleStartAction() {
        if (isRunRequested) {
            return
        }
        val tile = host.tile()
        if (tile != null) {
            val request = synchronized(commandLock) {
                createRequest(running = true).also { flutterStarts += it }
            }
            tile.handleStart { settleFlutterStart(request) }
            return
        }
        startFromPreferences()
    }

    suspend fun handleStopAction() {
        if (!isRunRequested) {
            // An excluded SSID stops the service while Flutter's run goes on; a stop still ends it.
            host.notifyStopRequested()
            return
        }
        host.showToast(sharedState.stopTip)
        val request = synchronized(commandLock) { createStopRequest() }
        stop(request)
        host.notifyStopped()
    }

    suspend fun handleVpnStartRequested() {
        mutableVpnDemanded.value = true
        when {
            !isRunRequested -> handleStartAction()
            host.runtime?.vpn == false -> requestStart().await()
        }
    }

    /** A revoke cancels the VPN Always-on asked for even before it is up; a proxy run stays. */
    suspend fun handleVpnRevokeAction() {
        when {
            host.runtime?.vpn == true -> handleStopAction()
            !mutableVpnDemanded.compareAndSet(expect = true, update = false) -> Unit
            host.runtime == null -> handleStopAction()
            else -> {
                val request = synchronized(commandLock) { createRequest(running = true) }
                abandonVpnPreparation()
                launchStart(request).await()
            }
        }
    }

    fun dropFlutterStart() {
        synchronized(commandLock) { flutterStarts.toList() }.forEach(::settleFlutterStart)
    }

    fun requestStart(): Deferred<Boolean> {
        val request = synchronized(commandLock) {
            val handedOff = takeFlutterStart()
            when {
                handedOff != null && !arbiter.isLatestRequest(handedOff) ->
                    return refuseStoppedStart()
                handedOff != null && isCurrent(handedOff) -> handedOff
                isStartedAs(sharedState.vpnOptions) -> return CompletableDeferred(true)
                else -> createRequest(running = true)
            }
        }
        val outcome = launchStart(request)
        return host.scope.async { outcome.await() == StartOutcome.STARTED }
    }

    fun requestStop(): Deferred<Boolean> {
        val request = synchronized(commandLock) {
            flutterStarts.clear()
            createStopRequest()
        }
        return host.scope.async { stop(request) }
    }

    // An owed restart outlives its request, so a start that overtakes it cannot adopt the old run.
    fun requestRestart(): Deferred<Boolean> {
        val request = synchronized(commandLock) {
            val handedOff = takeFlutterStart()
            if (handedOff != null && !arbiter.isLatestRequest(handedOff)) {
                return refuseStoppedStart()
            }
            restartsRequested.incrementAndGet()
            createRequest(running = true)
        }
        val outcome = launchStart(request)
        return host.scope.async { outcome.await() == StartOutcome.STARTED }
    }

    @Synchronized
    fun syncSharedState(state: SharedState) {
        sharedState = freshness.mergeDartSharedState(sharedState, state)
        applySharedState()
    }

    /// Applies one compact batch from the core's native measurement bridge. It is
    /// independent of Flutter: stale generations/profiles and old-route readings
    /// are rejected here, a new physical record advances the internal identity even
    /// when its value matches the displayed one, and one batch rebuilds the
    /// notification at most once.
    @Synchronized
    fun onNativeEvents(events: List<NativeFreshnessEvent>) {
        if (events.isEmpty()) return
        if (host.runtime == null && !isRunRequested && !nativeListenerActive) return
        var notificationChanged = false
        var persistServer: String? = null
        var persistLatency: String? = null
        val failureText = host.loadSharedState().pingFailedText.ifBlank { PING_FAILED_MESSAGE }
        for (event in events) {
            val decision = freshness.acceptScope(event.scope)
            if (!decision.accepted) continue
            if (decision.clearPing) {
                sharedState = freshness.clearForScopeChange(sharedState)
                pingError = ""
                persistLatency = ""
                notificationChanged = true
            }
            when (event) {
                is NativeFreshnessEvent.Scope -> Unit
                is NativeFreshnessEvent.Route -> {
                    val updated = freshness.applyRoutePicks(sharedState, event.picks) ?: continue
                    sharedState = updated
                    pingError = ""
                    persistServer = updated.currentServer
                    persistLatency = updated.latency
                    notificationChanged = true
                }

                is NativeFreshnessEvent.Measure -> {
                    val outcome = freshness.applyMeasurement(sharedState, event, failureText)
                    if (!outcome.accepted) continue
                    sharedState = outcome.state
                    outcome.errorText?.let { pingError = it }
                    outcome.persistedLatency?.let { persistLatency = it }
                    notificationChanged = true
                }
            }
        }
        if (!notificationChanged) return
        if (persistServer != null || persistLatency != null) {
            host.persistNotificationState(currentServer = persistServer, latency = persistLatency)
        }
        applySharedState()
    }

    /// Records the simple portal's committed native node after a successful
    /// best-after-ping selection: the notification names what the child really runs and
    /// the previous node's milliseconds are cleared instead of shown as fresh.
    @Synchronized
    fun commitNativeRoute(selectedName: String) {
        if (selectedName.isBlank()) return
        if (host.runtime == null && !isRunRequested) return
        val updated = freshness.commitServer(sharedState, selectedName)
        if (updated == sharedState && updated.latency.isEmpty()) return
        sharedState = updated
        pingError = ""
        host.persistNotificationState(currentServer = updated.currentServer, latency = "")
        applySharedState()
    }

    /// Marks the compact native listener as owned by a live Mihomo preparation/run.
    /// Preparation can publish its first scope/route before the service runtime exists;
    /// when the listener is removed the flag turns off and direct callbacks are ignored.
    @Synchronized
    fun onNativeListenerState(active: Boolean) {
        nativeListenerActive = active
        resetNativeFreshness()
    }

    /// Resets the bridge's run/scope caches when the Mihomo service listener is
    /// installed, stopped, failed, or replaced by Xray. Old in-flight callbacks
    /// and pings carry the previous run generation and are rejected.
    @Synchronized
    fun resetNativeFreshness() {
        if (pendingPingIdentity != null || pingInFlight.get()) {
            pingResultInvalidated = true
        }
        freshness.resetForRun()
        pendingPingIdentity = null
        pingInFlight.set(false)
        deferredPing = false
        pingError = ""
        applySharedState()
    }

    /// Surfaces a failed shade Test without ever cycling the portal: a failure reads the
    /// localized line Dart carried (or a safe generic, never a raw RPC reason that may embed a
    /// test URL or secret) and re-posts the notification; a success clears the pending line and
    /// writes the measured number back so the shade shows the same latest result the dashboard's
    /// three-slot trail holds. The completion must match the run/scope/route identity captured
    /// when the ping started, so an old result cannot repoint the notification after a switch.
    @Synchronized
    fun reportPingResult(
        ok: Boolean,
        latency: Int? = null,
        recordId: String? = null,
        leaf: String? = null,
        deferred: Boolean = false,
    ) {
        if (pendingPingIdentity == null && pingResultInvalidated) {
            pingResultInvalidated = false
            pingInFlight.set(false)
            applySharedState()
            return
        }
        val identity = pendingPingIdentity ?: freshness.pingIdentity()
        val targetLeaf = leaf?.trim().orEmpty()
        val currentLeaf = selectedLeafOf(sharedState)
        if (deferred && ok && latency == null) {
            // Handoff is not completion. Keep the spinner/fence until Flutter's
            // sweep ends; only retire the previous reading while it measures.
            if (freshness.isPingCompletionCurrent(identity, targetLeaf, currentLeaf)) {
                deferredPing = true
                pingError = ""
                sharedState = freshness.clearPendingReading(sharedState)
                host.persistNotificationState(latency = "")
                applySharedState()
            }
            return
        }
        pendingPingIdentity = null
        pingInFlight.set(false)
        deferredPing = false
        if (!freshness.isPingCompletionCurrent(identity, targetLeaf, currentLeaf)) {
            applySharedState()
            return
        }
        val failed = !ok || (latency != null && latency <= 0)
        if (failed) {
            pingError = host.loadSharedState().pingFailedText.ifBlank { PING_FAILED_MESSAGE }
            sharedState = freshness.recordNativeFailure(sharedState)
            host.persistNotificationState(latency = "")
        } else {
            pingError = ""
        }
        // A successful native measurement carries its number; a timeout (<= 0) or a
        // failure surfaces the existing failure line and clears the stale number, never
        // leaving old milliseconds looking like a fresh reading.
        if (!failed && latency != null && latency > 0) {
            val beforeServer = sharedState.currentServer
            if (targetLeaf.isNotEmpty() && targetLeaf != currentLeaf) {
                sharedState = freshness.commitServer(sharedState, targetLeaf)
            }
            val line = "⚡ $latency ms"
            sharedState = freshness.recordNativeLatency(sharedState, line)
            freshness.markRecordSeen(recordId)
            host.persistNotificationState(
                currentServer = if (sharedState.currentServer != beforeServer) sharedState.currentServer else null,
                latency = line,
            )
        }
        applySharedState()
    }

    /// Starts a shade Test if none is already in flight: claims the fence, posts the spinner
    /// and answers whether the caller owns the request. A repeat tap is refused here — before
    /// any native RPC — so only one Test can be pending at a time.
    @Synchronized
    fun beginPing(): Boolean {
        if (!pingInFlight.compareAndSet(false, true)) {
            return false
        }
        pingResultInvalidated = false
        pingToken++
        deferredPing = false
        pendingPingIdentity = freshness.pingIdentity()
        applySharedState()
        return true
    }

    @Synchronized
    fun currentPingToken(): Long = pingToken

    /** App sweep completion only retires the spinner, not its fresh reading or failure line. */
    @Synchronized
    fun finishDeferredPing(token: Long) {
        if (token != pingToken || !deferredPing || !pingInFlight.get() || pendingPingIdentity == null) return
        pendingPingIdentity = null
        pingInFlight.set(false)
        deferredPing = false
        applySharedState()
    }

    /** Cancel a handed-off Test if its Flutter engine disappears without a terminal report. */
    @Synchronized
    fun cancelDeferredPing() {
        if (!deferredPing) return
        pendingPingIdentity = null
        pingInFlight.set(false)
        deferredPing = false
        applySharedState()
    }

    /**
     * A fresh Xray reading from the shared measurement session — the app's own
     * sweep or the native chunked shade run — lands here while the Test is in
     * flight. The notification shows the same number the dashboard's trail
     * holds for the named node, and a previous failed Test's line is cleared
     * by the same write. This is progress, not completion: the in-flight fence
     * stays up until [reportPingResult] finishes the run.
     *
     * The report travels on the app's channel, queued before a mode switch
     * can be processed: when it lands the tunnel's owner may already be
     * Mihomo. A number queued for the Xray sweep must never repoint or
     * overwrite the other core's notification, so only a report arriving
     * while the record still names Xray as the owner is accepted.
     */
    @Synchronized
    fun reportXrayProgress(latency: Int, leaf: String) {
        if (host.runtime == null && !isRunRequested) return
        if (PortalRuntimeState.current().owner != PortalOwner.Xray) return
        if (latency <= 0) return
        val targetLeaf = leaf.trim()
        val beforeServer = sharedState.currentServer
        if (targetLeaf.isNotEmpty() && targetLeaf != selectedLeafOf(sharedState)) {
            sharedState = freshness.commitServer(sharedState, targetLeaf)
        }
        val line = "⚡ $latency ms"
        sharedState = freshness.recordNativeLatency(sharedState, line)
        pingError = ""
        host.persistNotificationState(
            currentServer = if (sharedState.currentServer != beforeServer) {
                sharedState.currentServer
            } else {
                null
            },
            latency = line,
        )
        applySharedState()
    }

    private fun takeFlutterStart(): RunRequest? {
        val live = flutterStarts.firstOrNull(arbiter::isLatestRequest)
        if (live == null) {
            return flutterStarts.removeFirstOrNull()
        }
        flutterStarts.clear()
        return live
    }

    // Flutter answers a handed-off start once done with it; one it never sent back was declined.
    private fun settleFlutterStart(request: RunRequest) {
        val declined = synchronized(commandLock) { flutterStarts.remove(request) }
        if (declined) {
            host.scope.launch { abandon(request) }
        }
    }

    private fun refuseStoppedStart(): Deferred<Boolean> = host.scope.async {
        reconcileStopped()
        host.notifyStopped()
        false
    }

    private fun createStopRequest(): RunRequest {
        mutableVpnDemanded.value = false
        return createRequest(running = false)
    }

    // No new request for a settled run: one refused at a prompt would take the service down.
    private fun isStartedAs(options: VpnOptions?): Boolean =
        runState.value == RunState.STARTED && host.runtime?.vpn == options?.let(::demanded)?.enable

    private fun demanded(options: VpnOptions): VpnOptions =
        if (mutableVpnDemanded.value && !options.enable) options.copy(enable = true) else options

    // The intent is claimed before the Core is set up, so a second action that lands meanwhile
    // toggles this start off instead of racing a second setup against it.
    private suspend fun startFromPreferences() {
        val request = createRequest(running = true)
        sharedState = freshness.mergeDartSharedState(sharedState, host.loadSharedState())
        if (sharedState.setupParams == null || sharedState.vpnOptions == null) {
            host.showToast(MISSING_CONFIG_MESSAGE)
            abandon(request)
            return
        }
        if (!setupCore()) {
            abandon(request)
        } else if (launchStart(request).await() == StartOutcome.FAILED) {
            host.showToast(START_FAILED_MESSAGE)
        }
    }

    private fun launchStart(request: RunRequest): Deferred<StartOutcome> {
        val result = CompletableDeferred<StartOutcome>()
        val launch: (Boolean) -> Unit = { permitted ->
            host.scope.launch {
                result.complete(if (permitted) start(request) else abandon(request))
            }
        }
        val app = host.app()
        if (app != null) {
            app.requestNotificationPermission { permitted -> launch(permitted) }
        } else {
            launch(true)
        }
        return result
    }

    @Synchronized
    private fun applySharedState() {
        host.updateNativeSubscription(sharedState)
        publishNotification()
    }

    // Called under the machine lock. A traffic sample never changes the native subscription.
    private fun publishNotification() {
        val runtime = PortalRuntimeState.current()
        val nativeStats = if (runtime is PortalRuntime.Active && runtime.owner == PortalOwner.Xray &&
            xrayStatsEpoch == runtime.fdEpoch) xrayStats else null
        val params = notificationParams(
            sharedState,
            pingError,
            pingInFlight.get(),
            startedAtMillis = host.runtime?.startedAtMillis
                ?.takeIf { isRunRequested } ?: 0L,
        ).let { if (nativeStats != null) it.copy(stats = nativeStats) else it }
        if (params == lastNotificationParams) return
        lastNotificationParams = params
        host.updateNotificationParams(params)
    }

    /// Whether this machine already holds options, from the app's own push or an earlier load.
    ///
    /// A start that came from Dart has them fresh in memory; reading the file over them would
    /// replace a mode that just changed with the one that was on disk a moment ago, and the
    /// service would then establish the other core's tunnel.
    val hasSharedState: Boolean get() = sharedState.vpnOptions != null

    /// Points the tunnel at the core that is about to carry it.
    ///
    /// The options here are the last push, and a switch between the two portals starts the
    /// service from the coordinator without a push of its own. If those options still name the
    /// other core as the reader, the service establishes that core's tunnel — and the engine
    /// start is then refused as a mismatch ("the service published a child tunnel while the
    /// engine was asked for one"), with `startListener` left unanswered behind it. Whoever
    /// starts the service knows which core carries it, so it says so here first.
    @Synchronized
    fun pointTunnelAt(child: Boolean) {
        val options = sharedState.vpnOptions ?: return
        if (options.xrayTun == child) return
        sharedState = sharedState.copy(vpnOptions = options.copy(xrayTun = child))
    }

    /// Makes the engine ready to carry a tunnel, for a start that did not come from the app.
    ///
    /// The engine's configuration lives in memory and is written by the Flutter side. A start
    /// from the shade (or from Always-on) has no such side, so the same setup the 0.01a tile
    /// path used is run here from the shared state: without it the engine has no config, the
    /// service comes up with a tunnel nothing reads, and the record would call that `Active`.
    suspend fun prepareCore(): Boolean {
        sharedState = freshness.mergeDartSharedState(sharedState, host.loadSharedState())
        if (sharedState.setupParams == null) return false
        return setupCore()
    }

    private suspend fun setupCore(): Boolean {
        applySharedState()
        host.showToast(sharedState.startTip)
        return host.quickSetup(
            initParams(host.homeDirPath, host.sdkInt),
            Gson().toJson(sharedState.setupParams),
        ).fold(
            onSuccess = { message ->
                if (message.isEmpty()) {
                    true
                } else {
                    host.log("Unable to set up core: $message")
                    showConfigError(message)
                    false
                }
            },
            onFailure = { error ->
                host.log("Unable to set up core: $error")
                showConfigError(error.message)
                false
            },
        )
    }

    private fun showConfigError(message: String?) {
        host.showToast(message?.takeIf { it.isNotBlank() } ?: INVALID_CONFIG_MESSAGE)
    }

    private suspend fun start(request: RunRequest): StartOutcome {
        val started = attemptStart(request) && (!owesVpn(request) || attemptStart(request))
        return if (started) StartOutcome.STARTED else abandon(request)
    }

    private suspend fun attemptStart(request: RunRequest): Boolean = try {
        startPreparationLock.withLock { runStart(request) }
    } catch (error: CancellationException) {
        throw error
    } catch (error: Exception) {
        host.log("Unable to process service start request: $error")
        false
    }

    // Always-on can ask for the VPN after this start read its options as a proxy run.
    private fun owesVpn(request: RunRequest): Boolean =
        mutableVpnDemanded.value && host.runtime?.vpn == false && isCurrent(request)

    private suspend fun abandon(request: RunRequest): StartOutcome {
        val dropped = arbiter.resetToStopped(request)
        reconcileStopped()
        if (!dropped) {
            return StartOutcome.SUPERSEDED
        }
        host.notifyStopped()
        return StartOutcome.FAILED
    }

    private suspend fun runStart(request: RunRequest): Boolean {
        if (!isCurrent(request)) {
            return false
        }
        val options = sharedState.vpnOptions?.let(::demanded) ?: return false
        if (!prepareVpn(request, options)) {
            if (isCurrent(request)) {
                val app = host.app()
                if (app == null) {
                    host.showToast(VPN_PERMISSION_MESSAGE)
                } else {
                    app.explainVpnRefusal { arbiter.isLatestRequest(request) }
                }
            }
            return false
        }
        return transitionLock.withLock {
            val restarts = restartsRequested.get()
            when {
                !isCurrent(request) -> false
                restarts == restartsServed && host.runtime?.vpn == options.enable -> true
                else -> transitioning(RunState.STARTING) {
                    if (restarts != restartsServed) {
                        restartsServed = restarts
                        if (host.runtime != null) {
                            stopService()
                        }
                    }
                    host.startService(withLocalNetworkFallback(options)) && isCurrent(request)
                }
            }
        }
    }

    // system/mixed hand TCP to the kernel via the tun subnet, which Android 17 gates as local network.
    // The permission is asked for at app launch; a start that still lacks it falls back to gvisor
    // without interrupting the owner with a stack name.
    private fun withLocalNetworkFallback(options: VpnOptions): VpnOptions {
        if (!options.enable || options.stack !in KERNEL_TCP_STACKS ||
            host.isLocalNetworkPermissionGranted()
        ) {
            return options
        }
        return options.copy(stack = FALLBACK_STACK)
    }

    // Flutter's startListener and the native quickSetup both open the Core's listeners before any
    // service exists to answer for them, and Flutter may be gone before it hears of the failure.
    private suspend fun reconcileStopped() = transitionLock.withLock {
        when {
            isRunRequested -> publish()
            host.runtime != null -> stopLocked()
            else -> {
                stopService()
                publish()
            }
        }
    }

    private suspend fun stop(request: RunRequest): Boolean = transitionLock.withLock {
        if (!isCurrent(request)) {
            return@withLock false
        }
        abandonVpnPreparation()
        if (host.runtime != null) {
            stopLocked()
        }
        isCurrent(request)
    }

    private suspend fun stopLocked() = transitioning(RunState.STOPPING) { stopService() }

    private suspend fun stopService() {
        try {
            host.stopService()
        } catch (error: CancellationException) {
            throw error
        } catch (error: Exception) {
            host.log("Unable to stop service: $error")
        }
    }

    private inline fun <T> transitioning(state: RunState, block: () -> T): T {
        transition = state
        // The phase in the same words as the portal's own record, with the generation it
        // belongs to: a `STARTING` in the log without a number cannot be told from the one
        // a newer transaction published a moment later.
        host.log("service phase=$state generation=${PortalRuntimeState.current().generation}")
        publish()
        try {
            return block()
        } finally {
            transition = null
            publish()
        }
    }

    @Synchronized
    private fun publish() {
        mutableRunState.value = transition ?: when {
            host.runtime == null -> RunState.STOPPED
            isRunRequested -> RunState.STARTED
            else -> RunState.STOPPING
        }
        // The runtime is created and dropped around the service call, so the notification's
        // native uptime start follows the same transitions as the run state.
        applySharedState()
    }

    private suspend fun prepareVpn(request: RunRequest, options: VpnOptions): Boolean {
        val app = host.app()
            ?: return !options.enable || host.isVpnPermissionGranted()
        return suspendCancellableCoroutine { continuation ->
            val answered = AtomicBoolean()
            val callback: (Boolean) -> Unit = { granted ->
                if (answered.compareAndSet(false, true)) {
                    pendingVpnPreparation = null
                    if (continuation.isActive) {
                        continuation.resume(granted)
                    }
                }
            }
            continuation.invokeOnCancellation {
                pendingVpnPreparation = null
                app.cancelVpnPreparation(callback)
            }
            synchronized(vpnPreparationLock) {
                if (!isCurrent(request)) {
                    callback(false)
                    return@synchronized
                }
                pendingVpnPreparation = {
                    app.cancelVpnPreparation(callback)
                    callback(false)
                }
                app.prepareVpn(options.enable, { isCurrent(request) }, callback)
            }
        }
    }

    private fun abandonVpnPreparation() {
        val abandon = synchronized(vpnPreparationLock) {
            pendingVpnPreparation.also { pendingVpnPreparation = null }
        } ?: return
        abandon()
    }

    private fun createRequest(running: Boolean): RunRequest =
        arbiter.request(running).also { publish() }

    private fun isCurrent(request: RunRequest): Boolean = arbiter.isCurrent(request)

    internal companion object {
        val KERNEL_TCP_STACKS = setOf("system", "mixed")
        const val FALLBACK_STACK = "gvisor"

        /**
         * The Core init payload. The key spelling is a cross-language contract with the Go wrapper,
         * not an implementation detail.
         */
        fun initParams(homeDirPath: String, sdkInt: Int): String = Gson().toJson(
            mapOf(
                "home-dir" to homeDirPath,
                "version" to sdkInt,
            ),
        )

        fun notificationParams(
            state: SharedState,
            pingError: String = "",
            pingInFlight: Boolean = false,
            startedAtMillis: Long = 0L,
        ): NotificationParams {
            // The producer still posts one "filter · route" line; the shade draws it as two, so a
            // large system font cannot push the route out of a single row. The profile name is not
            // carried at all: it used to be the title and swallowed the route on big fonts.
            val route = NotificationRoute.split(
                state.currentServer,
                isSimplePortal = state.nextAction,
            )
            return NotificationParams(
                filter = route.filter,
                server = route.server,
                stopText = state.stopText,
                showStopAction = state.showStopAction,
                // Old saved snapshots may still say "Next server" until Flutter opens.
                pingText = if (state.nextAction) "⚡" else state.pingText,
                showPing = state.showPing,
                // Both modes use the bolt. SharedState.nextAction remains the legacy Xray
                // mode bit for route formatting, never an instruction to cycle servers.
                nextAction = false,
                pingError = pingError,
                pingInFlight = pingInFlight,
                // A flagless selected filter draws the generic filter icon; a flagged one keeps its
                // flag on the filter line, and the simple portal has no filter at all.
                showFilterIcon = state.showFilterIcon,
                filterIcon = state.filterIcon,
                latency = state.latency,
                detail = state.detail,
                stats = state.stats,
                startedAtMillis = startedAtMillis,
            )
        }
    }
}
