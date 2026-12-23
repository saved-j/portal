package com.follow.clashx

import com.google.gson.JsonArray
import com.google.gson.JsonParser

/** Persisted Flutter-owned sweep plan for the notification when Flutter is absent. */
internal class XrayShadeCatalog private constructor(
    val measurementDocument: String,
    val probeUrl: String,
    private val entries: Map<String, String>,
    private val documents: Map<String, String>,
    private val eligible: Set<String>,
) {
    val tags: String get() = JsonArray().apply { entries.keys.forEach { add(it) } }.toString()

    fun nameForDocument(document: String): String? = runCatching {
        val selected = JsonParser.parseString(document)
        documents.entries.firstOrNull { JsonParser.parseString(it.value) == selected }?.key
    }.getOrNull()

    fun best(rows: String, selected: String): XrayPingChoice? {
        val measured = runCatching { JsonParser.parseString(rows).asJsonObject.getAsJsonArray("rows") }
            .getOrNull() ?: return null
        val byName = mutableMapOf<String, Int>()
        for (element in measured) {
            val row = runCatching { element.asJsonObject }.getOrNull() ?: continue
            val tag = runCatching { row.get("tag").asString }.getOrNull() ?: continue
            val name = entries[tag] ?: continue
            if (name !in eligible || name !in documents) continue
            val delay = runCatching { row.get("delay").asInt }.getOrNull() ?: continue
            if (delay <= 0 || runCatching {
                    row.has("error") && row.get("error").asString.isNotEmpty()
                }.getOrDefault(false)) continue
            val earlier = byName[name]
            if (earlier == null || delay < earlier) byName[name] = delay
        }
        val winner = byName.entries.minWithOrNull(
            compareBy<Map.Entry<String, Int>> { it.value }
                .thenBy { if (it.key == selected) 0 else 1 },
        ) ?: return null
        return XrayPingChoice(winner.key, winner.value, documents.getValue(winner.key))
    }

    companion object {
        fun parse(payload: String, profileId: Long?, savedDocument: String): XrayShadeCatalog? =
            runCatching {
                val root = JsonParser.parseString(payload).asJsonObject
                if (root.get("version")?.asInt != 1 ||
                    root.get("profileId")?.asLong != profileId) return null
                val measurement = root.get("measurement")?.asString ?: return null
                if (!JsonParser.parseString(measurement).asJsonObject.has("outbounds")) return null
                val url = root.get("url")?.asString?.takeIf { it.isNotBlank() } ?: return null
                val pairs = root.getAsJsonArray("entries")?.map { it.asJsonObject } ?: return null
                val entries = pairs.associate { it.get("tag").asString to it.get("name").asString }
                if (entries.isEmpty() || pairs.size != entries.size) return null
                val listed = root.getAsJsonArray("documents")?.map { it.asJsonObject } ?: return null
                val documents = listed.associate { it.get("name").asString to it.get("document").asString }
                val savedJson = JsonParser.parseString(savedDocument)
                if (documents.isEmpty() || listed.size != documents.size ||
                    documents.values.none { JsonParser.parseString(it) == savedJson }) return null
                val eligible = root.getAsJsonArray("eligible")?.map { it.asString }?.toSet()
                    ?: return null
                if (!documents.keys.containsAll(eligible) ||
                    !documents.keys.containsAll(entries.values)) return null
                XrayShadeCatalog(measurement, url, entries, documents, eligible)
            }.getOrNull()
    }
}
