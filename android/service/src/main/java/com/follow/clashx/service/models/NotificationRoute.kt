package com.follow.clashx.service.models

/** The two lines the shade shows: the selected filter, then the route under it. */
data class NotificationRouteLines(
    val filter: String,
    val server: String,
)

/**
 * Splits the producer's single shade line (`"filter · route"`) into the two lines the
 * notification draws. The profile name is not part of that line and never reaches the shade:
 * on a phone at an accessibility font scale it took the whole first line and left the route
 * unreadable, so the filter and the route now get a line each.
 *
 * The simple portal has no filter, so its whole line is the server (the xray node). Only the
 * first separator splits: a route may itself contain `" · "`, and the remainder stays whole.
 */
object NotificationRoute {
    const val SEPARATOR = " · "

    fun split(line: String, isSimplePortal: Boolean): NotificationRouteLines {
        val raw = line.trim()
        if (isSimplePortal) return NotificationRouteLines(filter = "", server = raw)
        if (raw.isEmpty()) return NotificationRouteLines(filter = "", server = "")
        if (raw.startsWith("·")) {
            return NotificationRouteLines(filter = "", server = raw.removePrefix("·").trim())
        }
        val index = raw.indexOf(SEPARATOR)
        if (index < 0) return NotificationRouteLines(filter = raw, server = "")
        return NotificationRouteLines(
            filter = raw.substring(0, index).trim(),
            server = raw.substring(index + SEPARATOR.length).trim(),
        )
    }
}
