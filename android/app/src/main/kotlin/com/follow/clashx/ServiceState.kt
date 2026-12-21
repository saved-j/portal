package com.follow.clashx

import com.follow.clashx.models.SharedState
import io.flutter.embedding.engine.FlutterEngine
import kotlinx.coroutines.Deferred

object ServiceState {
    private val machine = ServiceStateMachine(AndroidServiceStateHost)

    val runState = machine.runState

    val vpnDemandedBySystem = machine.vpnDemandedBySystem

    val isRunRequested: Boolean
        get() = machine.isRunRequested

    fun attachFlutterEngine(engine: FlutterEngine) =
        AndroidServiceStateHost.attachFlutterEngine(engine)

    fun detachFlutterEngine(engine: FlutterEngine) {
        if (AndroidServiceStateHost.detachFlutterEngine(engine)) {
            machine.dropFlutterStart()
        }
    }

    /// Whether the machine already has options in hand.
    val hasSharedState: Boolean get() = machine.hasSharedState

    /// Points the tunnel at the core that is about to carry it.
    fun pointTunnelAt(child: Boolean) = machine.pointTunnelAt(child)

    /// The engine, configured and listening, for a start with no Flutter behind it.
    suspend fun prepareCore(): Boolean = machine.prepareCore()

    suspend fun handleToggleAction() = machine.handleToggleAction()

    suspend fun handleStartAction() = machine.handleStartAction()

    suspend fun handleStopAction() = machine.handleStopAction()

    suspend fun handleVpnRevokeAction() = machine.handleVpnRevokeAction()

    suspend fun handleVpnStartRequested() = machine.handleVpnStartRequested()

    suspend fun awaitRunTime(): Long = machine.awaitRunTime()

    fun requestStart(): Deferred<Boolean> = machine.requestStart()

    fun requestStop(): Deferred<Boolean> = machine.requestStop()

    fun requestRestart(): Deferred<Boolean> = machine.requestRestart()

    fun syncSharedState(state: SharedState) = machine.syncSharedState(state)

    internal fun onNativeEvents(events: List<NativeFreshnessEvent>) = machine.onNativeEvents(events)

    internal fun commitNativeRoute(selectedName: String) = machine.commitNativeRoute(selectedName)

    internal fun resetNativeFreshness() = machine.resetNativeFreshness()

    internal fun onNativeListenerState(active: Boolean) = machine.onNativeListenerState(active)

    /// Surfaces a failed shade Test in the notification (or clears a pending one on success),
    /// writing the measured number back on success so the shade shows a fresh latency.
    fun reportPingResult(
        ok: Boolean,
        latency: Int? = null,
        recordId: String? = null,
        leaf: String? = null,
    ) = machine.reportPingResult(ok, latency, recordId, leaf)

    /// Starts a shade Test if none is in flight; the answer says whether the caller owns it.
    fun beginPing(): Boolean = machine.beginPing()

    internal fun captureRequestToken(): RunRequest = machine.captureRequestToken()

    internal suspend fun handleServiceLost(token: RunRequest) = machine.handleServiceLost(token)
}
