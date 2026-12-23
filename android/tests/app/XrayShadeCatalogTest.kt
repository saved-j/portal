package com.follow.clashx

import com.google.gson.JsonParser
import com.google.gson.JsonPrimitive
import org.junit.Assert.*
import org.junit.Test

class XrayShadeCatalogTest {
    private val rawPanel = """{"outbounds":[{"tag":"proxy","protocol":"vless"},{"tag":"fb1","protocol":"vless"}],"routing":{"balancers":[{"tag":"tier2","fallbackTag":"fb1"}]},"burstObservatory":{"pingConfig":{"interval":"20s"}}}"""
    private val rawRussia = """{"outbounds":[{"tag":"ru","protocol":"vless"}],"routing":{"rules":[{"outboundTag":"ru"}]}}"""
    private val payload = """{
      "version":1,"profileId":42,
      "measurement":"{\"outbounds\":[{\"tag\":\"node-0\",\"protocol\":\"vless\"},{\"tag\":\"node-1-0\",\"protocol\":\"vless\"},{\"tag\":\"node-1-1\",\"protocol\":\"vless\"}]}",
      "url":"portal-ping://beautiful?url=https%3A%2F%2Fprobe.invalid",
      "entries":[{"name":"Russia","tag":"node-0"},{"name":"Estonia","tag":"node-1-0"},{"name":"Estonia","tag":"node-1-1"}],
      "eligible":["Estonia"],
      "documents":[
        {"name":"Russia","document":${JsonPrimitive(rawRussia)}},
        {"name":"Estonia","document":${JsonPrimitive(rawPanel)}}
      ]
    }"""

    @Test fun `the same member list is measured and the original panel document wins`() {
        val catalog = XrayShadeCatalog.parse(payload, 42, rawPanel)!!
        assertEquals("Estonia", catalog.nameForDocument(rawPanel))
        assertEquals(listOf("node-0", "node-1-0", "node-1-1"),
            JsonParser.parseString(catalog.tags).asJsonArray.map { it.asString })
        val result = catalog.best("""{"rows":[{"tag":"node-0","delay":1},{"tag":"node-1-0","delay":80},{"tag":"node-1-1","delay":20}]}""", "Russia")!!
        assertEquals("Estonia", result.name)
        assertEquals(20, result.delay)
        assertEquals(JsonParser.parseString(rawPanel), JsonParser.parseString(result.document))
        assertEquals("20s", JsonParser.parseString(result.document).asJsonObject
            .getAsJsonObject("burstObservatory").getAsJsonObject("pingConfig")["interval"].asString)
    }

    @Test fun `stale profile and missing saved document never switch`() {
        assertNull(XrayShadeCatalog.parse(payload, 43, rawPanel))
        assertNull(XrayShadeCatalog.parse(payload, 42, "{}"))
    }

    @Test fun `failed entries do not win and the selected node wins a tie`() {
        val catalog = XrayShadeCatalog.parse(payload, 42, rawPanel)!!
        assertNull(catalog.best("""{"rows":[{"tag":"node-0","delay":1},{"tag":"node-1-0","delay":-1}]}""", "Russia"))
        val result = catalog.best("""{"rows":[{"tag":"node-1-0","delay":20},{"tag":"node-1-1","delay":20}]}""", "Estonia")!!
        assertEquals("Estonia", result.name)
    }
}
