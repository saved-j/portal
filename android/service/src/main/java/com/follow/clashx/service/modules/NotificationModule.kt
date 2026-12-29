package com.follow.clashx.service.modules

import android.app.Notification.FOREGROUND_SERVICE_IMMEDIATE
import android.app.NotificationManager
import android.app.Service
import android.app.Service.STOP_FOREGROUND_REMOVE
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.PowerManager
import android.view.View
import android.widget.RemoteViews
import androidx.core.app.NotificationCompat
import com.follow.clashx.common.Components
import com.follow.clashx.common.GlobalState
import com.follow.clashx.common.BroadcastAction
import com.follow.clashx.common.QuickAction
import com.follow.clashx.common.ensureNotificationChannel
import com.follow.clashx.common.quickIntent
import com.follow.clashx.common.receiveBroadcastFlow
import com.follow.clashx.common.startForeground
import com.follow.clashx.common.toPendingBroadcast
import com.follow.clashx.common.toPendingIntent
import com.follow.clashx.service.R
import com.follow.clashx.service.ServiceConfig
import com.follow.clashx.service.models.NotificationParams
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.merge
import kotlinx.coroutines.flow.onStart
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch

internal class NotificationModule(
    private val service: Service,
    private val scope: CoroutineScope,
) : ServiceModule {
    override fun start() {
        service.ensureNotificationChannel()
        val power = service.getSystemService(Context.POWER_SERVICE) as PowerManager
        val initial = ServiceConfig.notificationParams.value
        val gate = NotificationRefreshGate(initial, power.isInteractive)
        update(initial)
        scope.launch {
            // Some ROMs, vivo's among them, drop updates posted behind the
            // keyguard, so unlocking posts once more. SystemUI, an app, sends
            // USER_PRESENT, which a receiver that is not exported never gets;
            // the action is protected. The screen actions are protected too.
            val screen = service.receiveBroadcastFlow(exported = true) {
                addAction(Intent.ACTION_USER_PRESENT)
                addAction(Intent.ACTION_SCREEN_ON)
                addAction(Intent.ACTION_SCREEN_OFF)
            }.map { intent ->
                if (intent.action == Intent.ACTION_USER_PRESENT && power.isInteractive) {
                    NotificationRefreshEvent.Unlock
                } else {
                    NotificationRefreshEvent.Screen(power.isInteractive)
                }
            }.onStart { emit(NotificationRefreshEvent.Screen(power.isInteractive)) }
            val params = ServiceConfig.notificationParams.map { NotificationRefreshEvent.Params }
            // Cancellation unregisters the receiver and drops any pending counters.
            merge(screen, params).collectLatest { event ->
                when (event) {
                    is NotificationRefreshEvent.Screen -> ServiceConfig.setNotificationInteractive(event.interactive)
                    NotificationRefreshEvent.Unlock -> ServiceConfig.setNotificationInteractive(true)
                    NotificationRefreshEvent.Params -> Unit
                }
                val display = gate.refresh(event) { ServiceConfig.notificationParams.value }
                if (display != null) update(display, forceFull = event == NotificationRefreshEvent.Unlock)
            }
        }
    }

    private val notificationBuilder: NotificationCompat.Builder by lazy {
        val intent = Intent().setComponent(Components.mainActivity)

        NotificationCompat.Builder(
            service,
            GlobalState.NOTIFICATION_CHANNEL,
        ).apply {
            setSmallIcon(R.drawable.ic_service)
            setContentIntent(intent.toPendingIntent)
            setPriority(NotificationCompat.PRIORITY_LOW)
            setCategory(NotificationCompat.CATEGORY_SERVICE)
            setOngoing(true)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                foregroundServiceBehavior = FOREGROUND_SERVICE_IMMEDIATE
            }
            setShowWhen(true)
            setOnlyAlertOnce(true)
        }
    }

    private val stopIntent by lazy { QuickAction.STOP.quickIntent.toPendingIntent }

    // The test button is a broadcast, not an activity, so tapping it never brings the app
    // to the foreground — the ping just runs in the service.
    private val pingIntent by lazy { BroadcastAction.PING.toPendingBroadcast }

    // Kept for old view parameters; the receiver now treats this intent as PING too.
    private val nextIntent by lazy { BroadcastAction.NEXT_SERVER.toPendingBroadcast }

    // A stats refresh reuses the selected filter's cached bitmap (R-075).
    private val iconCache = IconBitmapCache { src -> decodeRasterIcon(src) }
    private var displayedParams: NotificationParams? = null

    private fun update(params: NotificationParams, forceFull: Boolean = false) {
        val previous = displayedParams
        val contentOnly = !forceFull && previous != null &&
            notificationUpdateKind(previous, params) == NotificationUpdateKind.CONTENT
        // SystemUI can reinflate instead of reapplying a RemoteViews. Even an in-place
        // notify must carry Stop/Test labels and PendingIntents, not rely on the old view.
        // The collapsed card and the expanded shade draw the same two lines — FILTER, then
        // SERVER — each on its own row. The profile name is gone: on a phone at an accessibility
        // font scale it took the whole first line and the route overflowed its single row.
        val expanded = RemoteViews(service.packageName, R.layout.notification_portal).apply {
            setTextViewText(R.id.notif_filter, params.filter)
            setViewVisibility(
                R.id.notif_filter,
                if (params.filter.isNotEmpty()) View.VISIBLE else View.GONE,
            )
            setTextViewText(R.id.notif_info, params.detail)
            setViewVisibility(
                R.id.notif_info,
                if (params.detail.isNotEmpty()) View.VISIBLE else View.GONE,
            )
            setTextViewText(R.id.notif_server, params.server)
            setViewVisibility(
                R.id.notif_server,
                if (params.server.isNotEmpty()) View.VISIBLE else View.GONE,
            )
            // A flagless selected filter shows its own icon when the native layer can decode a
            // raster data URI, and keeps the generic funnel as the fallback (R-075). Never a
            // first letter, never the subscription URL.
            applyFilterIcon(R.id.notif_filter_icon, params)
            setTextViewText(R.id.notif_latency, if (params.pingError.isNotEmpty()) params.pingError else params.latency)
            if (params.pingError.isNotEmpty()) {
                setTextColor(R.id.notif_latency, PING_ERROR_COLOR)
            } else if (previous?.pingError?.isNotEmpty() == true) {
                val colors = service.theme.obtainStyledAttributes(intArrayOf(android.R.attr.textColorPrimary))
                try {
                    setTextColor(R.id.notif_latency, colors.getColor(0, 0xFFFFFFFF.toInt()))
                } finally {
                    colors.recycle()
                }
            }
            setViewVisibility(
                R.id.notif_latency,
                if (params.pingError.isNotEmpty() || params.latency.isNotEmpty()) View.VISIBLE else View.GONE,
            )
            val stats = notificationStatsDisplay(params.stats, params.startedAtMillis)
            setChronometer(R.id.notif_stats, stats.base, stats.format, stats.started)
            setViewVisibility(
                R.id.notif_stats,
                if (stats.format.isNotEmpty()) View.VISIBLE else View.GONE,
            )
            setTextViewText(R.id.notif_stop, params.stopText)
            setTextColor(R.id.notif_stop, STOP_COLOR)
            setOnClickPendingIntent(R.id.notif_stop, stopIntent)
            setViewVisibility(
                R.id.notif_stop,
                if (params.showStopAction) View.VISIBLE else View.GONE,
            )
            setTextViewText(R.id.notif_ping, params.pingText)
            setTextColor(R.id.notif_ping, PING_COLOR)
            setOnClickPendingIntent(
                R.id.notif_ping,
                if (params.nextAction) nextIntent else pingIntent,
            )
            setViewVisibility(
                R.id.notif_ping,
                if (params.showPing && !params.pingInFlight) View.VISIBLE else View.GONE,
            )
            // While the Test's native request is pending the label yields to a small spinner,
            // then comes back on success, error and timeout (R-083).
            setViewVisibility(
                R.id.notif_ping_progress,
                if (params.showPing && params.pingInFlight) View.VISIBLE else View.GONE,
            )
        }
        val collapsed = RemoteViews(service.packageName, R.layout.notification_portal_compact).apply {
            setTextViewText(R.id.notif_compact_filter, params.filter)
            setViewVisibility(
                R.id.notif_compact_filter,
                if (params.filter.isNotEmpty()) View.VISIBLE else View.GONE,
            )
            applyFilterIcon(R.id.notif_compact_filter_icon, params)
            setTextViewText(R.id.notif_compact_server, params.server)
            setViewVisibility(
                R.id.notif_compact_server,
                if (params.server.isNotEmpty()) View.VISIBLE else View.GONE,
            )
            // Two empty lines would leave a blank card; the app name is a label, not a profile.
            if (params.filter.isEmpty() && params.server.isEmpty()) {
                setTextViewText(R.id.notif_compact_server, APP_NAME)
                setViewVisibility(R.id.notif_compact_server, View.VISIBLE)
            }
        }
        val notification = with(notificationBuilder) {
            setContentTitle(params.filter.ifEmpty { APP_NAME })
            setContentText(params.server)
            setCustomContentView(collapsed)
            setCustomBigContentView(expanded)
            clearActions()
            build()
        }
        if (!scope.isActive) return
        if (contentOnly) {
            val manager = service.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.notify(GlobalState.NOTIFICATION_ID, notification)
        } else {
            service.startForeground(notification)
        }
        displayedParams = params
    }

    private fun RemoteViews.applyFilterIcon(iconId: Int, params: NotificationParams) {
        setViewVisibility(iconId, if (params.showFilterIcon) View.VISIBLE else View.GONE)
        if (!params.showFilterIcon) return
        val iconBitmap = iconCache.resolve(params.filterIcon)
        if (iconBitmap != null) {
            setImageViewBitmap(iconId, iconBitmap)
        } else {
            setImageViewResource(iconId, R.drawable.ic_filter)
        }
    }

    @Suppress("DEPRECATION")
    override fun stop() {
        ServiceConfig.setNotificationInteractive(false)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            service.stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            service.stopForeground(true)
        }
    }

    private companion object {
        const val APP_NAME = "FlClashX"
        val STOP_COLOR = 0xFFFF6E6E.toInt()
        val PING_COLOR = 0xFFFFC107.toInt()
        val PING_ERROR_COLOR = 0xFFFF6E6E.toInt()
    }
}
