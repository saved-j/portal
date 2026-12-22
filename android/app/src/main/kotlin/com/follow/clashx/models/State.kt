package com.follow.clashx.models

import com.follow.clashx.service.models.VpnOptions
import com.google.gson.annotations.SerializedName

data class SharedState(
    val startTip: String = "Starting VPN...",
    val stopTip: String = "Stopping VPN...",
    val localNetworkTip: String =
        "Local network permission denied: using the gvisor stack, LAN is unreachable.",
    val currentProfileName: String = "FlClashX",
    val stopText: String = "Stop",
    val showStopAction: Boolean = true,
    val currentServer: String = "",
    val pingText: String = "Ping",
    val pingFailedText: String = "",
    val showPing: Boolean = false,
    val pingServers: List<String> = emptyList(),
    val pingGroup: String = "",
    // Legacy wire name for Xray mode; both modes now use the ping action.
    val nextAction: Boolean = false,
    val showFilterIcon: Boolean = false,
    val filterIcon: String = "",
    val latency: String = "",
    val detail: String = "",
    val stats: String = "",
    val vpnOptions: VpnOptions? = null,
    val setupParams: SetupParams? = null,
    /// Explicit native-notification identity carried by Flutter's shared-state
    /// sync. Numeric profile/route/state revisions, never display strings, let
    /// the native layer reject a delayed snapshot and accept a new selection or
    /// profile even when the server name is identical.
    val profileId: Long? = null,
    val routeRevision: Long? = null,
    val stateRevision: Long? = null,
)

data class SetupParams(
    @SerializedName("test-url")
    val testUrl: String,
    @SerializedName("selected-map")
    val selectedMap: Map<String, String>,
    @SerializedName("skip-cert-verify")
    val skipCertVerify: Boolean = false,
)
