package com.softmanh.softdeck.core

import java.time.Instant
import java.util.UUID
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/** Fixture-compatible Control v1 audio shape. This codec does not authenticate or dispatch messages. */
object ControlContract {
    const val MAX_FRAME = 65_536
    private val epoch = Instant.parse("2001-01-01T00:00:00Z")

    @Serializable private data class Version(val major: Int, val minor: Int)
    @Serializable private data class Command(val method: String, val audio: String)
    @Serializable private data class Payload(val request: Command)
    @Serializable private data class Frame(
        val id: String, val session: String, val timestamp: Double, val version: Version, val payload: Payload,
    )

    data class Request(val id: UUID, val session: UUID, val timestamp: Instant, val action: TileAction)

    fun decode(frame: ByteArray): Request {
        require(frame.size in 1..MAX_FRAME)
        val value = Json.decodeFromString<Frame>(frame.decodeToString(throwOnInvalidSequence = true))
        require(value.version == Version(1, 0) && value.payload.request.method == "action.execute")
        require(value.timestamp.isFinite() && value.timestamp in -978_307_200.0..252_423_993_598.0)
        val seconds = kotlin.math.floor(value.timestamp).toLong()
        val timestamp = epoch.plusSeconds(seconds).plusNanos(((value.timestamp - seconds) * 1e9).toLong())
        val action = when (value.payload.request.audio) {
            "volume-up" -> TileAction.VolumeUp
            "volume-down" -> TileAction.VolumeDown
            "mute" -> TileAction.Mute
            "unmute" -> TileAction.Unmute
            else -> error("Unsupported audio operation")
        }
        return Request(uuid(value.id), uuid(value.session), timestamp, action)
    }

    fun clientProof(session: UUID, mobile: UUID, agent: UUID, exporter: ByteArray, nonce: ByteArray): ByteArray {
        require(exporter.size == 32 && nonce.size == 32)
        return byteArrayOf(2) + "SoftDeck authenticated control".toByteArray() + byteArrayOf(1, 0) +
            exporter + nonce + "$session$mobile$agent".toByteArray()
    }

    private fun uuid(value: String): UUID = UUID.fromString(value).also {
        require(it.toString().equals(value, ignoreCase = true) && it != UUID(0, 0))
    }
}
