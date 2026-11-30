package com.softmanh.softdeck.core

import java.security.SecureRandom
import java.util.Base64
import java.util.Locale
import java.util.UUID
import javax.crypto.Cipher
import javax.crypto.Mac
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/**
 * SoftDeck backup envelope v1. Opening the envelope authenticates bytes, not the workspace schema.
 */
object Backup {
    const val MAX_FILE_BYTES = 3 * 1024 * 1024
    private val random = SecureRandom()
    private val json = Json { encodeDefaults = true }
    private val base64 = Base64.getEncoder()

    @Serializable
    private data class Envelope(
        val schema: Int = 1,
        val keyVersion: Int = 1,
        val workspace: String,
        val transaction: String,
        val revision: Long = 0,
        val purpose: String = "backup",
        val ciphertext: String,
    ) {
        fun metadata(): ByteArray {
            require(schema == 1 && keyVersion == 1 && revision >= 0 && purpose == "backup")
            val workspaceId = canonicalUuid(workspace)
            val transactionId = canonicalUuid(transaction)
            return "SoftDeck|1|1|$workspaceId|$transactionId|$revision|backup".toByteArray()
        }
    }

    @Serializable
    private data class AndroidArchive(val format: String = "softdeck.android.workspace", val workspace: Workspace)

    fun generateRecoveryCode(): String = ByteArray(32).also(random::nextBytes).let { bytes ->
        try {
            base64.encodeToString(bytes)
        } finally {
            bytes.fill(0)
        }
    }

    fun exportWorkspace(workspace: Workspace, recoveryCode: String): ByteArray {
        val clear = json.encodeToString(AndroidArchive(workspace = workspace.validated())).toByteArray()
        try {
            require(clear.size <= WorkspaceCodec.MAX_BYTES)
            val envelope = Envelope(workspace = UUID.randomUUID().toString(),
                transaction = UUID.randomUUID().toString(), ciphertext = "")
            val nonce = ByteArray(12).also(random::nextBytes)
            val encrypted = cipher(Cipher.ENCRYPT_MODE, recoveryCode, nonce, envelope.metadata()).doFinal(clear)
            return json.encodeToString(envelope.copy(ciphertext = base64.encodeToString(nonce + encrypted))).toByteArray()
        } finally {
            clear.fill(0)
        }
    }

    fun importWorkspace(file: ByteArray, recoveryCode: String): Workspace {
        val clear = open(file, recoveryCode)
        try {
            val archive = json.decodeFromString<AndroidArchive>(clear.decodeToString(throwOnInvalidSequence = true))
            require(archive.format == "softdeck.android.workspace")
            return archive.workspace.validated()
        } finally {
            clear.fill(0)
        }
    }

    fun open(file: ByteArray, recoveryCode: String, expectedWorkspace: UUID? = null): ByteArray {
        require(file.size in 1..MAX_FILE_BYTES)
        val envelope = json.decodeFromString<Envelope>(file.decodeToString(throwOnInvalidSequence = true))
        val metadata = envelope.metadata()
        require(expectedWorkspace == null || canonicalUuid(envelope.workspace) == canonicalUuid(expectedWorkspace.toString()))
        val encrypted = Base64.getDecoder().decode(envelope.ciphertext)
        require(encrypted.size in 28..(WorkspaceCodec.MAX_BYTES + 28))
        return cipher(Cipher.DECRYPT_MODE, recoveryCode, encrypted.copyOfRange(0, 12), metadata)
            .doFinal(encrypted, 12, encrypted.size - 12)
    }

    private fun cipher(mode: Int, code: String, nonce: ByteArray, metadata: ByteArray): Cipher {
        val recovery = code.trim()
        require(recovery.length == 44)
        val key = Base64.getDecoder().decode(recovery)
        try {
            require(key.size == 32 && base64.encodeToString(key) == recovery)
            val hmac = Mac.getInstance("HmacSHA256")
            hmac.init(SecretKeySpec(ByteArray(32), "HmacSHA256"))
            val prk = hmac.doFinal(key)
            try {
                hmac.init(SecretKeySpec(prk, "HmacSHA256"))
                val derived = hmac.doFinal("SoftDeck.Cloud.v1.backup".toByteArray() + byteArrayOf(1))
                try {
                    return Cipher.getInstance("AES/GCM/NoPadding").apply {
                        init(mode, SecretKeySpec(derived, "AES"), GCMParameterSpec(128, nonce))
                        updateAAD(metadata)
                    }
                } finally {
                    derived.fill(0)
                }
            } finally {
                prk.fill(0)
            }
        } finally {
            key.fill(0)
        }
    }

    private fun canonicalUuid(value: String): String {
        val canonical = UUID.fromString(value).toString().uppercase(Locale.ROOT)
        require(canonical.equals(value, ignoreCase = true))
        return canonical
    }
}
