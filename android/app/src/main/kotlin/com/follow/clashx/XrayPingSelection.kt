package com.follow.clashx

import com.google.gson.JsonArray
import com.google.gson.JsonObject
import com.google.gson.JsonParser

internal data class XrayPingChoice(val name: String, val delay: Int, val document: String)

/** The saved running list, measured in a separate core without its tunnel or observatory. */
internal class XrayPingSelection private constructor(
    private val root: JsonObject,
    private val nodes: Map<String, JsonObject>,
) {
    val tags: String get() = JsonArray().apply { nodes.keys.forEach { add(it) } }.toString()

    val measurementDocument: String get() = root.deepCopy().apply {
        remove("inbounds")
        remove("routing")
        remove("observatory")
        remove("burstObservatory")
    }.toString()

    fun probeUrl(fallback: String): String = runCatching {
        root.getAsJsonObject("burstObservatory")?.getAsJsonObject("pingConfig")
            ?.get("destination")?.asString?.takeIf { it.isNotBlank() }
    }.getOrNull() ?: fallback

    fun best(rows: String, selected: String): XrayPingChoice? {
        val measured = runCatching {
            JsonParser.parseString(rows).asJsonObject.getAsJsonArray("rows")
        }.getOrNull() ?: return null
        val candidates = measured.mapNotNull { element ->
            runCatching {
                val row = element.asJsonObject
                val tag = row.get("tag").asString
                val delay = row.get("delay").asInt
                if (tag !in nodes || delay <= 0) return@runCatching null
                if (row.has("error") && row.get("error").asString.isNotEmpty()) return@runCatching null
                tag to delay
            }.getOrNull()
        }
        val best = candidates.minWithOrNull(
            compareBy<Pair<String, Int>> { it.second }
                .thenBy { if (it.first.removePrefix(NODE_PREFIX) == selected) 0 else 1 },
        ) ?: return null
        val (tag, delay) = best
        val document = root.deepCopy()
        val outbounds = JsonArray()
        for (element in document.getAsJsonArray("outbounds")) {
            val item = element.asJsonObject
            if (item.get("tag")?.asString == SELECTED_TAG) continue
            outbounds.add(item)
            if (item.get("tag")?.asString == tag) {
                outbounds.add(item.deepCopy().apply { addProperty("tag", SELECTED_TAG) })
            }
        }
        document.add("outbounds", outbounds)
        return XrayPingChoice(tag.removePrefix(NODE_PREFIX), delay, document.toString())
    }

    companion object {
        private const val NODE_PREFIX = "node:"
        private const val SELECTED_TAG = "portal-selected"

        fun parse(document: String): XrayPingSelection? = runCatching {
            val root = JsonParser.parseString(document).asJsonObject
            val outbounds = root.getAsJsonArray("outbounds").map { it.asJsonObject }
            if (outbounds.count { it.get("tag")?.asString == SELECTED_TAG } != 1) return null
            val tagged = outbounds.filter { it.get("tag")?.asString?.startsWith(NODE_PREFIX) == true }
            // Duplicate names have #n suffixes; neither duplicate may become the app's pick.
            val grouped = tagged.groupBy { it.get("tag").asString.replace(Regex("#\\d+$"), "") }
            val nodes = grouped.values.filter { it.size == 1 }.map { it.single() }
                .associateBy { it.get("tag").asString }
            if (nodes.isEmpty()) return null
            XrayPingSelection(root, nodes)
        }.getOrNull()
    }
}
