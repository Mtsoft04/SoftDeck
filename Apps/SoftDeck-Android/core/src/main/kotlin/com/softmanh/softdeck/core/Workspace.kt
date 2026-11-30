package com.softmanh.softdeck.core

import java.util.UUID
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

@Serializable
enum class TileAction { Label, VolumeUp, VolumeDown, Mute, Unmute }

@Serializable
data class Tile(
    val slot: Int,
    val title: String,
    val action: TileAction = TileAction.Label,
    val resources: List<ResourceBinding> = emptyList(),
    val enabled: Boolean = true,
    val icon: String? = null,
    val macro: ResourceMacro? = null,
)

@Serializable
data class Deck(
    val id: String = newId(),
    val name: String,
    val folder: String? = null,
    val tiles: List<Tile> = emptyList(),
    val slots: Int = 15,
    val columns: Int? = null,
    val icons: Map<String, String> = emptyMap(),
    val studio: StudioReference? = null,
) {
    fun replacing(tile: Tile): Deck =
        copy(tiles = (tiles.filterNot { it.slot == tile.slot } + tile).sortedBy(Tile::slot))
}

@Serializable
data class Folder(val id: String = newId(), val name: String, val parent: String? = null)

@Serializable
data class Profile(
    val id: String = newId(),
    val name: String,
    val folders: List<Folder> = emptyList(),
    val decks: List<Deck> = emptyList(),
)

@Serializable
data class Workspace(val schema: Int = 1, val profiles: List<Profile> = emptyList()) {
    fun validated(): Workspace {
        require(schema == 1 && profiles.size <= 32)
        val ids = mutableSetOf<String>()
        fun claim(id: String) {
            require(UUID.fromString(id).toString() == id && ids.add(id))
        }

        for (profile in profiles) {
            claim(profile.id)
            validateTitle(profile.name)
            require(profile.decks.size <= 64 && profile.folders.size <= 64)
            val folders = profile.folders.associateBy(Folder::id)
            for (folder in profile.folders) {
                claim(folder.id)
                validateTitle(folder.name)
                val visited = mutableSetOf(folder.id)
                var parent = folder.parent
                while (parent != null) {
                    require(visited.add(parent) && visited.size <= 8)
                    parent = requireNotNull(folders[parent]).parent
                }
            }
            for (deck in profile.decks) {
                claim(deck.id)
                validateTitle(deck.name)
                require(deck.folder == null || deck.folder in folders)
                require(deck.slots in 1..1024 && deck.columns?.let { it in 1..32 && deck.slots % it == 0 } != false)
                require(deck.tiles.size <= deck.slots && deck.tiles.map(Tile::slot).distinct().size == deck.tiles.size)
                require(deck.icons.size <= 64 && deck.icons.all { (key, encoded) ->
                    key.matches(Regex("asset\\.[A-Za-z0-9._-]{1,114}")) && encoded.length <= 350_000
                })
                deck.studio?.validate()
                deck.tiles.forEach {
                    require(it.slot in 0 until deck.slots)
                    validateTitle(it.title)
                    require(it.resources.size <= 32 && it.resources.map(ResourceBinding::agentID).distinct().size == it.resources.size)
                    it.resources.forEach(ResourceBinding::validate)
                    it.macro?.let { macro ->
                        require(it.action == TileAction.Label && it.resources.isEmpty())
                        macro.validate()
                    }
                    require(it.icon == null || it.icon in deck.icons)
                }
            }
        }
        return this
    }

    fun replacing(profile: Profile): Workspace =
        copy(profiles = profiles.map { if (it.id == profile.id) profile else it }).validated()
}

object WorkspaceCodec {
    const val MAX_BYTES = 2 * 1024 * 1024
    fun encode(workspace: Workspace): String = Json.encodeToString(workspace.validated()).also {
        require(it.toByteArray().size <= MAX_BYTES)
    }

    fun decode(value: String): Workspace {
        require(value.length <= MAX_BYTES && value.toByteArray().size <= MAX_BYTES)
        return Json.decodeFromString<Workspace>(value).validated()
    }
}

internal fun validateTitle(value: String) {
    require(value == value.trim() && value.isNotEmpty() && value.toByteArray().size <= 120)
    require(value.none { it.isISOControl() || Character.getType(it) == Character.FORMAT.toInt() })
}

private fun newId(): String = UUID.randomUUID().toString()
