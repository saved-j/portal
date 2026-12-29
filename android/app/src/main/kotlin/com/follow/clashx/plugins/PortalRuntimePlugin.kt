package com.follow.clashx.plugins

import com.follow.clashx.AutoPingManualClock
import com.follow.clashx.PortalOutcome
import com.follow.clashx.PortalRuntimeCoordinator
import com.follow.clashx.ServiceState
import com.follow.clashx.common.Components
import com.follow.clashx.common.GlobalState
import com.follow.clashx.common.PortalMeasureBridge
import com.follow.clashx.common.PortalOwner
import com.follow.clashx.common.PortalRuntimeState
import com.follow.clashx.common.PortalTelemetry
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlin.coroutines.resume

/**
 * The channel the app's own Dart drives the portal with.
 *
 * One entry, one answer: every call here goes through [PortalRuntimeCoordinator], which owns
 * the mutex, the generation and the tunnel's owner. A call answers when the transaction is
 * over — `ok` only when the owner acknowledged the tunnel — so a caller no longer has to
 * guess from a fire-and-forget `true` whether the tunnel it asked for exists.
 *
 * `prepareChildConfig` is the reverse direction: an entry that arrived without a document
 * (Quick Settings, Always-on) asks Dart for one inside the transaction, because the profile
 * the document is built from lives there.
 */
class PortalRuntimePlugin : FlutterPlugin, MethodChannel.MethodCallHandler {
    private lateinit var channel: MethodChannel

    /// Removes this plugin's reader of the record; null when detached.
    private var detachObserver: (() -> Unit)? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel = MethodChannel(binding.binaryMessenger, CHANNEL)
        channel.setMethodCallHandler(this)
        attached = true
        // Dart builds the document; the coordinator asks for it while it holds the lock.
        PortalRuntimeCoordinator.provideChildConfig {
            requestChildConfig()
        }
        // Every accepted state reaches Dart, whoever caused it: a tile tap, a shortcut, a
        // revoke, the app's own button. This is the one line that makes the screen belong to
        // the tunnel instead of to the last tap the screen itself made.
        detachObserver = PortalRuntimeState.addObserver { _, _, _ -> pushStatus() }
        // The engine can be created *after* the tunnel exists (tile on a dead process), so
        // the current record is sent once on attach, not only on the next change.
        pushStatus()
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        attached = false
        detachObserver?.invoke()
        detachObserver = null
        channel.setMethodCallHandler(null)
        PortalRuntimeCoordinator.provideChildConfig(null)
    }

    /// Sends the record to Dart. Cheap: it is one map of enums and numbers, and it is sent on
    /// a transition rather than on a clock.
    private fun pushStatus() {
        if (!attached) return
        val payload = PortalRuntimeCoordinator.status()
        android.os.Handler(android.os.Looper.getMainLooper()).post {
            runCatching { channel.invokeMethod("state", payload) }
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "open" -> {
                val owner = PortalOwner.of(call.argument<String>("owner"))
                if (owner == null) {
                    result.success(
                        PortalOutcome(ok = false, reason = "unknown owner").toMap(),
                    )
                    return
                }
                val config = call.argument<String>("config")
                GlobalState.launch { result.success(PortalRuntimeCoordinator.open(owner, config).toMap()) }
            }

            "close" -> GlobalState.launch {
                result.success(PortalRuntimeCoordinator.close(call.argument<String>("reason") ?: "app").toMap())
            }

            "restart" -> GlobalState.launch {
                result.success(PortalRuntimeCoordinator.restart(call.argument<String>("config")).toMap())
            }

            "startChild" -> {
                val config = call.argument<String>("config")
                if (config.isNullOrBlank()) {
                    result.success(
                        PortalOutcome(ok = false, reason = "empty config").toMap(),
                    )
                    return
                }
                GlobalState.launch {
                    result.success(PortalRuntimeCoordinator.startChild(config).toMap())
                }
            }

            "setXrayCatalog" -> {
                val catalog = call.argument<String>("catalog")
                result.success(catalog != null && PortalRuntimeCoordinator.rememberXrayCatalog(catalog))
            }
            // The measurement core: started for a sweep and stopped right after, never a
            // portal. The core itself belongs to the xray plugin; the bridge is how this
            // channel reaches it.
            "measureStart" -> {
                val config = call.argument<String>("config")
                val tags = call.argument<String>("tags")
                val url = call.argument<String>("url") ?: ""
                val timeoutMs = (call.argument<Number>("timeoutMs") ?: 8000).toInt()
                val limit = (call.argument<Number>("limit") ?: 0).toInt()
                val bridge = PortalMeasureBridge.start
                if (config.isNullOrBlank() || tags.isNullOrBlank() || bridge == null) {
                    result.success(
                        mapOf(
                            "ok" to false,
                            "message" to if (bridge == null) "no child on this platform" else "empty config",
                        ),
                    )
                    return
                }
                GlobalState.launch { result.success(bridge(config, tags, url, timeoutMs, limit)) }
            }

            "measureStop" -> {
                val bridge = PortalMeasureBridge.stop
                GlobalState.launch {
                    result.success(mapOf("ok" to (bridge?.invoke() ?: false)))
                }
            }

            // Reading the core's own latency numbers is cheap — the core already has them —
            // so this answers inline instead of going through the measure slot's thread.
            "observatory" -> {
                val bridge = PortalMeasureBridge.observatory
                if (bridge == null) {
                    result.success(mapOf("ok" to false, "message" to "no child on this platform"))
                    return
                }
                // Off the platform thread, and off any coroutine dispatcher: the native call is
                // entered from a plain worker thread, which is the shape that returns instead of
                // aborting ("unknown caller pc" traces pointed at the Go entry frame itself).
                Thread {
                    val answer = runCatching { bridge() }.getOrElse { error ->
                        mapOf<String, Any>("ok" to false, "message" to (error.message ?: "$error"))
                    }
                    android.os.Handler(android.os.Looper.getMainLooper()).post {
                        runCatching { result.success(answer) }
                    }
                }.start()
            }

            "traffic" -> {
                val bridge = PortalMeasureBridge.traffic
                if (bridge == null) {
                    result.success(mapOf("ok" to false))
                    return
                }
                Thread {
                    val answer = runCatching { bridge() }.getOrDefault(mapOf("ok" to false))
                    android.os.Handler(android.os.Looper.getMainLooper()).post {
                        runCatching { result.success(answer) }
                    }
                    // Share the UI's generation-fenced sample instead of polling the core twice.
                    ServiceState.reportXrayTraffic(answer)
                }.start()
            }
            "status" -> result.success(PortalRuntimeCoordinator.status())

            // The completion instant of a manual ping, per core. Native notification
            // pings store it themselves; the app's own bolt writes the same stamp so
            // one persisted deadline survives a restart and a headless attach.
            "noteManualPing" -> {
                val owner = PortalOwner.of(call.argument<String>("owner"))
                if (owner != null) AutoPingManualClock.note(owner.label)
                result.success(null)
            }

            // The shade's latency line, written from the same measurement the
            // dashboard's trail holds: the app's own sweep reports the selected
            // node's number here, and the native machine owns the notification
            // line — one value, one owner, no second measurement.
            "reportXrayLatency" -> {
                val latency = (call.argument<Number>("latency") ?: 0).toInt()
                val leaf = call.argument<String>("leaf") ?: ""
                ServiceState.reportXrayProgress(latency, leaf)
                result.success(null)
            }

            // An app-run sweep that failed after the shade deferred to it:
            // the stale latency must not keep looking fresh. The machine
            // clears the number and surfaces the localized failure line.
            "reportXrayTestFailed" -> {
                ServiceState.reportPingResult(ok = false)
                result.success(null)
            }

            "reportXrayTestFinished" -> {
                val token = (call.argument<Number>("token") ?: -1).toLong()
                ServiceState.finishDeferredPing(token)
                result.success(null)
            }

            "manualPingAt" -> {
                val owner = PortalOwner.of(call.argument<String>("owner"))
                result.success(owner?.let { AutoPingManualClock.at(it.label) })
            }

            // Whether the record may ask api.ipify.org for this app's egress address.
            // Off unless the owner turns on the "check my IP" setting; the probe is a
            // third-party request and is not needed to carry traffic.
            "setEgressProbe" -> {
                PortalTelemetry.egressEnabled = call.argument<Boolean>("enabled") ?: false
                result.success(null)
            }

            // The portal record (portal-status.log heartbeat, portal-transitions.log and the
            // notes) is a diagnostics aid the owner turns on in settings; off by default
            // because the heartbeat is a 5 s background wake.
            "setTelemetry" -> {
                PortalTelemetry.setEnabled(call.argument<Boolean>("enabled") ?: false)
                result.success(null)
            }

            // The switch's own clock: the tap starts it here, and the record's hook writes
            // `phase=active` when the new owner acknowledges; the screen writes `phase=list`
            // when it has rows to draw. Both lines land in portal-transitions.log.
            "switchStart" -> {
                PortalTelemetry.noteSwitchStart(call.argument<String>("to") ?: "")
                result.success(null)
            }

            "switchTiming" -> {
                PortalTelemetry.noteSwitchTiming(
                    phase = call.argument<String>("phase") ?: "list",
                    durationMs = (call.argument<Number>("durationMs") ?: 0).toLong(),
                    detail = call.argument<String>("detail") ?: "",
                )
                result.success(null)
            }

            // A delay test that raised a core: which one, and how long the raise took.
            "testNote" -> {
                PortalTelemetry.noteTest(
                    mode = call.argument<String>("mode") ?: "",
                    raised = call.argument<String>("raised") ?: "",
                    durationMs = (call.argument<Number>("durationMs") ?: 0).toLong(),
                    stoppedAfter = call.argument<Boolean>("stoppedAfter") ?: false,
                    detail = call.argument<String>("detail") ?: "",
                )
                result.success(null)
            }

            // One attempt at a mode's own feed. The app counts these; the record writes the
            // line, so the count can be read off the phone instead of off a screenshot.
            "availabilityNote" -> {
                PortalTelemetry.noteAvailability(
                    feed = call.argument<String>("feed") ?: "",
                    mode = call.argument<String>("mode") ?: "",
                    attempts = (call.argument<Number>("attempts") ?: 0).toInt(),
                    limit = (call.argument<Number>("limit") ?: 0).toInt(),
                    state = call.argument<String>("state") ?: "",
                    reason = call.argument<String>("reason") ?: "",
                )
                result.success(null)
            }

            else -> result.notImplemented()
        }
    }

    /// Asks Dart for the document of the node the portal currently picks.
    private suspend fun requestChildConfig(): String? =
        suspendCancellableCoroutine { continuation ->
            // A start with no Flutter engine — the tile, the notification — must not wait for
            // one. `invokeMethod` on a channel whose engine is gone never answers, and the
            // caller (the coordinator, holding the tunnel lock) would wait forever with the
            // shade already collapsed and nothing happening.
            if (!attached) {
                if (continuation.isActive) continuation.resume(null)
                return@suspendCancellableCoroutine
            }
            val main = android.os.Handler(android.os.Looper.getMainLooper())
            main.post {
                runCatching {
                    channel.invokeMethod(
                        "prepareChildConfig",
                        null,
                        object : MethodChannel.Result {
                            override fun success(answer: Any?) {
                                if (continuation.isActive) {
                                    continuation.resume((answer as? String)?.takeIf { it.isNotBlank() })
                                }
                            }

                            override fun error(code: String, message: String?, details: Any?) {
                                GlobalState.log("prepareChildConfig failed: $code $message")
                                if (continuation.isActive) continuation.resume(null)
                            }

                            override fun notImplemented() {
                                if (continuation.isActive) continuation.resume(null)
                            }
                        },
                    )
                }.onFailure { error ->
                    GlobalState.log("prepareChildConfig unavailable: $error")
                    if (continuation.isActive) continuation.resume(null)
                }
            }
        }

    /// Whether a Flutter engine is attached and can answer `prepareChildConfig`.
    @Volatile
    private var attached = false

    private companion object {
        val CHANNEL = "${Components.PACKAGE_NAME}/portal"
    }
}
