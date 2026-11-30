package com.follow.clashx

import com.follow.clashx.plugins.ServicePlugin
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.BinaryMessenger
import java.nio.ByteBuffer
import org.junit.After
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test

private class RecordingMessenger : BinaryMessenger {
    val sent = mutableListOf<String>()

    override fun send(channel: String, message: ByteBuffer?) {
        sent += channel
    }

    override fun send(channel: String, message: ByteBuffer?, callback: BinaryMessenger.BinaryReply?) {
        sent += channel
    }

    override fun setMessageHandler(channel: String, handler: BinaryMessenger.BinaryMessageHandler?) {
    }

    override fun makeBackgroundTaskQueue(): BinaryMessenger.TaskQueue? = null

    override fun makeBackgroundTaskQueue(
        options: BinaryMessenger.TaskQueueOptions?,
    ): BinaryMessenger.TaskQueue? = null
}

/**
 * The shade's Test button prefers the app's own sweep (`notifyPingRequested`) and falls back to
 * the native sweep when no engine is attached. The fallback decision is only truthful if the
 * companion channel is dropped when the engine detaches, so that is what these tests pin.
 */
class ServicePluginPingTest {
    private val messenger = RecordingMessenger()

    @After
    fun reset() {
        ServicePlugin.appChannel = null
    }

    private fun binding(): FlutterPlugin.FlutterPluginBinding {
        val constructor = FlutterPlugin.FlutterPluginBinding::class.java.constructors
            .first { it.parameterCount == 7 }
        return constructor.newInstance(
            null,
            null,
            messenger,
            null,
            null,
            null,
            null,
        ) as FlutterPlugin.FlutterPluginBinding
    }

    @Test
    fun `the app channel is dropped when the engine detaches`() {
        val plugin = ServicePlugin()
        plugin.onAttachedToEngine(binding())

        assertNotNull("attach must publish the live channel", ServicePlugin.appChannel)

        plugin.onDetachedFromEngine(binding())

        assertNull("detach must drop the stale channel", ServicePlugin.appChannel)
    }

    @Test
    fun `the shade ping is refused while no engine is attached`() {
        ServicePlugin.appChannel = null

        assertFalse(ServicePlugin.notifyPingRequested())
    }
}
