package com.follow.clashx

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Bundle
import android.os.PowerManager
import com.follow.clashx.common.registerReceiverCompat
import com.follow.clashx.plugins.AppPlugin
import com.follow.clashx.plugins.BatteryPlugin
import com.follow.clashx.plugins.PortalRuntimePlugin
import com.follow.clashx.plugins.ServicePlugin
import com.follow.clashx.plugins.TilePlugin
import com.follow.clashx.plugins.XrayPlugin
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private val spaceTilt by lazy { SpaceTilt(this) }
    private val highRefreshRate by lazy { HighRefreshRate(this) }
    private val refresh = ActivityRefreshGate { visible ->
        if (visible) {
            spaceTilt.resume()
            highRefreshRate.pin()
        } else {
            spaceTilt.pause()
            highRefreshRate.release()
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        Haptics.applyTo(this)
        if (savedInstanceState == null) {
            Haptics.rise(this, LAUNCH_RISE_MS)
        }
    }

    private var resumed = false
    private val screen = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) = syncRefresh()
    }

    private fun syncRefresh(focused: Boolean = hasWindowFocus()) {
        val interactive = resumed && (getSystemService(POWER_SERVICE) as PowerManager).isInteractive
        refresh.update(resumed, focused, interactive)
    }

    override fun onResume() {
        super.onResume()
        resumed = true
        registerReceiverCompat(screen, IntentFilter().apply {
            addAction(Intent.ACTION_SCREEN_ON)
            addAction(Intent.ACTION_SCREEN_OFF)
        })
        syncRefresh()
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        syncRefresh(hasFocus)
    }

    override fun onPause() {
        resumed = false
        syncRefresh()
        unregisterReceiver(screen)
        super.onPause()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        spaceTilt.attach(flutterEngine.dartExecutor.binaryMessenger)
        flutterEngine.plugins.add(AppPlugin())
        flutterEngine.plugins.add(BatteryPlugin())
        flutterEngine.plugins.add(ServicePlugin())
        flutterEngine.plugins.add(PortalRuntimePlugin())
        flutterEngine.plugins.add(TilePlugin())
        flutterEngine.plugins.add(XrayPlugin.obtain())
        ServiceState.attachFlutterEngine(flutterEngine)
        flutterEngine.addEngineLifecycleListener(stopVibrationOnRestart)
    }

    // A hot restart drops the Dart side mid-hold without letting it stop the motor.
    private val stopVibrationOnRestart = object : FlutterEngine.EngineLifecycleListener {
        override fun onPreEngineRestart() = Haptics.stop(this@MainActivity)

        override fun onEngineWillDestroy() = Unit
    }

    override fun onDestroy() {
        spaceTilt.close()
        flutterEngine?.removeEngineLifecycleListener(stopVibrationOnRestart)
        flutterEngine?.let(ServiceState::detachFlutterEngine)
        super.onDestroy()
    }
}

internal class ActivityRefreshGate(private val change: (Boolean) -> Unit) {
    private var active = false

    fun update(resumed: Boolean, focused: Boolean, interactive: Boolean) {
        val next = resumed && focused && interactive
        if (next == active) return
        active = next
        change(active)
    }
}

private const val LAUNCH_RISE_MS = 600L

