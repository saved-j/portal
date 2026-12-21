package com.follow.clashx.service.models

data class NotificationParams(
    /// The selected filter's line — its flag and name, or '' in the simple portal. The profile
    /// name never goes into the notification: at an accessibility font scale it took the whole
    /// first line and the route was unreadable, so the filter and the route get a line each.
    val filter: String = "",
    /// The route line under the filter (the xray node in the simple portal), never the filter
    /// again and never a subscription URL.
    val server: String = "",
    val stopText: String = "STOP",
    val showStopAction: Boolean = true,
    val pingText: String = "PING",
    val showPing: Boolean = false,
    /// True in the simple portal: the shade's button cycles the xray node instead of pinging.
    val nextAction: Boolean = false,
    /// The localized failure line the shade shows after a failed Test; '' means no failure.
    val pingError: String = "",
    /// True while the shade's Test awaits its native answer: the expanded view swaps the Test
    /// label for a circular progress, and a repeat tap is refused before any second request.
    val pingInFlight: Boolean = false,
    val latency: String = "",
    val detail: String = "",
    val stats: String = "",
    /// Wall-clock service start in milliseconds, or 0 while no run is active. The native
    /// notification turns it into a Chronometer base so its elapsed timer ticks without Dart.
    val startedAtMillis: Long = 0L,
    /// True when the selected filter has no flag of its own: the shade draws the generic
    /// filter icon instead of a leading flag or a bare first letter.
    val showFilterIcon: Boolean = false,
    /// The selected filter's own icon source (remote URL, raster/SVG data URI), or '' when it
    /// has none. The shade renders it in place of the generic funnel when it can decode it.
    val filterIcon: String = "",
)
