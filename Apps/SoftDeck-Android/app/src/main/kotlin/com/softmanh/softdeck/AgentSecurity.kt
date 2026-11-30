package com.softmanh.softdeck

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import java.io.File
import java.math.BigInteger
import java.nio.ByteBuffer
import java.security.AlgorithmParameters
import java.security.KeyFactory
import java.security.KeyPairGenerator
import java.security.KeyStore
import java.security.MessageDigest
import java.security.Signature
import java.security.cert.CertificateException
import java.security.cert.X509Certificate
import java.security.interfaces.ECPublicKey
import java.security.spec.ECGenParameterSpec
import java.security.spec.ECParameterSpec
import java.security.spec.ECPoint
import java.security.spec.ECPublicKeySpec
import java.util.UUID
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import javax.net.ssl.SSLContext
import javax.net.ssl.SSLSocket
import javax.net.ssl.X509TrustManager
import kotlinx.serialization.json.Json
import org.conscrypt.Conscrypt

private const val IDENTITY_ALIAS = "SoftDeck.Device.P256.v1"
private const val TRUST_ALIAS = "SoftDeck.TrustedAgents.AES.v1"

private fun keyStore() = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }

internal class LocalIdentity {
    @Synchronized
    private fun entry(): KeyStore.PrivateKeyEntry {
        val store = keyStore()
        if (!store.containsAlias(IDENTITY_ALIAS)) {
            KeyPairGenerator.getInstance("EC", "AndroidKeyStore").apply {
                initialize(KeyGenParameterSpec.Builder(IDENTITY_ALIAS, KeyProperties.PURPOSE_SIGN)
                    .setAlgorithmParameterSpec(ECGenParameterSpec("secp256r1"))
                    .setDigests(KeyProperties.DIGEST_SHA256)
                    .build())
                generateKeyPair()
            }
        }
        return store.getEntry(IDENTITY_ALIAS, null) as KeyStore.PrivateKeyEntry
    }

    fun peer(): PairingPeer {
        val key = entry().certificate.publicKey as ECPublicKey
        val point = byteArrayOf(4) + key.w.affineX.toByteArray().fixedCoordinate() +
            key.w.affineY.toByteArray().fixedCoordinate()
        val id = sha256("SoftDeck Android identity v1".toByteArray() + point)
        id[6] = ((id[6].toInt() and 0x0f) or 0x80).toByte()
        id[8] = ((id[8].toInt() and 0x3f) or 0x80).toByte()
        val uuid = ByteBuffer.wrap(id).let { UUID(it.long, it.long) }
        return PairingPeer(uuid.toString(), "SoftDeck Android", "android", "0.18.0", 1, point.base64())
    }

    fun sign(message: ByteArray): ByteArray {
        val der = Signature.getInstance("SHA256withECDSA").run {
            initSign(entry().privateKey)
            update(message)
            sign()
        }
        val input = ByteBuffer.wrap(der)
        require(input.get().toInt() == 0x30 && input.get().toInt() == input.remaining())
        fun integer(): ByteArray {
            require(input.get().toInt() == 2)
            val size = input.get().toInt()
            require(size in 1..33 && size <= input.remaining())
            return ByteArray(size).also(input::get).fixedCoordinate()
        }
        return (integer() + integer()).also { require(!input.hasRemaining()) }
    }

    fun fingerprint(): String = sha256(peer().publicKey.base64(65)).joinToString(":") { "%02X".format(it) }
}

private fun ByteArray.fixedCoordinate(): ByteArray {
    require(size in 1..33 && (size < 33 || first() == 0.toByte()))
    return ByteArray(32).apply {
        val count = minOf(32, this@fixedCoordinate.size)
        this@fixedCoordinate.copyInto(this, 32 - count, this@fixedCoordinate.size - count)
    }
}

internal fun pairingPublicKey(point: ByteArray): ECPublicKey {
    require(point.size == 65 && point[0] == 4.toByte())
    val parameters = AlgorithmParameters.getInstance("EC").run {
        init(ECGenParameterSpec("secp256r1"))
        getParameterSpec(ECParameterSpec::class.java)
    }
    val x = BigInteger(1, point.copyOfRange(1, 33))
    val y = BigInteger(1, point.copyOfRange(33, 65))
    val prime = (parameters.curve.field as java.security.spec.ECFieldFp).p
    require(x < prime && y < prime && y.pow(2).mod(prime) ==
        (x.pow(3) + parameters.curve.a * x + parameters.curve.b).mod(prime))
    return KeyFactory.getInstance("EC").generatePublic(ECPublicKeySpec(ECPoint(x, y), parameters)) as ECPublicKey
}

internal fun verifyPairingSignature(peer: PairingPeer, signature: String, message: ByteArray) {
    val raw = signature.base64(64)
    fun integer(offset: Int): ByteArray {
        val bytes = BigInteger(1, raw.copyOfRange(offset, offset + 32)).toByteArray()
        return byteArrayOf(2, bytes.size.toByte()) + bytes
    }
    val integers = integer(0) + integer(32)
    require(Signature.getInstance("SHA256withECDSA").run {
        initVerify(pairingPublicKey(peer.publicKey.base64(65)))
        update(message)
        verify(byteArrayOf(0x30, integers.size.toByte()) + integers)
    })
}

internal class AgentTrustStore(context: Context) {
    private val file = AtomicFile(File(context.noBackupFilesDir, "paired-desktops.v1"))

    @Synchronized
    fun list(): List<TrustedAgent> = read()

    @Synchronized
    fun check(agent: TrustedAgent) {
        val existing = read().firstOrNull { it.peer.id.wireId() == agent.peer.id.wireId() } ?: return
        require(existing.peer.publicKey == agent.peer.publicKey && existing.pin == agent.pin)
    }

    @Synchronized
    fun save(agent: TrustedAgent) {
        check(agent)
        val entries = read().filterNot { it.peer.id.wireId() == agent.peer.id.wireId() } + agent
        require(entries.size <= 32)
        write(entries)
    }

    @Synchronized
    fun forget(agent: TrustedAgent) {
        write(read().filterNot { it.peer.id.wireId() == agent.peer.id.wireId() })
    }

    private fun key(create: Boolean): SecretKey {
        val store = keyStore()
        (store.getKey(TRUST_ALIAS, null) as? SecretKey)?.let { return it }
        require(create)
        return KeyGenerator.getInstance("AES", "AndroidKeyStore").run {
            init(KeyGenParameterSpec.Builder(TRUST_ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setKeySize(256).setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).build())
            generateKey()
        }
    }

    private fun read(): List<TrustedAgent> {
        val bytes = try {
            file.openRead().use { input ->
                require(input.channel.size() in 29L..32_768L)
                input.readBytes()
            }
        } catch (failure: java.io.FileNotFoundException) {
            if (file.baseFile.exists()) throw failure
            return emptyList()
        }
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, key(false), GCMParameterSpec(128, bytes.copyOfRange(0, 12)))
        return Json.decodeFromString<List<TrustedAgent>>(cipher.doFinal(bytes, 12, bytes.size - 12).decodeToString())
            .also { entries ->
                require(entries.size <= 32)
                entries.forEach {
                    it.peer.validateDesktopAgent()
                    it.pin.base64(32)
                    it.controlHost?.let { host -> ManualAgentAddress(host, "8271").resolve() }
                }
            }
    }

    private fun write(entries: List<TrustedAgent>) {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, key(!file.baseFile.exists()))
        val bytes = cipher.iv + cipher.doFinal(Json.encodeToString(entries).toByteArray())
        val output = file.startWrite()
        try {
            output.write(bytes)
            file.finishWrite(output)
        } catch (error: Exception) {
            file.failWrite(output)
            throw error
        }
    }
}

internal class PinnedTls(pin: ByteArray) {
    val trust = object : X509TrustManager {
        override fun getAcceptedIssuers(): Array<X509Certificate> = emptyArray()
        override fun checkClientTrusted(chain: Array<out X509Certificate>?, authType: String?) {
            throw CertificateException("Client certificates are not used")
        }
        override fun checkServerTrusted(chain: Array<out X509Certificate>?, authType: String?) {
            val certificate = chain?.firstOrNull() ?: throw CertificateException("Missing certificate")
            certificate.checkValidity()
            if (!matchesPin(certificate, pin)) throw CertificateException("Unexpected SoftDeck certificate")
        }
    }
    val factory = SSLContext.getInstance("TLS", Conscrypt.newProvider()).apply {
        init(null, arrayOf(trust), null)
    }.socketFactory
}

internal fun matchesPin(certificate: java.security.cert.Certificate, pin: ByteArray): Boolean =
    MessageDigest.isEqual(sha256(certificate.encoded), pin)

internal fun tlsExporter(socket: SSLSocket, alpn: String, label: String, pin: ByteArray): ByteArray {
    require(socket.session.protocol == "TLSv1.3" && Conscrypt.getApplicationProtocol(socket) == alpn)
    require(matchesPin(socket.session.peerCertificates.first(), pin))
    return requireNotNull(Conscrypt.exportKeyingMaterial(socket, label, null, 32)).also { require(it.size == 32) }
}
