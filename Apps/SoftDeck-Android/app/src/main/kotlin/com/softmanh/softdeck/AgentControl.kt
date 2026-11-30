package com.softmanh.softdeck

import com.softmanh.softdeck.core.ControlContract
import com.softmanh.softdeck.core.TileAction
import com.softmanh.softdeck.core.Deck
import com.softmanh.softdeck.core.ResourceBinding
import com.softmanh.softdeck.core.StudioDeckCodec
import com.softmanh.softdeck.core.StudioReference
import java.io.Closeable
import java.io.IOException
import java.net.InetAddress
import java.net.Proxy
import java.net.Socket
import java.time.Instant
import java.util.UUID
import java.util.concurrent.TimeUnit
import javax.net.ssl.SSLSession
import javax.net.ssl.SSLSocket
import javax.net.ssl.SSLSocketFactory
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.runInterruptible
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withTimeout
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.double
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put
import okhttp3.ConnectionSpec
import okhttp3.Dns
import okhttp3.HttpUrl
import okhttp3.OkHttpClient
import okhttp3.Protocol
import okhttp3.Request
import okhttp3.Response
import okhttp3.TlsVersion
import okhttp3.WebSocket
import okhttp3.WebSocketListener
import okio.ByteString
import org.conscrypt.Conscrypt

internal data class ResourceChoice(val title: String, val binding: ResourceBinding, val availability: String)

private const val SUBPROTOCOL = "softdeck-control.v1"
private const val CONTROL_ALPN = "http/1.1"

internal enum class AudioOutcome { Applied, PermissionRequired, RateLimited, Rejected }

internal fun TrustedAgent.controlServiceName(): String {
    val digest = sha256("SoftDeck control name v1 ${peer.id.wireId()}".toByteArray())
    return "SoftDeck Control " + digest.take(6).joinToString("") { "%02x".format(it) }
}

private class SessionTlsFactory(private val delegate: SSLSocketFactory) : SSLSocketFactory() {
    @Volatile var sessionSocket: SSLSocket? = null
        private set

    override fun createSocket(socket: Socket, host: String, port: Int, autoClose: Boolean): Socket {
        check(sessionSocket == null)
        return (delegate.createSocket(socket, host, port, autoClose) as SSLSocket).also {
            it.enabledProtocols = arrayOf("TLSv1.3")
            Conscrypt.setApplicationProtocols(it, arrayOf(CONTROL_ALPN))
            sessionSocket = it
        }
    }

    override fun getDefaultCipherSuites(): Array<String> = delegate.defaultCipherSuites
    override fun getSupportedCipherSuites(): Array<String> = delegate.supportedCipherSuites
    override fun createSocket(host: String, port: Int): Socket = unsupported()
    override fun createSocket(host: String, port: Int, local: InetAddress, localPort: Int): Socket = unsupported()
    override fun createSocket(host: InetAddress, port: Int): Socket = unsupported()
    override fun createSocket(host: InetAddress, port: Int, local: InetAddress, localPort: Int): Socket = unsupported()

    private fun unsupported(): Nothing = throw IOException("Expected a layered SoftDeck connection")
}

private class ControlSocket(endpoint: AgentEndpoint, pin: ByteArray) : Closeable {
    private val open = CompletableDeferred<ByteArray>()
    private val frames = Channel<String>(8)
    private val tls = PinnedTls(pin)
    private val factory = SessionTlsFactory(tls.factory)
    private val client = OkHttpClient.Builder()
        .sslSocketFactory(factory, tls.trust)
        .hostnameVerifier { _: String, session: SSLSession ->
            runCatching { matchesPin(session.peerCertificates.first(), pin) }.getOrDefault(false)
        }
        .dns(Dns { listOf(endpoint.address) })
        .proxy(Proxy.NO_PROXY)
        .protocols(listOf(Protocol.HTTP_1_1))
        .connectionSpecs(listOf(
            ConnectionSpec.Builder(ConnectionSpec.MODERN_TLS).tlsVersions(TlsVersion.TLS_1_3).build(),
        ))
        .followRedirects(false)
        .followSslRedirects(false)
        .retryOnConnectionFailure(false)
        .connectTimeout(6, TimeUnit.SECONDS)
        .pingInterval(15, TimeUnit.SECONDS)
        .build()

    private val webSocket = client.newWebSocket(
        Request.Builder().url(HttpUrl.Builder().scheme("https").host("softdeck.local").port(endpoint.port).build())
            .header("Sec-WebSocket-Protocol", SUBPROTOCOL).build(),
        object : WebSocketListener() {
            override fun onOpen(webSocket: WebSocket, response: Response) {
                runCatching {
                    require(response.headers("Sec-WebSocket-Protocol") == listOf(SUBPROTOCOL))
                    tlsExporter(requireNotNull(factory.sessionSocket), CONTROL_ALPN, "EXPORTER-SoftDeck-Control-v1", pin)
                }.onSuccess { open.complete(it) }.onFailure { terminate(webSocket, it) }
            }

            override fun onMessage(webSocket: WebSocket, text: String) {
                if (text.length > ControlContract.MAX_FRAME || text.toByteArray().size !in 1..ControlContract.MAX_FRAME ||
                    frames.trySend(text).isFailure) terminate(webSocket, IOException("Invalid control frame"))
            }

            override fun onMessage(webSocket: WebSocket, bytes: ByteString) {
                if (bytes.size !in 1..ControlContract.MAX_FRAME) {
                    terminate(webSocket, IOException("Invalid control frame"))
                    return
                }
                runCatching { bytes.toByteArray().decodeToString(throwOnInvalidSequence = true) }
                    .onSuccess { onMessage(webSocket, it) }.onFailure { terminate(webSocket, it) }
            }

            override fun onClosing(webSocket: WebSocket, code: Int, reason: String) {
                frames.close()
                webSocket.close(code, null)
            }

            override fun onFailure(webSocket: WebSocket, t: Throwable, response: Response?) {
                open.completeExceptionally(t)
                frames.close(t)
            }

            private fun terminate(webSocket: WebSocket, problem: Throwable) {
                open.completeExceptionally(problem)
                frames.close(problem)
                webSocket.cancel()
            }
        },
    )

    suspend fun exporter(): ByteArray = withTimeout(8_000) { open.await() }
    suspend fun receive(): ControlFrame = withTimeout(8_000) { ControlFrame.decode(frames.receive()) }
    fun send(frame: JsonObject) { check(webSocket.send(frame.toString())) }

    override fun close() {
        webSocket.cancel()
        frames.cancel()
        client.connectionPool.evictAll()
        client.dispatcher.executorService.shutdown()
    }
}

private data class ControlFrame(
    val id: UUID, val session: UUID, val correlation: UUID?, val payload: JsonObject,
) {
    fun body(tag: String): JsonObject {
        require(payload.keys == setOf(tag))
        return payload.getValue(tag).jsonObject
    }

    companion object {
        fun decode(text: String): ControlFrame {
            val root = Json.parseToJsonElement(text).jsonObject
            val version = root.getValue("version").jsonObject
            require(version.getValue("major").jsonPrimitive.int == 1 && version.getValue("minor").jsonPrimitive.int == 0)
            val timestamp = root.getValue("timestamp").jsonPrimitive.double
            require(timestamp.isFinite() && timestamp in -978_307_200.0..252_423_993_598.0)
            val id = root.text("id").wireId()
            val session = root.text("session").wireId()
            val correlation = root["correlationID"]?.jsonPrimitive?.content?.wireId()
            require(id != correlation)
            return ControlFrame(id, session, correlation, root.getValue("payload").jsonObject)
        }

        fun encode(id: UUID, session: UUID?, tag: String, body: JsonObject): JsonObject = buildJsonObject {
            val now = Instant.now()
            put("version", buildJsonObject { put("major", 1); put("minor", 0) })
            put("id", id.toString())
            session?.let { put("session", it.toString()) }
            put("timestamp", now.epochSecond - swiftEpoch.epochSecond + now.nano / 1e9)
            put("payload", tagged(tag, body))
        }
    }
}

internal class AgentControlSession private constructor(
    private val socket: ControlSocket,
    private val session: UUID,
) : Closeable {
    private val requests = Mutex()

    suspend fun execute(action: TileAction): AudioOutcome {
        val audio = when (action) {
            TileAction.VolumeUp -> "volume-up"
            TileAction.VolumeDown -> "volume-down"
            TileAction.Mute -> "mute"
            TileAction.Unmute -> "unmute"
            TileAction.Label -> error("A label has no remote action")
        }
        val result = request("action.execute", audio)
        if (result.keys == setOf("failure")) {
            return when (result.getValue("failure").jsonObject.text("_0")) {
                "unauthorized" -> AudioOutcome.PermissionRequired
                "rateLimited" -> AudioOutcome.RateLimited
                else -> AudioOutcome.Rejected
            }
        }
        require(result.keys == setOf("success"))
        return AudioOutcome.Applied
    }

    suspend fun openResource(binding: ResourceBinding): String? {
        binding.validate()
        val result = request("resource.open", resource = binding)
        if (result.keys == setOf("failure")) return result.getValue("failure").jsonObject.text("_0")
        require(result.keys == setOf("success"))
        return null
    }

    suspend fun resources(agentId: String): List<ResourceChoice>? {
        val result = request("resource.list")
        if (result.keys == setOf("failure")) return null
        val items = result.getValue("resources").jsonObject.getValue("_0") as kotlinx.serialization.json.JsonArray
        require(items.size <= 128)
        return items.flatMap { item ->
            val resource = item.jsonObject
            val owner = resource.text("agentID").wireId()
            require(owner == agentId.wireId())
            val id = resource.text("id").wireId()
            val title = resource.text("name")
            require(title.toByteArray().size in 1..120 && title.none(Char::isISOControl))
            val modes = resource.getValue("modes") as kotlinx.serialization.json.JsonArray
            require(modes.size in 1..3 && modes.distinct().size == modes.size)
            modes.map { mode ->
                val binding = ResourceBinding(owner.toString(), id.toString(), mode.jsonPrimitive.content)
                binding.validate()
                ResourceChoice(title, binding, resource.text("availability"))
            }
        }
    }

    suspend fun studioDeck(agentId: String): Deck? {
        val result = request("config.deck.get")
        if (result.keys == setOf("failure")) return null
        val payload = result.getValue("studioDeck").jsonObject.getValue("_0").jsonObject
        require(payload.getValue("schema").jsonPrimitive.int == 1)
        val document = java.util.Base64.getDecoder().decode(payload.text("document"))
        val source = StudioReference(agentId.wireId().toString(), payload.text("deck").wireId().toString(),
            payload.getValue("revision").jsonPrimitive.int)
        return StudioDeckCodec.decode(document, source)
    }

    suspend fun ping() {
        val response = request("system.ping")
        require(response.keys == setOf("success"))
    }

    private suspend fun request(method: String, audio: String? = null, resource: ResourceBinding? = null): JsonObject = requests.withLock {
        val id = UUID.randomUUID()
        socket.send(ControlFrame.encode(id, session, "request", buildJsonObject {
            put("method", method)
            audio?.let { put("audio", it) }
            resource?.let {
                put("resource", buildJsonObject {
                    put("agentID", it.agentID)
                    put("resourceID", it.resourceID)
                    put("mode", it.mode)
                })
            }
        }))
        val response = socket.receive()
        require(response.session == session && response.correlation == id)
        response.body("response").getValue("_0").jsonObject
    }

    override fun close() = socket.close()

    companion object {
        suspend fun connect(endpoint: AgentEndpoint, agent: TrustedAgent, identity: LocalIdentity): AgentControlSession {
            agent.peer.validateDesktopAgent()
            val socket = ControlSocket(endpoint, agent.pin.base64(32))
            try {
                val exporter = socket.exporter()
                val local = runInterruptible(Dispatchers.IO) { identity.peer() }
                socket.send(ControlFrame.encode(UUID.randomUUID(), null, "hello", buildJsonObject {
                    put("device", local.id)
                }))
                val challenge = socket.receive()
                require(challenge.correlation == null)
                val body = challenge.body("challenge")
                require(body.text("agent").wireId() == agent.peer.id.wireId())
                val nonce = body.text("nonce").base64(32)
                val proof = ControlContract.clientProof(challenge.session, local.id.wireId(), agent.peer.id.wireId(),
                    exporter, nonce)
                fun transcript(role: Byte) = proof.copyOf().apply { this[0] = role }
                verifyPairingSignature(agent.peer, body.text("signature"), transcript(1))
                val answer = runInterruptible(Dispatchers.IO) { identity.sign(transcript(2)).base64() }
                socket.send(ControlFrame.encode(UUID.randomUUID(), challenge.session, "proof", buildJsonObject {
                    put("signature", answer)
                }))
                val authenticated = socket.receive()
                require(authenticated.session == challenge.session && authenticated.correlation == null)
                verifyPairingSignature(agent.peer, authenticated.body("authenticated").text("signature"), transcript(3))
                val connection = AgentControlSession(socket, challenge.session)
                connection.ping()
                val snapshot = connection.request("sync.snapshot")
                val revision = snapshot.getValue("snapshot").jsonObject.getValue("_0").jsonObject
                require(revision.getValue("revision").jsonPrimitive.content.toULong() > 0u)
                revision.getValue("snapshot").jsonObject.getValue("capabilities").let {
                    require(it is kotlinx.serialization.json.JsonArray && it.size <= 32)
                }
                return connection
            } catch (error: Throwable) {
                socket.close()
                throw error
            }
        }
    }
}
