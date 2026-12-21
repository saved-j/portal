package com.follow.clashx.service.modules

import android.os.SystemClock

internal data class NotificationStatsDisplay(
    val format: String,
    val base: Long,
    val started: Boolean,
)

/// Builds the Chronometer display for the stats row. Chronometer counts from an
/// elapsedRealtime base, while the service records its start in wall-clock millis; subtracting
/// the elapsed duration translates between the two. A stopped run keeps the traffic line and
/// stops the timer. The format uses %s, which Chronometer replaces with MM:SS or H:MM:SS.
internal fun notificationStatsDisplay(
    stats: String,
    startedAtMillis: Long,
    wallNowMillis: Long = System.currentTimeMillis(),
    elapsedNowMillis: Long = SystemClock.elapsedRealtime(),
): NotificationStatsDisplay {
    // Older builds persisted uptime inside stats; a tile-only start can read it before Dart.
    val traffic = stats.substringBefore(" · ⏱ ")
    if (startedAtMillis <= 0L) {
        return NotificationStatsDisplay(format = traffic, base = 0L, started = false)
    }
    val elapsed = (wallNowMillis - startedAtMillis).coerceAtLeast(0L)
    val base = (elapsedNowMillis - elapsed).coerceAtLeast(0L)
    val format = if (traffic.isEmpty()) "⏱ %s" else "$traffic · ⏱ %s"
    return NotificationStatsDisplay(format = format, base = base, started = true)
}
