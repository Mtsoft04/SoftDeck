package com.softmanh.softdeck.core

import java.util.Base64
import java.util.UUID
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonPrimitive

@Serializable
data class ResourceBinding(val agentID: String, val resourceID: String, val mode: String) {
    fun validate() {
        canonicalResourceId(agentID)
        canonicalResourceId(resourceID)
        require(mode in setOf("open", "reveal", "activate"))
    }
}

@Serializable
data class StudioReference(val agentID: String, val deckID: String, val revision: Int) {
    fun validate() {
        canonicalResourceId(agentID)
        canonicalResourceId(deckID)
        require(revision >= 0)
    }
}

private fun canonicalResourceId(value: String): String = UUID.fromString(value).also {
    require(it.toString().equals(value, ignoreCase = true) && it != UUID(0, 0))
}.toString()

object StudioDeckCodec {
    const val MAX_BYTES = 40 * 1024
    private val json = Json { ignoreUnknownKeys = true }

    @Serializable private data class Document(
        val format: Int, val deck: Header, val buttons: List<Button>, val images: Map<String, String>,
    )
    @Serializable private data class Header(val id: String, val name: String, val rows: Int, val columns: Int)
    @Serializable private data class Button(
        val owner: String, val title: String, val row: Int, val column: Int,
        val enabled: Boolean, val icon: String? = null, val bindings: List<Binding>,
    )
    @Serializable private data class Binding(
        val type: JsonElement, val trigger: String, val configuration: JsonObject, val order: Int, val enabled: Boolean,
    )

    fun decode(bytes: ByteArray, ownership: StudioReference): Deck {
        ownership.validate()
        require(bytes.size in 1..MAX_BYTES)
        val document = json.decodeFromString<Document>(bytes.decodeToString(throwOnInvalidSequence = true))
        val header = document.deck
        require(document.format == 1 && canonicalResourceId(header.id) == ownership.deckID)
        require(header.rows in 1..32 && header.columns in 1..32 && document.images.size <= 64)
        validateTitle(header.name)
        val count = header.rows * header.columns
        require(document.buttons.size <= count)
        val tiles = document.buttons.map { button ->
            require(canonicalResourceId(button.owner) == ownership.deckID && button.bindings.size <= 32)
            require(button.row in 0 until header.rows && button.column in 0 until header.columns)
            validateTitle(button.title)
            val resources = button.bindings.filter { it.enabled && it.trigger == "press" }
                .sortedBy(Binding::order).mapNotNull(::resource).distinctBy(ResourceBinding::agentID)
            Tile(button.row * header.columns + button.column, button.title, resources = resources,
                enabled = button.enabled, icon = button.icon?.takeIf { it in document.images })
        }
        require(tiles.map(Tile::slot).distinct().size == tiles.size)
        val used = tiles.mapNotNull(Tile::icon).toSet()
        val images = document.images.filterKeys { it in used }.onEach { (_, image) ->
            val decoded = Base64.getDecoder().decode(image)
            require(decoded.size in 4..MAX_BYTES && decoded[0] == 0xff.toByte() && decoded[1] == 0xd8.toByte())
        }
        return Deck(name = header.name, tiles = tiles, slots = count, columns = header.columns,
            icons = images, studio = ownership)
    }

    private fun resource(binding: Binding): ResourceBinding? {
        val type = when (val value = binding.type) {
            is JsonPrimitive -> value.contentOrNull
            is JsonObject -> (value["rawValue"] as? JsonPrimitive)?.contentOrNull
            else -> null
        }
        if (type != "softdeck.resource.open") return null
        val fields = binding.configuration
        require(fields.keys == setOf("schema", "agentID", "resourceID", "mode") &&
            fields.getValue("schema").jsonPrimitive.intOrNull == 1)
        fun field(key: String) = fields.getValue(key).jsonPrimitive.also { require(it.isString) }.content
        return ResourceBinding(canonicalResourceId(field("agentID")), canonicalResourceId(field("resourceID")),
            field("mode")).also(ResourceBinding::validate)
    }
}
