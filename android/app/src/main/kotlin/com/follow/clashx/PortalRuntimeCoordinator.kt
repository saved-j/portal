package com.follow.clashx

import com.follow.clashx.common.GlobalState
import com.follow.clashx.plugins.ServicePlugin
import com.follow.clashx.plugins.XrayPlugin
import java.io.File
import com.follow.clashx.common.PortalOwner
import com.follow.clashx.common.PortalRuntime
import com.follow.clashx.common.PortalRuntimeState
import com.follow.clashx.common.XrayTunHolder
import com.follow.clashx.models.SharedState
import com.google.gson.JsonObject
import com.google.gson.JsonParser
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

/// What the child answered for one start: its own words, and the tunnel epoch it read.
data class PortalChildStart(
    val ok: Boolean,
    val cancelled: Boolean = false,
    val reason: String = "",
    val epoch: Long = 0L,
)

/// What the child answered for one stop. `ok` is only ever true once `XrayStop` returned.
data class PortalChildStop(
    val ok: Boolean,
    val reason: String = "",
)

/**
 * The plugin's half of a transaction, as the coordinator needs it: start and stop that only
 * return when the core itself has answered, and the flag it keeps.
 *
 * The coordinator never touches the core directly: the plugin owns the JNI calls and the
 * executor they run on, and this is the narrow face it turns towards the one lock.
 */
interface PortalChildGateway {
    fun start(config: String): PortalChildStart

    fun stop(): PortalChildStop

    val running: Boolean

    /** The core's own last line, for a failure the coordinator has to report. */
    val coreLine: String
}

/// The answer of one entry: what happened, and the record it left behind.
data class PortalOutcome(
    val ok: Boolean,
    val cancelled: Boolean = false,
    val reason: String = "",
    val runtime: PortalRuntime = PortalRuntimeState.current(),
    /// The measured latency in milliseconds, when the entry produced one. The shade Test writes
    /// this number back to the notification so it shows the same latest result the dashboard's
    /// three-slot trail holds — never a placeholder.
    val latency: Int? = null,
    /// The physical record identity of that measurement (the core's `record-id`), for dedupe.
    val recordId: String? = null,
    /// The leaf the shade's scoped URLTest settled the group on (the `to` of the re-pick), so the
    /// caller can read that leaf's fresh number through a follow-up `asyncTestDelay` when the
    /// group result itself carries no numeric value.
    val settledLeaf: String? = null,
) {
    fun toMap(): Map<String, Any?> = mapOf(
        "ok" to ok,
        "cancelled" to cancelled,
        "message" to reason,
        "state" to runtime.toMap(),
    )
}

/**
 * The one gate every entry to the tunnel goes through.
 *
 * The power button, a row tap, Quick Settings, Always-on, a revoke and a restart all ended
 * up here before, in three different places: a Dart flag around the mode switch, the
 * service's own mutex around `ServiceController.start`, and a row tap that called Xray
 * directly. Each was correct about its own little step and none of them knew about the
 * others, which is how two readers of one interface, a start cancelled by its own stop and
 * an `Already closed` descriptor all reached the device.
 *
 * Now there is one entry and one mutex, and the lock order is fixed and one-directional:
 *
 *     coordinator → transitionLock (ServiceStateMachine) → ServiceController.lock → tunLock
 *
 * Every path below follows it and none of them takes it backwards. A revoke is the one
 * exception, and it is not a lock but a fence: it mints a new generation without waiting,
 * so a transaction that is holding the mutex cannot publish its `Active` over a tunnel the
 * system has already taken away.
 *
 * `Active` is published only after the owner has answered for itself — the child's
 * `portal0 up`, or the engine's service and listener — with the generation and the tunnel
 * epoch it was confirmed on.
 */
object PortalRuntimeCoordinator {
    private const val TAG = "PortalRuntime"

    /// The last document a run actually started on, for a start with no Flutter engine.
    private const val SAVED_DOCUMENT = "portal-last-node.json"
    private const val SAVED_CATALOG = "portal-xray-shade-catalog.json"

    private val mutex = Mutex()

    // Test seams for the JVM unit tests: the ping path reads state and sends its
    // RPC through these, so a test can count the exact calls without an Android
    // runtime. Both default to the real Android path and are never set in production.
    @Volatile
    internal var loadState: () -> SharedState = { AndroidServiceStateHost.loadSharedState() }

    @Volatile
    internal var invoke: (String, (ByteArray) -> Unit) -> Result<Unit> = { data, callback ->
        ServiceController.invokeMethod(data, callback)
    }

    @Volatile
    private var child: PortalChildGateway? = null

    /// Builds the child's document on demand, for an entry that does not carry one.
    ///
    /// Quick Settings and Always-on ask for a run without a Flutter call stack; the document
    /// is the profile's, and only Dart can build it. This is how the one entry gets it, and
    /// it is awaited inside the mutex so the profile it was built from is the one the
    /// transaction confirms.
    @Volatile
    private var configSource: (suspend () -> String?)? = null

    fun attachChild(gateway: PortalChildGateway) {
        child = gateway
    }

    fun detachChild(gateway: PortalChildGateway) {
        if (child === gateway) child = null
    }

    fun provideChildConfig(source: (suspend () -> String?)?) {
        configSource = source
    }

    /// The node document the previous run used, kept on disk for a start with no Flutter.
    ///
    /// The tile can be tapped while the app is not running, and at that moment there is no Dart
    /// side to build a document — `configSource` is a call into a Flutter engine that does not
    /// exist. 0.01a answered that by starting from the saved preferences, and that is what makes
    /// the tile work with the app thrown out of memory. This is the same idea: the last document
    /// a run actually started on, written next to the core's own files and replayed when no
    /// builder answers.
    private fun savedDocumentFile(): File =
        File(GlobalState.application.filesDir, SAVED_DOCUMENT)

    fun rememberDocument(document: String) {
        runCatching { savedDocumentFile().writeText(document, Charsets.UTF_8) }
            .onFailure { GlobalState.log("$TAG cannot save the node document: ${it.message}") }
    }

    fun savedDocument(): String? = runCatching {
        val file = savedDocumentFile()
        if (!file.exists()) return null
        file.readText(Charsets.UTF_8).takeIf { it.isNotBlank() }
    }.getOrNull()

    /** The app's separate full-list sweep plan, never part of a panel document. */
    fun rememberXrayCatalog(payload: String): Boolean = runCatching {
        if (payload.length > 4_000_000) return false
        JsonParser.parseString(payload).asJsonObject
        File(GlobalState.application.filesDir, SAVED_CATALOG).writeText(payload, Charsets.UTF_8)
        true
    }.getOrElse {
        GlobalState.log("$TAG cannot save the Xray shade list")
        false
    }

    private fun savedXrayCatalog(): String? = runCatching {
        File(GlobalState.application.filesDir, SAVED_CATALOG)
            .takeIf { it.exists() }?.readText(Charsets.UTF_8)
    }.getOrNull()

    /** The owner the shared state asks for: the mode, as the app last wrote it. */
    fun desiredOwner(): PortalOwner {
        val options = runCatching { AndroidServiceStateHost.loadSharedState().vpnOptions }.getOrNull()
        return if (options?.xrayTun == true) PortalOwner.Xray else PortalOwner.Mihomo
    }

    /// Quick Settings' start: the owner the mode names, and the document Dart builds — or, with
    /// no engine attached, the document the last run started on.
    suspend fun openDesired(): PortalOutcome = open(desiredOwner())

    fun status(): Map<String, Any?> {
        val runtime = PortalRuntimeState.current()
        val state = if (runtime is PortalRuntime.Active && runtime.owner == PortalOwner.Xray)
            runCatching { loadState() }.getOrNull() else null
        val document = if (state != null) savedDocument() else null
        val selected = if (document != null) savedXrayCatalog()?.let {
            XrayShadeCatalog.parse(it, state?.profileId, document)?.nameForDocument(document)
        } else null
        return runtime.toMap() + mapOf(
            "engine" to (ServiceController.runtime != null),
            "child" to (child?.running == true),
            "childLine" to (child?.coreLine.orEmpty()),
            "selectedServer" to selected,
            "selectedProfileId" to state?.profileId,
        )
    }

    /** Opens the tunnel for [owner], or moves it there from whoever holds it now. */
    suspend fun open(
        owner: PortalOwner,
        config: String? = null,
        why: String = "app",
    ): PortalOutcome = mutex.withLock {
        GlobalState.log("$TAG entry=open owner=${owner.label} why=$why config=${config != null}")
        guarded { openLocked(owner, config, why) }
    }

    /** Closes the tunnel: the child first, then the service, and the record follows. */
    suspend fun close(reason: String = "stop"): PortalOutcome = mutex.withLock {
        GlobalState.log("$TAG entry=close reason=$reason")
        guarded { closeLocked(reason) }
    }

    suspend fun restart(config: String? = null): PortalOutcome = mutex.withLock {
        GlobalState.log("$TAG entry=restart")
        guarded {
            val owner = desiredOwner()
            val closed = closeLocked("restart")
            if (!closed.ok) closed else openLocked(owner, config, "restart")
        }
    }

    /** A row tap: the same owner, a new document, under the same lock. */
    suspend fun startChild(config: String): PortalOutcome = mutex.withLock {
        GlobalState.log("$TAG entry=startChild")
        guarded { replaceChildLocked(config, "row") }
    }

    private suspend fun replaceChildLocked(config: String, why: String): PortalOutcome {
        val seen = PortalRuntimeState.current()
        if (seen is PortalRuntime.Active && seen.owner == PortalOwner.Xray) {
            val generation = PortalRuntimeState.nextGeneration()
            PortalRuntimeState.publish(PortalRuntime.Starting(generation, PortalOwner.Xray), why)
            return startChildLocked(generation, config, why)
        }
        return openLocked(PortalOwner.Xray, config, why)
    }

    /** Quick Settings and the launcher's quick action. */
    suspend fun toggle(): PortalOutcome = mutex.withLock {
        val running = PortalRuntimeState.current().isLive || ServiceController.runtime != null
        GlobalState.log("$TAG entry=toggle running=$running")
        guarded {
            when {
                running -> closeLocked("quick-settings")
                else -> openLocked(desiredOwner(), null, "quick-settings")
            }
        }
    }

    /// The bolt measures Xray's current list and selects its fastest node. In Mihomo
    /// it re-picks the selected filter's URLTest group or measures its resolved leaf.
    /// The Flutter-live path in AndroidManager._runShadePing reads the same
    /// pingGroup and makes the same call, so the two agree.
    suspend fun ping(): PortalOutcome {
        val state = mutex.withLock {
            val state = loadState()
            if (state.nextAction) return@withLock state
            val group = state.pingGroup.takeIf { it.isNotBlank() }
            if (group != null) {
                return forceNativeUrlTestGroup(group)
            }
            val server = state.pingServers.singleOrNull()
                ?: return PortalOutcome(ok = false, reason = "selected filter route unavailable")
            return measureDelay(server, state)
        }
        return pingXray(state)
    }

    private suspend fun pingXray(state: SharedState): PortalOutcome {
        val (runtime, document) = mutex.withLock {
            val runtime = PortalRuntimeState.current()
            if (runtime !is PortalRuntime.Active || runtime.owner != PortalOwner.Xray) {
                return PortalOutcome(ok = false, reason = "Xray is not active")
            }
            runtime to (savedDocument()
                ?: return PortalOutcome(ok = false, reason = "no saved Xray list"))
        }
        val catalogBody = savedXrayCatalog()
        val catalog = catalogBody?.let { XrayShadeCatalog.parse(it, state.profileId, document) }
        if (catalogBody != null && catalog == null) {
            return PortalOutcome(ok = false, cancelled = true, reason = "Xray notification list changed")
        }
        val legacy = if (catalogBody == null) XrayPingSelection.parse(document) else null
        if (catalog == null && legacy == null) {
            return PortalOutcome(ok = false, reason = "no selectable Xray nodes")
        }
        val url = catalog?.probeUrl ?: legacy!!.probeUrl(
            state.setupParams?.testUrl?.takeIf { it.isNotBlank() }
                ?: "https://www.gstatic.com/generate_204",
        )
        // Measuring never holds the tunnel lock: Stop and a profile change must remain usable.
        val answer = withContext(Dispatchers.IO) {
            XrayPlugin.obtain().measureForShade(
                catalog?.measurementDocument ?: legacy!!.measurementDocument,
                catalog?.tags ?: legacy!!.tags,
                url,
            )
        }
        if (answer["ok"] != true) return PortalOutcome(ok = false, reason = "Xray measurement failed")
        val rows = answer["rows"] as? String ?: ""
        val best = if (catalog != null) catalog.best(rows, state.currentServer)
            else legacy!!.best(rows, state.currentServer)
        best ?: return PortalOutcome(ok = false, reason = "no Xray node answered")
        return mutex.withLock {
            val current = loadState()
            if (PortalRuntimeState.current() != runtime ||
                !current.nextAction || current.profileId != state.profileId ||
                current.routeRevision != state.routeRevision || savedDocument() != document ||
                savedXrayCatalog() != catalogBody
            ) {
                return@withLock PortalOutcome(ok = false, cancelled = true, reason = "Xray list changed")
            }
            if (best.name == state.currentServer) {
                return@withLock PortalOutcome(ok = true, latency = best.delay, settledLeaf = best.name)
            }
            guarded {
                val outcome = replaceChildLocked(best.document, "shade-ping")
                if (!outcome.ok) {
                    if (!outcome.cancelled && PortalRuntimeState.current().generation == outcome.runtime.generation) {
                        replaceChildLocked(document, "shade-ping-restore")
                    }
                    return@guarded outcome
                }
                finishNextServerCommit(outcome, best.name)
                outcome.copy(latency = best.delay, settledLeaf = best.name)
            }
        }
    }

    /// Measures one leaf through the core's `asyncTestDelay` and carries the numeric value and
    /// the physical record id back, so the shade can write a real latency instead of a placeholder.
    private suspend fun measureDelay(server: String, state: SharedState): PortalOutcome {
        val testUrl = state.setupParams?.testUrl?.takeIf { it.isNotBlank() }
            ?: "https://www.gstatic.com/generate_204"
        GlobalState.log("$TAG entry=ping servers=1")
        val arguments = JsonObject().apply {
            addProperty("proxy-name", server)
            addProperty("timeout", 5000)
            addProperty("test-url", testUrl)
        }
        val request = JsonObject().apply {
            addProperty("method", "asyncTestDelay")
            add("arguments", arguments)
        }
        val answer = CompletableDeferred<PortalOutcome>()
        val submitted = invoke(request.toString()) { bytes ->
            val response = runCatching {
                JsonParser.parseString(bytes.toString(Charsets.UTF_8)).asJsonObject
            }.getOrNull()
            val code = runCatching {
                response?.getAsJsonObject("error")?.get("code")?.asString
            }.getOrNull()
            val result = runCatching {
                response?.getAsJsonObject("result")
            }.getOrNull()
            val value = runCatching { result?.get("value")?.asInt }.getOrNull()
            val recordId = runCatching { result?.get("record-id")?.asString }.getOrNull()
            answer.complete(when {
                code != null -> PortalOutcome(ok = false, reason = "delay RPC: $code")
                value != null -> PortalOutcome(
                    ok = true,
                    reason = "delay measured",
                    latency = value,
                    recordId = recordId,
                )
                else -> PortalOutcome(ok = false, reason = "delay RPC returned no measurement")
            })
        }
        if (submitted.isFailure) {
            return PortalOutcome(
                ok = false,
                reason = submitted.exceptionOrNull()?.message ?: "delay RPC not submitted",
            )
        }
        return withTimeoutOrNull(6500) { answer.await() }
            ?: PortalOutcome(ok = false, reason = "delay RPC did not answer")
    }

    /// The scoped native URLTest of one url-test group: re-measure its members
    /// and re-pick the fastest, the same call the Flutter-live path makes. The
    /// core refuses a pinned group (fixed is preserved) without a ForceSet, and
    /// a missing answer is an explicit failure, never a silent success.
    private suspend fun forceNativeUrlTestGroup(group: String): PortalOutcome {
        GlobalState.log("$TAG entry=ping group=$group")
        val request = JsonObject().apply {
            addProperty("method", "forceNativeUrlTest")
            add("arguments", JsonObject().apply {
                addProperty("group-name", group)
            })
        }
        val answer = CompletableDeferred<PortalOutcome>()
        val submitted = invoke(request.toString()) { bytes ->
            val response = runCatching {
                JsonParser.parseString(bytes.toString(Charsets.UTF_8)).asJsonObject
            }.getOrNull()
            val code = runCatching {
                response?.getAsJsonObject("error")?.get("code")?.asString
            }.getOrNull()
            val result = runCatching {
                response?.getAsJsonObject("result")
            }.getOrNull()
            val measured = runCatching { result?.get("measured")?.asBoolean }.getOrNull()
            val repicked = runCatching { result?.get("repicked")?.asBoolean }.getOrNull()
            val from = runCatching { result?.get("from")?.asString }.getOrNull()
            val to = runCatching { result?.get("to")?.asString }.getOrNull()
            val leaf = runCatching { result?.get("leaf")?.asString }.getOrNull()
            val delay = runCatching { result?.get("delay")?.asInt }.getOrNull()
            val recordId = runCatching { result?.get("record-id")?.asString }.getOrNull()
            answer.complete(when {
                code != null -> PortalOutcome(ok = false, reason = "URLTest re-pick RPC: $code")
                // A fresh reading and a typed repicked flag are both required:
                // a present-but-unmeasured or malformed result must not read as
                // success.
                measured == true && repicked != null -> PortalOutcome(
                    ok = true,
                    reason = if (repicked) "URLTest re-picked $to" else "URLTest re-pick measured, unchanged",
                    latency = delay,
                    recordId = recordId,
                    settledLeaf = leaf?.takeIf { it.isNotBlank() }
                        ?: to?.takeIf { it.isNotBlank() }
                        ?: from,
                )
                else -> PortalOutcome(ok = false, reason = "URLTest re-pick returned no valid reading")
            })
        }
        if (submitted.isFailure) {
            return PortalOutcome(
                ok = false,
                reason = submitted.exceptionOrNull()?.message ?: "URLTest re-pick not submitted",
            )
        }
        return withTimeoutOrNull(15000) { answer.await() }
            ?: PortalOutcome(ok = false, reason = "URLTest re-pick did not answer")
    }

    /// The legacy callback name is retained for the Flutter channel. A failed selection
    /// never changes the notification or the app's pick.
    internal fun finishNextServerCommit(
        outcome: PortalOutcome,
        selectedName: String,
        commitNative: (String) -> Unit = ServiceState::commitNativeRoute,
        notifyDart: (String) -> Unit = ServicePlugin::notifyNextServerDone,
    ) {
        if (!outcome.ok) return
        commitNative(selectedName)
        notifyDart(selectedName)
    }

    // Any throw is this transaction's own failure; it must not leave a Starting record that
    // nothing will ever finish, and it must not escape to a caller that only reads `ok`.
    private suspend fun guarded(block: suspend () -> PortalOutcome): PortalOutcome = try {
        block()
    } catch (error: kotlinx.coroutines.CancellationException) {
        GlobalState.log("$TAG transaction cancelled: $error")
        throw error
    } catch (error: Exception) {
        val generation = PortalRuntimeState.nextGeneration()
        val reason = error.message ?: error.toString()
        GlobalState.log("$TAG transaction failed: $reason")
        PortalRuntimeState.publish(PortalRuntime.Failed(generation, reason), "failed")
        PortalOutcome(ok = false, reason = reason)
    }

    private suspend fun openLocked(
        owner: PortalOwner,
        config: String?,
        why: String,
    ): PortalOutcome {
        val seen = PortalRuntimeState.current()
        // The same owner, and nothing new to hand it: the portal is already what was asked.
        if (seen is PortalRuntime.Active && seen.owner == owner &&
            (owner == PortalOwner.Mihomo || config == null)
        ) {
            GlobalState.log("$TAG phase=Active owner=${owner.label} result=already-active")
            return PortalOutcome(ok = true, runtime = seen)
        }
        val generation = PortalRuntimeState.nextGeneration()
        PortalRuntimeState.publish(PortalRuntime.Starting(generation, owner), why)

        // 1. Whoever holds the tunnel lets go first, and only after saying so.
        releaseLocked(generation, seen, why)?.let { return it }
        if (!stillCurrent(generation)) return stale(generation, "open")

        // 2. The service, in the mode Dart has already written into the shared state.
        GlobalState.log("$TAG phase=Starting owner=${owner.label} step=service")
        val epochBefore = PortalRuntimeState.currentFdEpoch()
        if (!startService(generation, owner)) {
            return failed(generation, "the service did not start for ${owner.label}")
        }
        // The service chose its own reader when it established the tunnel, from the options
        // it had. A child's tunnel published for an engine start is a mismatch no answer
        // can paper over: nothing of the engine would be reading it, and calling that
        // `Active owner=Mihomo` is exactly the false record this patch exists to remove.
        if (owner == PortalOwner.Mihomo && XrayTunHolder.currentEpoch() > epochBefore) {
            // The service established the child's tunnel: the options it started from still named
            // the child as the reader, left over from the simple portal. A start with the wrong
            // reader is a start that can be redone — not a portal that has to close — so the
            // service is stopped, the reader is pointed at the engine and the start is asked once
            // more. A second mismatch is a real refusal and stays one.
            GlobalState.log(
                "$TAG generation=$generation the service built the child's tunnel, " +
                    "restarting it for the engine",
            )
            stopService()
            ServiceState.pointTunnelAt(child = false)
            val retryEpoch = PortalRuntimeState.currentFdEpoch()
            if (!startService(generation, owner)) {
                return failed(generation, "the service did not start for ${owner.label}")
            }
            if (XrayTunHolder.currentEpoch() > retryEpoch) {
                stopService()
                return failed(
                    generation,
                    "the service published a child tunnel while the engine was asked for one",
                )
            }
        }
        if (!stillCurrent(generation)) {
            runCatching { ServiceState.requestStop() }
            return stale(generation, "service start")
        }

        // 3. The child, when the tunnel is the child's: it alone can acknowledge reading it.
        if (owner == PortalOwner.Xray) {
            return startChildLocked(generation, config, why)
        }
        // 4. The engine answered by taking the descriptor in `Core.startTun`; publish it —
        // but only when there is a runtime to have taken it. A service that came up and then
        // carried nothing is not `Active`, and a green tile over a dead tunnel is the one lie
        // this record cannot afford.
        if (ServiceController.runtime == null) {
            stopService()
            return failed(generation, "the engine did not take the tunnel")
        }
        val epoch = PortalRuntimeState.currentFdEpoch()
        PortalRuntimeState.publish(PortalRuntime.Active(generation, PortalOwner.Mihomo, epoch), why)
        GlobalState.log("$TAG phase=Active owner=Mihomo generation=$generation fdEpoch=$epoch result=ok")
        return PortalOutcome(ok = true, runtime = PortalRuntimeState.current())
    }

    private suspend fun startChildLocked(
        generation: Long,
        config: String?,
        why: String,
    ): PortalOutcome {
        // The core does not need Flutter to exist: the process keeps one instance, created
        // headless by whoever asks first (the shade's tile can arrive before any engine) and
        // adopted by the engine when the app opens. This is the same object either way, so the
        // tile and the app's button hold the same tunnel, not two copies of one.
        val gateway = child ?: runCatching {
            if (!XrayPlugin.available()) return@runCatching null
            XrayPlugin.obtain().also { attachChild(it) }
        }.getOrNull()
            ?: return failed(generation, "this build has no portal core for the tunnel")
        // A caller that carries a document is the app itself; one that does not is the tile, and
        // the builder it would ask may be a Flutter engine that is not running. The last document
        // a run started on is the honest answer there — it is the node the owner last used.
        val document = config
            ?: configSource?.invoke()?.takeIf { it.isNotBlank() }
            ?: savedDocument()
        if (document.isNullOrBlank()) {
            closeServiceAfterFailure()
            return failed(generation, "no node document to start the portal core on")
        }
        if (!stillCurrent(generation)) {
            closeServiceAfterFailure()
            return stale(generation, "child start")
        }
        // The service publishes the child's tunnel when it establishes, and a service already
        // running for the engine never establishes a second one — the switch then found an empty
        // slot and reported "the portal has no open tunnel" over a VPN that was perfectly up.
        // With nothing in hand the service is restarted with the child as its reader, which is
        // what publishes a tunnel at all.
        ServiceState.pointTunnelAt(child = true)
        if (XrayTunHolder.peek() == null) {
            runCatching { ServiceState.requestStop().await() }
                .onFailure { GlobalState.log("$TAG the service did not stop: ${it.message}") }
            if (!startService(generation, PortalOwner.Xray)) {
                closeServiceAfterFailure()
                return failed(generation, "the service did not start for the portal core")
            }
        }
        GlobalState.log("$TAG phase=Starting owner=Xray step=child generation=$generation")
        // Remembered before the start, not after: a core that refuses still names the document a
        // later no-Flutter start would have to try, and a start that fails is not a reason to
        // forget which node the owner picked.
        rememberDocument(document)
        val started = gateway.start(document)
        if (!started.ok) {
            // A core that refused has already let the tunnel go; the service must not stay
            // up over an interface nothing reads.
            closeServiceAfterFailure()
            if (started.cancelled) {
                GlobalState.log("$TAG phase=Failed owner=Xray generation=$generation cancelled")
                return PortalOutcome(ok = false, cancelled = true, reason = started.reason)
            }
            return failed(generation, started.reason)
        }
        if (!stillCurrent(generation)) {
            gateway.stop()
            closeServiceAfterFailure()
            return stale(generation, "child acknowledgement")
        }
        PortalRuntimeState.publish(
            PortalRuntime.Active(generation, PortalOwner.Xray, started.epoch),
            why,
        )
        GlobalState.log(
            "$TAG phase=Active owner=Xray generation=$generation fdEpoch=${started.epoch} result=ok",
        )
        return PortalOutcome(ok = true, runtime = PortalRuntimeState.current())
    }

    /** Stops whoever holds the tunnel. `null` when there was nobody to stop. */
    private suspend fun releaseLocked(
        generation: Long,
        seen: PortalRuntime,
        why: String,
    ): PortalOutcome? {
        val previous = seen.owner
        if (previous == null || (!seen.isLive && seen !is PortalRuntime.Failed)) return null
        PortalRuntimeState.publish(PortalRuntime.Stopping(generation, previous), why)
        GlobalState.log("$TAG phase=Stopping owner=${previous.label} generation=$generation")
        if (previous == PortalOwner.Xray || child?.running == true) {
            val stopped = child?.stop() ?: PortalChildStop(ok = true)
            if (!stopped.ok) {
                return failed(generation, "the portal core did not stop: ${stopped.reason}")
            }
            GlobalState.log("$TAG phase=Stopping owner=Xray generation=$generation xraystop=ok")
        }
        if (ServiceController.runtime != null && !stopService()) {
            return failed(generation, "the service did not stop")
        }
        return null
    }

    private suspend fun closeLocked(reason: String): PortalOutcome {
        val seen = PortalRuntimeState.current()
        val generation = PortalRuntimeState.nextGeneration()
        if (seen.isLive && seen.owner != null) {
            PortalRuntimeState.publish(PortalRuntime.Stopping(generation, seen.owner!!), reason)
            GlobalState.log(
                "$TAG phase=Stopping owner=${seen.owner!!.label} generation=$generation reason=$reason",
            )
        }
        var ok = true
        var problem = ""
        if (seen.owner == PortalOwner.Xray || child?.running == true) {
            val stopped = child?.stop() ?: PortalChildStop(ok = true)
            if (!stopped.ok) {
                ok = false
                problem = "the portal core did not stop: ${stopped.reason}"
            }
        }
        if (ServiceController.runtime != null && !stopService()) {
            ok = false
            if (problem.isEmpty()) problem = "the service did not stop"
        }
        if (!ok) return failed(generation, problem)
        PortalRuntimeState.publish(PortalRuntime.Off(generation), reason)
        GlobalState.log("$TAG phase=Off generation=$generation result=ok reason=$reason")
        return PortalOutcome(ok = true, runtime = PortalRuntimeState.current())
    }

    private suspend fun startService(generation: Long, owner: PortalOwner): Boolean {
        // The service reads its options from the shared state that the app writes and the
        // machine holds in memory. A start that did not come from Flutter — the shade's tile,
        // a shortcut, a boot — has nothing in memory yet, and without this line the request is
        // refused as if the app had no profile. The same state is what the 0.01a tile path
        // loaded before asking; here it is loaded for every entry, once, before the ask.
        // Only a start with nothing in hand needs the file: with Flutter attached the machine
        // already holds the options Dart just wrote, and loading over them would bring back the
        // mode the disk had a moment ago — the service would then build the other core's tunnel
        // and the engine start would be refused as a mismatch.
        if (!ServiceState.hasSharedState) {
            runCatching { ServiceState.syncSharedState(AndroidServiceStateHost.loadSharedState()) }
                .onFailure { GlobalState.log("$TAG cannot load the shared state: ${it.message}") }
        }
        // The tunnel's reader is the owner being started — after the load, never before it: the
        // file may name the other core, and pointing first only to be overwritten by the load is
        // how the service came to establish the child's tunnel under an engine start.
        ServiceState.pointTunnelAt(child = owner != PortalOwner.Mihomo)
        GlobalState.log(
            "$TAG generation=$generation tunnel reader=${if (owner == PortalOwner.Mihomo) "engine" else "child"}",
        )
        // The engine must be configured before a tunnel is handed to it: its config lives in
        // memory and is normally written by Dart, which a start from the shade does not have.
        // Without this the service comes up carrying nothing, and calling that `Active` is the
        // false record this whole path exists to avoid.
        if (owner == PortalOwner.Mihomo && ServiceController.runtime == null) {
            val ready = runCatching { ServiceState.prepareCore() }.getOrDefault(false)
            GlobalState.log("$TAG generation=$generation engine prepared=$ready")
            if (!ready) return false
        }
        val answered = ServiceState.requestStart().await()
        GlobalState.log(
            "$TAG generation=$generation step=service start=$answered " +
                "engine=${ServiceController.runtime != null}",
        )
        return answered
    }

    // The stop is the service's own answer: what it returns is whether the transition that
    // was asked for is still the newest one, and the record follows the tunnel being gone.
    private suspend fun stopService(): Boolean {
        val answered = ServiceState.requestStop().await()
        GlobalState.log("$TAG step=service stop=$answered engine-off=${ServiceController.runtime == null}")
        return answered
    }

    private suspend fun closeServiceAfterFailure() {
        runCatching { stopService() }
            .onFailure { GlobalState.log("$TAG unable to close the service after a failure: $it") }
    }

    private fun stillCurrent(generation: Long): Boolean = PortalRuntimeState.isCurrent(generation)

    private fun stale(generation: Long, step: String): PortalOutcome {
        GlobalState.log(
            "$TAG generation=$generation step=$step result=stale " +
                "(now ${PortalRuntimeState.current().describe()})",
        )
        return PortalOutcome(
            ok = false,
            cancelled = true,
            reason = "a newer command took the portal during $step",
        )
    }

    private fun failed(generation: Long, reason: String): PortalOutcome {
        PortalRuntimeState.publish(PortalRuntime.Failed(generation, reason), "failed")
        GlobalState.log("$TAG generation=$generation phase=Failed reason=$reason")
        return PortalOutcome(ok = false, reason = reason)
    }
}
