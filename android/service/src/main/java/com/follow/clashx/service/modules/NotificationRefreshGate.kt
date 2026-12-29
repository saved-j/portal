package com.follow.clashx.service.modules

import com.follow.clashx.service.models.NotificationParams
import kotlinx.coroutines.delay

internal enum class NotificationUpdateKind { FULL, CONTENT }

private fun NotificationParams.onlyStatsChanged(other: NotificationParams) =
    stats != other.stats && copy(stats = other.stats) == other

/** Counters and Simple-portal display changes reuse the existing foreground notification. */
internal fun notificationUpdateKind(before: NotificationParams, after: NotificationParams): NotificationUpdateKind =
    if (before.onlyStatsChanged(after) ||
        before.filter.isEmpty() && after.filter.isEmpty() &&
        before != after && before.copy(
            server = after.server,
            latency = after.latency,
            pingInFlight = after.pingInFlight,
            stats = after.stats,
            // Clearing a previous Test failure while changing servers is a route update,
            // not a reason to startForeground again. A new failure still takes the full path.
            pingError = if (before.server != after.server && after.pingError.isEmpty()) "" else before.pingError,
        ) == after
    ) NotificationUpdateKind.CONTENT else NotificationUpdateKind.FULL

internal sealed interface NotificationRefreshEvent {
    data object Params : NotificationRefreshEvent
    data class Screen(val interactive: Boolean) : NotificationRefreshEvent
    data object Unlock : NotificationRefreshEvent
}

/** One serialized collector per service. Only counters may wait; never a run, route or action. */
internal class NotificationRefreshGate(
    initial: NotificationParams,
    private var interactive: Boolean,
    private val nowMillis: () -> Long = { System.nanoTime() / 1_000_000L },
) {
    private var latest = initial
    private var posted = initial
    private var lastPost = nowMillis()
    private var pendingDelay = 0L
    private var unlockPending = true

    // Called with collectLatest: a new event or service stop cancels only the trailing wait.
    // Use a fixed deadline (not a debounce), so sustained traffic still reaches the shade.
    suspend fun refresh(event: NotificationRefreshEvent, current: () -> NotificationParams): NotificationParams? {
        val display = when (event) {
            NotificationRefreshEvent.Params -> onParams(current())
            is NotificationRefreshEvent.Screen -> onScreenChanged(event.interactive, current())
            NotificationRefreshEvent.Unlock -> onUnlock(current())
        }
        if (display != null || pendingDelay == 0L) return display
        delay(pendingDelay)
        return onParams(current())
    }

    fun onParams(params: NotificationParams): NotificationParams? {
        latest = params
        pendingDelay = 0L
        val display = if (interactive || params.startedAtMillis != posted.startedAtMillis ||
            params.server != posted.server || params.filter != posted.filter
        ) {
            params
        } else {
            // Preserve the last visible result while applying all other status/action fields.
            params.copy(latency = posted.latency, pingError = posted.pingError, stats = posted.stats)
        }
        if (display == posted) return null
        if (display.onlyStatsChanged(posted)) {
            pendingDelay = (STATS_INTERVAL_MS - (nowMillis() - lastPost)).coerceAtLeast(0L)
            if (pendingDelay > 0) return null
        }
        return post(display)
    }

    fun onScreenChanged(isInteractive: Boolean, current: NotificationParams = latest): NotificationParams? {
        if (!isInteractive) unlockPending = true
        val waking = !interactive && isInteractive
        interactive = isInteractive
        if (waking && current != posted) return post(current)
        return onParams(current)
    }

    // Keep the existing unlock repost for ROMs that drop keyguard notification updates.
    fun onUnlock(current: NotificationParams = latest): NotificationParams? {
        if (!unlockPending) return onParams(current)
        unlockPending = false
        interactive = true
        return post(current)
    }

    private fun post(display: NotificationParams): NotificationParams {
        posted = display
        if (interactive) latest = display
        lastPost = nowMillis()
        pendingDelay = 0L
        return display
    }

    private companion object {
        const val STATS_INTERVAL_MS = 10_000L
    }
}
