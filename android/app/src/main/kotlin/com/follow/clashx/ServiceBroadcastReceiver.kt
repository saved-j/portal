package com.follow.clashx

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import com.follow.clashx.common.BroadcastAction
import com.follow.clashx.common.BroadcastLease
import com.follow.clashx.common.GlobalState
import com.follow.clashx.common.PortalOwner
import com.follow.clashx.common.PortalRuntimeState
import com.follow.clashx.common.action
import com.follow.clashx.plugins.ServicePlugin
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch

class ServiceBroadcastReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context?, intent: Intent?) {
        val action = intent?.action ?: return
        val pendingResult = goAsync()
        val lease = BroadcastLease { pendingResult.finish() }
        val timeout = Runnable {
            lease.release { GlobalState.log("Broadcast handling timed out: $action") }
        }
        mainHandler.postDelayed(timeout, BROADCAST_TIMEOUT_MILLIS)
        GlobalState.launch {
            try {
                handleAction(context, action)
            } catch (error: Exception) {
                GlobalState.log("Unable to handle service broadcast $action: $error")
            } finally {
                mainHandler.removeCallbacks(timeout)
                lease.release()
            }
        }
    }

    private suspend fun handleAction(context: Context?, action: String) {
        when (action) {
            BroadcastAction.VPN_START_REQUESTED.action -> ServiceState.handleVpnStartRequested()

            BroadcastAction.VPN_REVOKED.action -> ServiceState.handleVpnRevokeAction()

            BroadcastAction.PING.action -> handlePingAction(context)

            // An already posted notification may still carry the old pending intent.
            BroadcastAction.NEXT_SERVER.action -> handlePingAction(context)
        }
    }

    private suspend fun handlePingAction(context: Context?) {
        // Only the tap that wins the fence vibrates and runs the request; a repeat while the
        // previous Test is still pending is refused here, before any second RPC is issued.
        if (!ServiceState.beginPing()) {
            return
        }
        val owner = PortalRuntimeState.current().owner ?: runCatching {
            if (AndroidServiceStateHost.loadSharedState().nextAction) {
                PortalOwner.Xray
            } else {
                PortalOwner.Mihomo
            }
        }.getOrNull()
        if (owner != null) {
            ServicePlugin.notifyPingStarted(owner.label)
        }
        var outcome: PortalOutcome? = null
        try {
            context?.let { Haptics.tap(it) }
            outcome = PortalRuntimeCoordinator.ping()
        } catch (error: CancellationException) {
            throw error
        } catch (error: Exception) {
            GlobalState.log("Shade Test failed unexpectedly: ${error.message}")
        } finally {
            // The manual ping is complete now (not at its start): reset that core's
            // auto-ping countdown from this completion, headless included.
            notePingCompleted(owner?.label)
            // Cancellation, a haptic failure or a native timeout must never leave
            // the notification spinning or prevent the next Test from starting. The measured
            // number is carried through so the shade shows the same result the dashboard holds.
            ServiceState.reportPingResult(
                ok = outcome?.ok == true,
                latency = outcome?.latency,
                recordId = outcome?.recordId,
                leaf = outcome?.settledLeaf,
            )
        }
    }

    companion object {
        private const val BROADCAST_TIMEOUT_MILLIS = 9_000L
        private val mainHandler = Handler(Looper.getMainLooper())

        /// Records the completion instant and tells a live Flutter engine, if any.
        /// No engine is fine: the stamp alone is the headless reset.
        internal fun notePingCompleted(
            owner: String?,
            atMillis: Long = System.currentTimeMillis(),
        ) {
            val label = owner?.takeIf { it.isNotBlank() } ?: return
            AutoPingManualClock.note(label, atMillis)
            ServicePlugin.notifyPingCompleted(label)
        }
    }
}
