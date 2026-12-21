package com.follow.clashx

import com.follow.clashx.core.Core
import com.follow.clashx.models.SharedState
import com.google.gson.JsonElement
import com.google.gson.JsonObject
import com.google.gson.JsonParser

internal data class NativeCoreScope(
    val generation: Long,
    val profileId: Long?,
    val historyScope: String,
)

internal sealed interface NativeFreshnessEvent {
    val scope: NativeCoreScope

    data class Scope(override val scope: NativeCoreScope) : NativeFreshnessEvent

    data class Route(
        override val scope: NativeCoreScope,
        val picks: Map<String, String>,
    ) : NativeFreshnessEvent

    data class Measure(
        override val scope: NativeCoreScope,
        val name: String,
        val delay: Int,
        val ok: Boolean,
        val recordId: String,
    ) : NativeFreshnessEvent
}

private fun JsonElement?.primitiveString(): String? =
    this?.takeIf { it.isJsonPrimitive && it.asJsonPrimitive.isString }
        ?.let { runCatching { it.asString }.getOrNull() }

private fun JsonElement?.primitiveLong(): Long? =
    this?.takeIf { it.isJsonPrimitive && it.asJsonPrimitive.isNumber }
        ?.let { runCatching { it.asLong }.getOrNull() }

private fun JsonElement?.primitiveInt(): Int? =
    this?.takeIf { it.isJsonPrimitive && it.asJsonPrimitive.isNumber }
        ?.let { runCatching { it.asInt }.getOrNull() }

private fun JsonElement?.primitiveBoolean(): Boolean? =
    this?.takeIf { it.isJsonPrimitive && it.asJsonPrimitive.isBoolean }
        ?.let { runCatching { it.asBoolean }.getOrNull() }

/** Parses one compact native payload without letting a malformed field escape. */
internal object NativeNotificationParser {
    fun parse(payload: ByteArray): List<NativeFreshnessEvent>? {
        val root = runCatching {
            JsonParser.parseString(payload.toString(Charsets.UTF_8)).asJsonObject
        }.getOrNull() ?: return null
        val generation = root.get("generation").primitiveLong() ?: return null
        val profile = root.get("profile").primitiveLong()
        val historyScope = root.get("scope").primitiveString().orEmpty()
        val scope = NativeCoreScope(generation, profile, historyScope)
        val array = root.get("events")?.takeIf { it.isJsonArray }?.asJsonArray ?: return null
        val events = mutableListOf<NativeFreshnessEvent>()
        for (element in array) {
            val event = element as? JsonObject ?: continue
            val kind = event.get("kind").primitiveString() ?: continue
            when (kind) {
                "scope" -> events += NativeFreshnessEvent.Scope(scope)
                "route" -> {
                    val picksObject = event.get("picks")
                        ?.takeIf { it.isJsonObject }
                        ?.asJsonObject
                        ?: continue
                    val picks = mutableMapOf<String, String>()
                    for ((name, value) in picksObject.entrySet()) {
                        val leaf = value.primitiveString() ?: continue
                        picks[name] = leaf
                    }
                    events += NativeFreshnessEvent.Route(scope, picks)
                }

                "measure" -> {
                    val name = event.get("name").primitiveString() ?: continue
                    if (name.isEmpty()) continue
                    val delayElement = event.get("delay")
                    val delay = if (delayElement == null) 0 else delayElement.primitiveInt() ?: continue
                    val ok = event.get("ok").primitiveBoolean() ?: false
                    val recordId = event.get("record").primitiveString().orEmpty()
                    events += NativeFreshnessEvent.Measure(scope, name, delay, ok, recordId)
                }
            }
        }
        return events
    }
}

internal data class NativeScopeDecision(
    val accepted: Boolean,
    val clearPing: Boolean = false,
)

internal data class NativeMeasurementOutcome(
    val state: SharedState,
    val accepted: Boolean,
    val errorText: String? = null,
    val persistedLatency: String? = null,
)

internal data class NativePingIdentity(
    val runGeneration: Long,
    val scopeGeneration: Long?,
    val scopeProfileId: Long?,
    val historyScope: String?,
    val routeGeneration: Long,
)

internal data class NativeSubscription(
    val group: String = "",
    val leaf: String = "",
    val testUrl: String = "",
)

internal fun selectedLeafOf(state: SharedState): String? {
    if (state.nextAction) {
        val line = state.currentServer.trim()
        if (line.isEmpty()) return state.pingServers.firstOrNull()?.takeIf { it.isNotBlank() }
        return leafFromServerLine(line)
    }
    state.pingServers.singleOrNull()?.takeIf { it.isNotBlank() }?.let { return it }
    return leafFromServerLine(state.currentServer)
}

private fun leafFromServerLine(line: String): String? {
    val trimmed = line.trim()
    if (trimmed.isEmpty()) return null
    val separator = trimmed.lastIndexOf(" - ")
    if (separator >= 0) {
        return trimmed.substring(separator + 3).trim().takeIf { it.isNotEmpty() }
    }
    return trimmed.takeIf { it.isNotEmpty() }
}

internal fun nativeSubscriptionOf(state: SharedState, fallbackTestUrl: String = ""): NativeSubscription {
    val testUrl = state.setupParams?.testUrl?.trim().orEmpty().ifEmpty { fallbackTestUrl }
    return NativeSubscription(
        group = state.pingGroup.trim(),
        leaf = selectedLeafOf(state).orEmpty().trim(),
        testUrl = testUrl,
    )
}

/**
 * Native notification ownership for Mihomo measurements and committed routes.
 *
 * The identity rules are numeric: a Flutter snapshot is accepted for route and
 * ping only when its explicit route/profile/state revision proves it is newer,
 * or while no native mutation has superseded the accepted Dart snapshot. An old
 * snapshot can never overwrite a newer native route or reading, and a genuinely
 * new selection or profile is accepted even when its server name is identical.
 *
 * Xray's child core has no automatic observatory surfaced to this bridge, so this
 * class does not claim automatic Xray freshness: simple-portal node changes and
 * manual child/coordinator results continue through their existing native paths
 * and are only committed with their own explicit run/route identity.
 */
internal class NativeNotificationFreshness {
    private var scope: NativeCoreScope? = null
    private val seenRecords = LinkedHashSet<String>()
    private var lastDartProfileId: Long? = null
    private var lastDartRouteRevision: Long? = null
    private var lastDartStateRevision: Long? = null
    private var currentProfileId: Long? = null
    private var nativeMutatedSinceDart = false
    private var runGeneration = 0L
    private var routeGeneration = 0L
    internal var lastAcceptedRecordId: String? = null
        private set

    fun resetForRun() {
        scope = null
        seenRecords.clear()
        lastAcceptedRecordId = null
        runGeneration++
        routeGeneration++
        nativeMutatedSinceDart = true
    }

    fun acceptScope(incoming: NativeCoreScope): NativeScopeDecision {
        val previous = scope
        if (previous == null) {
            scope = incoming
            incoming.profileId?.let { currentProfileId = it }
            return NativeScopeDecision(accepted = true)
        }
        if (incoming.generation < previous.generation) {
            return NativeScopeDecision(accepted = false)
        }
        if (incoming == previous) {
            return NativeScopeDecision(accepted = true)
        }
        scope = incoming
        incoming.profileId?.let { currentProfileId = it }
        // Any new apply/run scope, including the same profile, drops the old
        // record cache/dedupe and invalidates in-flight readings and pings.
        seenRecords.clear()
        lastAcceptedRecordId = null
        routeGeneration++
        nativeMutatedSinceDart = true
        return NativeScopeDecision(accepted = true, clearPing = true)
    }

    fun clearForScopeChange(current: SharedState): SharedState {
        nativeMutatedSinceDart = true
        return current.copy(latency = "")
    }

    fun mergeDartSharedState(current: SharedState, incoming: SharedState): SharedState {
        val routeRevision = incoming.routeRevision
        val stateRevision = incoming.stateRevision
        val profileId = incoming.profileId
        val versioned = routeRevision != null || stateRevision != null || profileId != null
        if (!versioned) {
            // Unversioned legacy snapshot: it can seed the initial state but may
            // never overwrite a route/ping that native measurement already owns.
            if (nativeMutatedSinceDart) return staleDartMerge(current, incoming)
            currentProfileId = profileId ?: currentProfileId
            return incoming
        }

        val previousRoute = lastDartRouteRevision
        val previousState = lastDartStateRevision
        val previousProfile = lastDartProfileId
        val hasDartBaseline = previousRoute != null || previousState != null || previousProfile != null
        if (!hasDartBaseline && nativeMutatedSinceDart) {
            // Native already owns a route/reading and no Dart identity was ever
            // accepted; this snapshot cannot be proven newer than it. Record the
            // identity it carried so a later, genuinely newer UI selection can
            // still be ordered after it.
            lastDartRouteRevision = routeRevision ?: lastDartRouteRevision
            lastDartStateRevision = stateRevision ?: lastDartStateRevision
            lastDartProfileId = profileId ?: lastDartProfileId
            return staleDartMerge(current, incoming)
        }
        val routeAdvances = when {
            routeRevision == null -> false
            previousRoute == null -> true
            routeRevision > previousRoute -> true
            else -> false
        }
        val profileFirst = profileId != null && previousProfile == null && previousRoute == null
        val profileChanged = profileId != null && previousProfile != null && profileId != previousProfile
        val acceptsNewRoute = routeAdvances || profileFirst ||
            (profileChanged && (routeRevision ?: Long.MAX_VALUE) >= (previousRoute ?: Long.MIN_VALUE))
        val stateAdvances = stateRevision != null && (previousState == null || stateRevision > previousState)

        if (!acceptsNewRoute) {
            val sameRoute = (previousRoute == null || routeRevision == previousRoute) &&
                (profileId == null || previousProfile == null || profileId == previousProfile)
            if (!nativeMutatedSinceDart && sameRoute && stateAdvances) {
                lastDartStateRevision = stateRevision
                return incoming
            }
            return staleDartMerge(current, incoming)
        }

        lastDartRouteRevision = routeRevision ?: lastDartRouteRevision
        lastDartStateRevision = stateRevision ?: lastDartStateRevision
        lastDartProfileId = profileId ?: lastDartProfileId
        currentProfileId = profileId ?: currentProfileId ?: scope?.profileId
        routeGeneration++
        nativeMutatedSinceDart = false
        seenRecords.clear()
        lastAcceptedRecordId = null
        return incoming
    }

    private fun staleDartMerge(current: SharedState, incoming: SharedState): SharedState =
        incoming.copy(
            currentProfileName = current.currentProfileName,
            currentServer = current.currentServer,
            pingServers = current.pingServers,
            pingGroup = current.pingGroup,
            nextAction = current.nextAction,
            latency = current.latency,
            // Notification ownership must not block operational configuration
            // changes that arrive on the same displayed route.
            profileId = current.profileId,
            routeRevision = current.routeRevision,
            stateRevision = current.stateRevision,
        )

    fun recordNativeLatency(current: SharedState, line: String): SharedState {
        nativeMutatedSinceDart = true
        return current.copy(latency = line)
    }

    fun recordNativeFailure(current: SharedState): SharedState {
        nativeMutatedSinceDart = true
        return current.copy(latency = "")
    }

    fun markRecordSeen(recordId: String?) {
        val record = recordId?.trim().orEmpty()
        if (record.isEmpty()) return
        seenRecords.add(record)
        trimSeen()
    }

    fun commitServer(current: SharedState, selectedName: String): SharedState {
        val leaf = selectedName.trim()
        if (leaf.isEmpty()) return current
        val oldLine = current.currentServer
        val oldLeaf = selectedLeafOf(current)
        val newLine = when {
            oldLeaf != null && oldLeaf.isNotEmpty() && oldLine.endsWith(oldLeaf) ->
                oldLine.dropLast(oldLeaf.length) + leaf

            current.nextAction -> leaf
            oldLine.isBlank() -> leaf
            else -> oldLine
        }
        val changed = newLine != oldLine || leaf != oldLeaf
        if (changed) {
            routeGeneration++
            nativeMutatedSinceDart = true
            seenRecords.clear()
            lastAcceptedRecordId = null
        }
        val servers = if (current.nextAction || leaf.isEmpty()) {
            current.pingServers
        } else {
            listOf(leaf)
        }
        return current.copy(
            currentServer = if (newLine.isNotBlank()) newLine else current.currentServer,
            pingServers = servers,
            latency = "",
        )
    }

    fun applyRoutePicks(current: SharedState, picks: Map<String, String>): SharedState? {
        if (current.nextAction) return null
        val group = current.pingGroup.takeIf { it.isNotBlank() } ?: return null
        val leaf = picks[group]?.takeIf { it.isNotBlank() } ?: return null
        if (leaf == selectedLeafOf(current)) return null
        return commitServer(current, leaf)
    }

    fun applyMeasurement(
        current: SharedState,
        event: NativeFreshnessEvent.Measure,
        failureText: String,
    ): NativeMeasurementOutcome {
        val leaf = selectedLeafOf(current) ?: return NativeMeasurementOutcome(current, accepted = false)
        if (event.name != leaf) return NativeMeasurementOutcome(current, accepted = false)
        val record = event.recordId.trim()
        if (record.isNotEmpty() && !seenRecords.add(record)) {
            return NativeMeasurementOutcome(current, accepted = false)
        }
        if (record.isNotEmpty()) trimSeen()
        lastAcceptedRecordId = record.ifEmpty { null }
        return if (event.ok && event.delay > 0) {
            val line = "⚡ ${event.delay} ms"
            NativeMeasurementOutcome(
                state = recordNativeLatency(current, line),
                accepted = true,
                errorText = "",
                persistedLatency = line,
            )
        } else {
            NativeMeasurementOutcome(
                state = recordNativeFailure(current),
                accepted = true,
                errorText = failureText,
                persistedLatency = "",
            )
        }
    }

    fun pingIdentity(): NativePingIdentity = NativePingIdentity(
        runGeneration = runGeneration,
        scopeGeneration = scope?.generation,
        scopeProfileId = scope?.profileId,
        historyScope = scope?.historyScope,
        routeGeneration = routeGeneration,
    )

    fun isPingCompletionCurrent(
        identity: NativePingIdentity,
        targetLeaf: String,
        currentLeaf: String?,
    ): Boolean {
        if (identity.runGeneration != runGeneration) return false
        if (identity.scopeGeneration != scope?.generation) return false
        if (identity.scopeProfileId != scope?.profileId) return false
        if (identity.historyScope != scope?.historyScope) return false
        if (identity.routeGeneration == routeGeneration) return true
        // A URLTest re-pick performed by this same ping may have moved the route
        // to the leaf this result names; any other route/run change is stale.
        return targetLeaf.isNotEmpty() && targetLeaf == currentLeaf
    }

    private fun trimSeen() {
        while (seenRecords.size > MAX_SEEN_RECORDS) {
            val oldest = seenRecords.first()
            seenRecords.remove(oldest)
        }
    }

    private companion object {
        const val MAX_SEEN_RECORDS = 128
    }
}

internal interface NativeCoreBridge {
    fun bind(listener: (ByteArray) -> Unit)

    fun unbind()

    fun subscribe(subscription: NativeSubscription?)
}

private object CoreNativeBridge : NativeCoreBridge {
    override fun bind(listener: (ByteArray) -> Unit) = Core.updateNativeEventListener(listener)

    override fun unbind() = Core.updateNativeEventListener(null)

    override fun subscribe(subscription: NativeSubscription?) {
        if (subscription == null) {
            Core.setNativeSubscription("", "", "")
        } else {
            Core.setNativeSubscription(subscription.group, subscription.leaf, subscription.testUrl)
        }
    }
}

internal object NativeNotificationBridge {
    @Volatile
    internal var dispatcher: ((() -> Unit) -> Unit)? = null

    @Volatile
    internal var sink: ((List<NativeFreshnessEvent>) -> Unit)? = null

    @Volatile
    internal var core: NativeCoreBridge = CoreNativeBridge

    @Volatile
    private var installed = false

    @Volatile
    private var runToken = 0L

    private var subscription: NativeSubscription? = null

    val isInstalled: Boolean
        get() = installed

    fun installForMihomo(reason: String = "", onReset: () -> Unit = {}) {
        synchronized(this) {
            if (installed) return
            val token = runToken + 1
            runToken = token
            val bound = runCatching {
                core.bind { payload -> onPayloadForRun(payload, token) }
            }.isSuccess
            if (!bound) {
                runToken++
                return
            }
            installed = true
            runCatching { core.subscribe(subscription) }
        }
        // State publication may re-enter updateSubscription. Never hold this
        // monitor while acquiring ServiceStateMachine's monitor.
        onReset()
    }

    fun stopForMihomo(reason: String = "", onReset: () -> Unit = {}) {
        synchronized(this) {
            val wasInstalled = installed
            runToken++
            installed = false
            if (wasInstalled) {
                runCatching { core.unbind() }
            }
        }
        onReset()
    }

    @Synchronized
    fun updateSubscription(subscription: NativeSubscription?) {
        var next = subscription
        if (next != null && next.testUrl.isEmpty()) {
            val previous = this.subscription
            if (previous != null && previous.testUrl.isNotEmpty()) {
                next = next.copy(testUrl = previous.testUrl)
            }
        }
        if (this.subscription == next) return
        this.subscription = next
        if (!installed) return
        runCatching { core.subscribe(next) }
    }

    internal fun onPayloadForRun(payload: ByteArray, token: Long) {
        if (!installed || token != runToken) return
        deliverPayload(payload) { installed && token == runToken }
    }

    /** Direct parser/sink entry used by tests and legacy callers. */
    internal fun onPayload(payload: ByteArray) {
        deliverPayload(payload)
    }

    private fun deliverPayload(payload: ByteArray, isCurrent: () -> Boolean = { true }) {
        val events = runCatching { NativeNotificationParser.parse(payload) }.getOrNull() ?: return
        if (events.isEmpty()) return
        val target = sink ?: { parsed: List<NativeFreshnessEvent> ->
            ServiceState.onNativeEvents(parsed)
        }
        // Recheck ownership on delivery, not only before enqueueing: Android's
        // main queue can outlive a stop/restart of the native listener.
        val deliver: () -> Unit = { if (isCurrent()) runCatching { target(events) }; Unit }
        val custom = dispatcher
        if (custom != null) {
            custom(deliver)
            return
        }
        val main = android.os.Looper.getMainLooper()
        if (main == null || android.os.Looper.myLooper() === main) {
            deliver()
        } else {
            android.os.Handler(main).post(deliver)
        }
    }
}
