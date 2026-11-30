package com.softmanh.softdeck

import android.util.Base64
import java.io.DataInputStream
import java.io.DataOutputStream
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.Socket
import java.nio.ByteBuffer
import java.security.MessageDigest
import java.text.Normalizer
import java.time.Instant
import java.util.UUID
import javax.crypto.Mac
import javax.crypto.spec.SecretKeySpec
import javax.net.ssl.SSLSocket
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.awaitCancellation
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.launch
import kotlinx.coroutines.runInterruptible
import kotlinx.coroutines.withTimeout
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put
import org.conscrypt.Conscrypt

internal val swiftEpoch = Instant.parse("2001-01-01T00:00:00Z")
private const val PAIRING_FRAME = 4096
private const val PAIRING_ALPN = "softdeck-pairing/1"

internal fun ByteArray.base64(): String = Base64.encodeToString(this, Base64.NO_WRAP)
internal fun String.base64(size: Int): ByteArray = Base64.decode(this, Base64.NO_WRAP).also {
    require(it.size == size && it.base64() == this)
}
internal fun String.wireId(): UUID = UUID.fromString(this).also {
    require(it.toString().equals(this, ignoreCase = true) && it != UUID(0, 0))
}
internal fun sha256(bytes: ByteArray): ByteArray = MessageDigest.getInstance("SHA-256").digest(bytes)
internal fun JsonObject.text(key: String): String = getValue(key).jsonPrimitive.let {
    require(it.isString)
    it.content
}
internal fun tagged(tag: String, body: JsonObject) = JsonObject(mapOf(tag to body))

@Serializable
internal data class PairingPeer(
    val id: String,
    val name: String,
    val platform: String,
    val applicationVersion: String,
    val keyVersion: Int,
    val publicKey: String,
) {
    fun validateDesktopAgent() {
        require(platform == "macos" || platform == "windows")
        validate(platform)
    }

    fun validate(expectedPlatform: String) {
        id.wireId()
        require(platform == expectedPlatform && keyVersion == 1)
        require(name.toByteArray().size in 1..120 && Normalizer.isNormalized(name, Normalizer.Form.NFC))
        require(name.codePoints().noneMatch { Character.isISOControl(it) || Character.getType(it) == Character.FORMAT.toInt() })
        require(applicationVersion.matches(Regex("[0-9.]{1,48}")))
        pairingPublicKey(publicKey.base64(65))
    }
}

@Serializable
internal data class PairingInvitation(
    val version: Int, val id: String, val pin: String, val service: String, val expires: Double,
    private val secret: String, val host: String? = null,
) {
    fun validate(now: Instant = Instant.now()) {
        require(version == 1 && service.toByteArray().size in 1..63 && service.none { it.isISOControl() })
        id.wireId()
        pin.base64(32)
        secret.base64(32)
        host?.let {
            require(it.matches(Regex("[0-9.]{7,15}")))
            ManualAgentAddress(it, "8270").resolve()
        }
        val remaining = expires - (now.epochSecond - swiftEpoch.epochSecond + now.nano / 1e9)
        require(remaining > 0 && remaining <= 300)
    }

    fun proof(exporter: ByteArray): ByteArray {
        val mac = Mac.getInstance("HmacSHA256")
        mac.init(SecretKeySpec(secret.base64(32), "HmacSHA256"))
        return mac.doFinal("SoftDeck invitation v1${id.wireId()}".toByteArray() + exporter)
    }

    companion object {
        fun parse(input: String): PairingInvitation {
            val text = input.trim()
            require(text.length <= 2048 && text.startsWith("softdeck-pair:"))
            val encoded = text.substringAfter(':')
            val bytes = Base64.decode(encoded, Base64.NO_WRAP)
            require(bytes.base64() == encoded)
            return Json.decodeFromString<PairingInvitation>(bytes.decodeToString(throwOnInvalidSequence = true))
                .also { it.validate() }
        }
    }
}

internal data class AgentEndpoint(val address: InetAddress, val port: Int) {
    init {
        require(port in 1..65535 && address.isLocalAgentAddress())
    }
}

internal data class ManualAgentAddress(val host: String, val port: String) {
    fun resolve(): AgentEndpoint {
        val address = host.trim().removeSurrounding("[", "]")
        val portNumber = requireNotNull(port.toIntOrNull())
        require(port.length in 1..5 && port.all { it in '0'..'9' } && portNumber in 1..65535)
        val parts = address.split('.')
        val ipv4 = parts.size == 4 && parts.all { part ->
            part.length in 1..3 && part.all { it in '0'..'9' } && part.toInt() <= 255
        }
        val ipv6 = ':' in address && address.matches(Regex("[0-9a-fA-F:]{2,39}(%[a-zA-Z0-9_-]{1,16})?"))
        val localName = address.lowercase().removeSuffix(".").split('.').let { labels ->
            labels.size > 1 && labels.last() == "local" && address.length <= 253 &&
                labels.all { it.matches(Regex("[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?")) }
        }
        val target = when {
            ipv4 -> InetAddress.getByAddress(parts.map { it.toInt().toByte() }.toByteArray())
            ipv6 || localName -> InetAddress.getAllByName(address).first { it.isLocalAgentAddress() }
            else -> throw IllegalArgumentException("Invalid LAN address")
        }
        return AgentEndpoint(target, portNumber)
    }
}

internal fun InetAddress.isLocalAgentAddress(): Boolean {
    if (isLoopbackAddress || isLinkLocalAddress || isSiteLocalAddress && address.size == 4) return true
    return address.size == 16 && (address[0].toInt() and 0xfe) == 0xfc
}

private class PairingTranscript(invitation: PairingInvitation, exporter: ByteArray, nonce: ByteArray,
    mobile: PairingPeer, agent: PairingPeer) {
    private val transcript = listOf(byteArrayOf(1), invitation.id.wireId().toString().toByteArray(),
        exporter, nonce) + mobile.fields() + agent.fields()
    private val bytes = transcript.fold("SoftDeck TLS pairing transcript v1".toByteArray()) { result, field ->
        result + ByteBuffer.allocate(4).putInt(field.size).array() + field
    }

    fun message(purpose: String) = (purpose + "\u0000").toByteArray() + bytes
    val code: String
        get() {
            val number = ByteBuffer.wrap(sha256("SoftDeck comparison v1".toByteArray() + bytes)).int.toUInt()
            return (number % 1_000_000u).toString().padStart(6, '0')
        }

    private fun PairingPeer.fields() = listOf(
        id.wireId().toString().toByteArray(), name.toByteArray(), platform.toByteArray(),
        applicationVersion.toByteArray(), byteArrayOf(1), publicKey.base64(65),
    )
}

private class PairingChannel(socket: SSLSocket) {
    private val input = DataInputStream(socket.inputStream)
    private val output = DataOutputStream(socket.outputStream)

    suspend fun send(tag: String, body: JsonObject) = runInterruptible(Dispatchers.IO) {
        val bytes = tagged(tag, body).toString().toByteArray()
        require(bytes.size in 1..PAIRING_FRAME)
        output.writeInt(bytes.size)
        output.write(bytes)
        output.flush()
    }

    suspend fun receive(tag: String): JsonObject = runInterruptible(Dispatchers.IO) {
        val size = input.readInt()
        require(size in 1..PAIRING_FRAME)
        val bytes = ByteArray(size).also(input::readFully)
        val frame = Json.parseToJsonElement(bytes.decodeToString(throwOnInvalidSequence = true)).jsonObject
        require(frame.keys == setOf(tag))
        frame.getValue(tag).jsonObject
    }
}

@Serializable
internal data class TrustedAgent(val peer: PairingPeer, val pin: String, val controlHost: String? = null)

internal class AgentPairing(private val identity: LocalIdentity, private val trust: AgentTrustStore) {
    suspend fun pair(
        invitation: PairingInvitation, endpoint: AgentEndpoint,
        approve: suspend (PairingPeer, String) -> Boolean,
    ): TrustedAgent = withTimeout(90_000) {
        invitation.validate()
        val local = runInterruptible(Dispatchers.IO) { identity.peer() }
        val pin = invitation.pin.base64(32)
        Socket().use { tcp ->
            tcp.closeOnCancellation { exchange(tcp, endpoint, local, invitation, pin, approve) }
        }
    }

    private suspend fun exchange(
        tcp: Socket,
        endpoint: AgentEndpoint,
        local: PairingPeer,
        invitation: PairingInvitation,
        pin: ByteArray,
        approve: suspend (PairingPeer, String) -> Boolean,
    ): TrustedAgent {
        val tls = runInterruptible(Dispatchers.IO) {
            tcp.connect(InetSocketAddress(endpoint.address, endpoint.port), 6_000)
            PinnedTls(pin).factory.createSocket(tcp, endpoint.address.hostAddress, endpoint.port, true) as SSLSocket
        }
        return tls.use {
            val exporter = runInterruptible(Dispatchers.IO) {
                tls.soTimeout = 8_000
                tls.enabledProtocols = arrayOf("TLSv1.3")
                Conscrypt.setApplicationProtocols(tls, arrayOf(PAIRING_ALPN))
                tls.startHandshake()
                tlsExporter(tls, PAIRING_ALPN, "EXPORTER-SoftDeck-Pairing-v1", pin)
            }
            val channel = PairingChannel(tls)
            channel.send("hello", buildJsonObject {
                put("version", 1)
                put("invitation", invitation.id)
                put("proof", invitation.proof(exporter).base64())
                put("peer", Json.encodeToJsonElement(PairingPeer.serializer(), local))
            })
            val challenge = channel.receive("challenge")
            val peer = Json.decodeFromJsonElement(PairingPeer.serializer(), challenge.getValue("peer"))
            peer.validateDesktopAgent()
            val controlHost = endpoint.address.hostAddress.takeIf { peer.platform == "windows" && endpoint.address.address.size == 4 }
            val agent = TrustedAgent(peer, invitation.pin, controlHost)
            val transcript = PairingTranscript(invitation, exporter, challenge.text("nonce").base64(32), local, peer)
            verifyPairingSignature(peer, challenge.text("signature"), transcript.message("macChallenge"))
            runInterruptible(Dispatchers.IO) { trust.check(agent) }
            suspend fun proof(tag: String, purpose: String) {
                val signature = runInterruptible(Dispatchers.IO) { identity.sign(transcript.message(purpose)) }
                channel.send(tag, buildJsonObject { put("signature", signature.base64()) })
            }

            proof("proof", "mobileProof")
            require(approve(peer, transcript.code))
            invitation.validate()
            tls.soTimeout = 80_000
            verifyPairingSignature(peer, channel.receive("approval").text("signature"), transcript.message("macApproval"))
            tls.soTimeout = 8_000
            proof("confirmation", "mobileConfirmation")
            verifyPairingSignature(peer, channel.receive("acknowledgement").text("signature"),
                transcript.message("macAcknowledgement"))
            invitation.validate()
            runInterruptible(Dispatchers.IO) { trust.save(agent) }
            proof("receipt", "mobileReceipt")
            agent
        }
    }
}

private suspend fun <T> Socket.closeOnCancellation(block: suspend () -> T): T = coroutineScope {
    val cancellation = launch(Dispatchers.IO, start = CoroutineStart.UNDISPATCHED) {
        try {
            awaitCancellation()
        } finally {
            runCatching { close() }
        }
    }
    try {
        block()
    } finally {
        cancellation.cancel()
    }
}
