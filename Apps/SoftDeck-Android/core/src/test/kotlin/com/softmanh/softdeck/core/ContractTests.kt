package com.softmanh.softdeck.core

import java.io.File
import java.time.Instant
import java.util.Base64
import java.util.UUID
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertThrows
import org.junit.Test

class ContractTests {
    private val repository = File(requireNotNull(System.getProperty("softdeck.repository")))
    private val network = "Packages/SoftDeckNetworking/Tests/SoftDeckNetworkingTests/Fixtures"
    private val cloud = "Packages/SoftDeckCloud/Tests/SoftDeckCloudTests/Fixtures"

    @Test fun resourceMacrosRoundTripAndRejectMixedAgents() {
        val owner = UUID.randomUUID().toString()
        val first = ResourceBinding(owner, UUID.randomUUID().toString(), "open")
        val second = ResourceBinding(owner, UUID.randomUUID().toString(), "reveal")
        fun workspace(macro: ResourceMacro) = Workspace(profiles = listOf(Profile(name = "Work",
            decks = listOf(Deck(name = "Morning", tiles = listOf(Tile(0, "Start", macro = macro)))))))
        val macro = ResourceMacro(listOf(first, second))
        val saved = workspace(macro)
        assertEquals(saved, WorkspaceCodec.decode(WorkspaceCodec.encode(saved)))
        assertThrows(IllegalArgumentException::class.java) {
            workspace(ResourceMacro(listOf(first, second.copy(agentID = UUID.randomUUID().toString())))).validated()
        }
        assertThrows(IllegalArgumentException::class.java) { workspace(ResourceMacro(listOf(first))).validated() }
    }

    @Test fun decodesSharedSwiftAudioRequestAndClientProof() {
        val frame = File(repository, "$network/windows-control-request.json").readBytes()
        val request = ControlContract.decode(frame)
        assertEquals(TileAction.VolumeDown, request.action)
        assertEquals(Instant.parse("2001-01-01T00:00:00Z").plusMillis(800_000_000_500), request.timestamp)
        val proof = ControlContract.clientProof(
            request.session, UUID.fromString("20000000-0000-0000-0000-000000000002"),
            UUID.fromString("30000000-0000-0000-0000-000000000003"),
            ByteArray(32) { it.toByte() }, ByteArray(32) { (it + 32).toByte() },
        )
        assertEquals(File(repository, "$network/windows-control-proof.hex").readText().trim(),
            proof.joinToString("") { "%02x".format(it) })
    }

    @Test fun rejectsWrongVersionAndOversizedControlFrames() {
        val frame = File(repository, "$network/windows-control-request.json").readText()
        assertThrows(IllegalArgumentException::class.java) {
            ControlContract.decode(frame.replace("\"major\":1", "\"major\":2").toByteArray())
        }
        assertThrows(IllegalArgumentException::class.java) {
            ControlContract.decode(ByteArray(ControlContract.MAX_FRAME + 1))
        }
    }

    @Test fun opensSwiftBackupEnvelopeButRejectsItAsAndroidWorkspace() {
        val file = File(repository, "$cloud/windows-backup.json").readBytes()
        val code = Base64.getEncoder().encodeToString(ByteArray(32) { it.toByte() })
        val id = UUID.fromString("CA110000-0000-0000-0000-000000000001")
        assertEquals("SoftDeck cross-platform backup fixture v1", Backup.open(file, code, id).decodeToString())
        assertThrows(IllegalArgumentException::class.java) { Backup.importWorkspace(file, code) }
        assertThrows(IllegalArgumentException::class.java) { Backup.open(file, code, UUID.randomUUID()) }
    }

    @Test fun androidBackupRoundTripsAndAuthenticatesCiphertextAndMetadata() {
        val original = Workspace(profiles = listOf(Profile(name = "Audio", decks = listOf(Deck(name = "Deck")))))
        val code = Backup.generateRecoveryCode()
        val encrypted = Backup.exportWorkspace(original, code)
        assertEquals(original, Backup.importWorkspace(encrypted, code))
        assertNotEquals(encrypted.decodeToString(), Backup.exportWorkspace(original, code).decodeToString())
        assertThrows(Exception::class.java) { Backup.importWorkspace(encrypted, Backup.generateRecoveryCode()) }
        val tampered = encrypted.decodeToString().replace("\"revision\":0", "\"revision\":1")
        assertThrows(Exception::class.java) { Backup.importWorkspace(tampered.toByteArray(), code) }
    }

    @Test fun workspaceRejectsCrossProfileReferencesCyclesAndDuplicateSlots() {
        val parent = Folder(name = "Parent")
        val child = Folder(name = "Child", parent = parent.id)
        val valid = Workspace(profiles = listOf(Profile(name = "Profile", folders = listOf(parent, child),
            decks = listOf(Deck(name = "Deck", folder = child.id)))))
        assertEquals(valid, WorkspaceCodec.decode(WorkspaceCodec.encode(valid)))
        val profile = valid.profiles.single()
        assertThrows(IllegalArgumentException::class.java) {
            valid.replacing(profile.copy(folders = listOf(parent.copy(parent = child.id), child)))
        }
        assertThrows(IllegalArgumentException::class.java) {
            valid.replacing(profile.copy(folders = emptyList()))
        }
        assertThrows(IllegalArgumentException::class.java) {
            valid.replacing(profile.copy(decks = listOf(profile.decks.single().copy(
                tiles = listOf(Tile(0, "First"), Tile(0, "Duplicate")),
            ))))
        }
    }
}
