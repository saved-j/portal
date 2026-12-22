package com.follow.clashx

import com.google.gson.JsonParser
import org.junit.Assert.*
import org.junit.Test

class XrayPingSelectionTest {
    private val document = """{
        "inbounds":[{"protocol":"tun"}],
        "outbounds":[
            {"tag":"node:Current","protocol":"socks","settings":{"port":1}},
            {"tag":"portal-selected","protocol":"socks","settings":{"port":1}},
            {"tag":"node:Next","protocol":"socks","settings":{"port":2}},
            {"tag":"node:Fastest","protocol":"socks","settings":{"port":3}},
            {"tag":"portal-direct","protocol":"freedom"}
        ],
        "routing":{"rules":[{"outboundTag":"portal-selected"}]},
        "burstObservatory":{"pingConfig":{"destination":"https://probe.invalid/204"}}
    }"""

    @Test
    fun `fresh fastest wins instead of the next node and preserves routing`() {
        val choice = XrayPingSelection.parse(document)!!.best("""{"rows":[
            {"tag":"node:Current","delay":80},
            {"tag":"node:Next","delay":60},
            {"tag":"node:Fastest","delay":20},
            {"tag":"node:Foreign","delay":1}
        ]}""", "Current")!!
        assertEquals("Fastest", choice.name)
        assertEquals(20, choice.delay)
        val root = JsonParser.parseString(choice.document).asJsonObject
        assertEquals(JsonParser.parseString(document).asJsonObject["routing"], root["routing"])
        val outbounds = root.getAsJsonArray("outbounds").map { it.asJsonObject }
        val selected = outbounds.single { it["tag"].asString == "portal-selected" }
        assertEquals(3, selected.getAsJsonObject("settings")["port"].asInt)
        val index = outbounds.indexOf(selected)
        assertEquals("node:Fastest", outbounds[index - 1]["tag"].asString)
        assertNotNull(root["burstObservatory"])
    }

    @Test
    fun `ties prefer the current server regardless of result order`() {
        val choice = XrayPingSelection.parse(document)!!.best("""{"rows":[
            {"tag":"node:Next","delay":20},
            {"tag":"node:Current","delay":20}
        ]}""", "Current")!!
        assertEquals("Current", choice.name)
    }

    @Test
    fun `failed malformed and foreign results do not become a selection`() {
        val selection = XrayPingSelection.parse(document)!!
        for (rows in listOf("invalid", "{}", """{"rows":[]}""", """{"rows":[
            {"tag":"node:Current","delay":0},
            {"tag":"node:Next","delay":-1},
            {"tag":"node:Fastest","delay":4,"error":"failed"},
            {"tag":"node:Foreign","delay":1},
            {"tag":"portal-direct","delay":1},
            {"tag":"node:Next"}
        ]}""")) {
            assertNull(selection.best(rows, "Current"))
        }
    }

    @Test
    fun `a one-node list still measures without needing a next node`() {
        val one = """{"outbounds":[
            {"tag":"node:Only","protocol":"socks"},
            {"tag":"portal-selected","protocol":"socks"}
        ]}"""
        val choice = XrayPingSelection.parse(one)!!.best(
            """{"rows":[{"tag":"node:Only","delay":20}]}""", "Only",
        )!!
        assertEquals("Only", choice.name)
    }

    @Test
    fun `the measurement carries the whole list without starting a tunnel or scheduled probes`() {
        val selection = XrayPingSelection.parse(document)!!
        assertEquals(listOf("node:Current", "node:Next", "node:Fastest"),
            JsonParser.parseString(selection.tags).asJsonArray.map { it.asString })
        val root = JsonParser.parseString(selection.measurementDocument).asJsonObject
        assertFalse(root.has("inbounds"))
        assertFalse(root.has("routing"))
        assertFalse(root.has("burstObservatory"))
        assertEquals(5, root.getAsJsonArray("outbounds").size())
        assertEquals("https://probe.invalid/204", selection.probeUrl("fallback"))
    }

    @Test
    fun `duplicate names cannot win a name-based selection`() {
        val duplicate = document.replace("node:Next", "node:Fastest#1")
        val selection = XrayPingSelection.parse(duplicate)!!
        assertEquals("[\"node:Current\"]", selection.tags)
        assertNull(selection.best("""{"rows":[{"tag":"node:Fastest","delay":1}]}""", "Current"))
    }

    @Test
    fun `invalid or empty documents cannot be switched`() {
        for (raw in listOf("invalid", "{}", """{"outbounds":[]}""")) {
            assertNull(XrayPingSelection.parse(raw))
        }
    }
}
