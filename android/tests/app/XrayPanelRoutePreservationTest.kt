package com.follow.clashx.plugins

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class XrayPanelRoutePreservationTest {
    private val dnsAddresses = listOf("8.8.8.8", "1.1.1.1")

    @Test fun `panel balancer IP rule is not mistaken for Portal DNS rule`() {
        assertFalse(isGeneratedDirectDnsRule(
            fields = setOf("type", "ip", "balancerTag"),
            type = "field",
            outboundTag = "",
            addresses = listOf("geoip:private"),
            directTag = "direct",
            dnsAddresses = dnsAddresses,
        ))
    }

    @Test fun `panel direct IP exclusions remain in the routing table`() {
        assertFalse(isGeneratedDirectDnsRule(
            fields = setOf("type", "ip", "outboundTag"),
            type = "field",
            outboundTag = "direct",
            addresses = listOf("geoip:cn", "geoip:ru"),
            directTag = "direct",
            dnsAddresses = dnsAddresses,
        ))
    }

    @Test fun `only Portal's exact DNS rule is replaceable`() {
        assertTrue(isGeneratedDirectDnsRule(
            fields = setOf("type", "ip", "outboundTag"),
            type = "field",
            outboundTag = "direct",
            addresses = dnsAddresses,
            directTag = "direct",
            dnsAddresses = dnsAddresses,
        ))
        assertFalse(isGeneratedDirectDnsRule(
            fields = setOf("type", "ip", "outboundTag", "network"),
            type = "field",
            outboundTag = "direct",
            addresses = dnsAddresses,
            directTag = "direct",
            dnsAddresses = dnsAddresses,
        ))
    }
}
