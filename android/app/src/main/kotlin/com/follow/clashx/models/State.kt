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
    val nextAction: Boolean = false,
    val showFilterIcon: Boolean = false,
    val filterIcon: String = "",
    val latency: String = "",
    val detail: String = "",
    val stats: String = "",
    val vpnOptions: VpnOptions? = null,
    val setupParams: SetupParams? = null,
)

data class SetupParams(
    @SerializedName("test-url")
    val testUrl: String,
    @SerializedName("selected-map")
    val selectedMap: Map<String, String>,
    @SerializedName("skip-cert-verify")
    val skipCertVerify: Boolean = false,
)
