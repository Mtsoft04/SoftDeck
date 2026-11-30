package com.softmanh.softdeck

import android.content.Context
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException
import kotlinx.coroutines.channels.awaitClose
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.callbackFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withTimeout

private const val PAIRING_SERVICE = "_softdeck._tcp"
private const val CONTROL_SERVICE = "_softdeck-ws._tcp"

internal data class DiscoveryResults(val services: List<NsdServiceInfo> = emptyList(), val failed: Boolean = false)

internal class DeviceDiscovery(context: Context) {
    private val manager = context.getSystemService(NsdManager::class.java)
    private val resolving = Mutex()

    fun observe(): Flow<DiscoveryResults> = combine(browse(PAIRING_SERVICE), browse(CONTROL_SERVICE)) { pairing, control ->
        DiscoveryResults((pairing.services + control.services).sortedBy { it.serviceName }, pairing.failed || control.failed)
    }

    suspend fun pairingEndpoint(name: String): AgentEndpoint = find(PAIRING_SERVICE, name)
    suspend fun controlEndpoint(name: String): AgentEndpoint = find(CONTROL_SERVICE, name)

    private suspend fun find(type: String, name: String): AgentEndpoint = withTimeout(12_000) {
        val discovered = browse(type).first { it.failed || it.services.any { service -> service.serviceName == name } }
        check(!discovered.failed)
        resolve(discovered.services.first { it.serviceName == name })
    }

    @Suppress("DEPRECATION")
    private suspend fun resolve(service: NsdServiceInfo): AgentEndpoint = resolving.withLock {
        suspendCancellableCoroutine { continuation ->
            manager.resolveService(service, object : NsdManager.ResolveListener {
                override fun onResolveFailed(info: NsdServiceInfo, errorCode: Int) {
                    continuation.resumeWithException(java.io.IOException("SoftDeck service resolution failed"))
                }

                override fun onServiceResolved(info: NsdServiceInfo) {
                    runCatching { AgentEndpoint(requireNotNull(info.host), info.port) }
                        .onSuccess { continuation.resume(it) }
                        .onFailure { continuation.resumeWithException(it) }
                }
            })
        }
    }

    private fun browse(type: String): Flow<DiscoveryResults> = callbackFlow {
        val discovered = linkedMapOf<String, NsdServiceInfo>()
        val listener = object : NsdManager.DiscoveryListener {
            override fun onDiscoveryStarted(serviceType: String) = Unit
            override fun onDiscoveryStopped(serviceType: String) = Unit
            override fun onStartDiscoveryFailed(serviceType: String, errorCode: Int) {
                trySend(DiscoveryResults(failed = true))
            }
            override fun onStopDiscoveryFailed(serviceType: String, errorCode: Int) = Unit

            override fun onServiceFound(service: NsdServiceInfo) = synchronized(discovered) {
                val name = service.serviceName
                if (name.length in 1..80 && name.none { it.isISOControl() || Character.isIdentifierIgnorable(it) }
                    && discovered.size < 32) {
                    discovered[name] = service
                    trySend(DiscoveryResults(discovered.values.toList()))
                }
                Unit
            }

            override fun onServiceLost(service: NsdServiceInfo) = synchronized(discovered) {
                discovered.remove(service.serviceName)
                trySend(DiscoveryResults(discovered.values.toList()))
                Unit
            }
        }
        trySend(DiscoveryResults())
        val started = runCatching { manager.discoverServices(type, NsdManager.PROTOCOL_DNS_SD, listener) }.isSuccess
        if (!started) trySend(DiscoveryResults(failed = true))
        awaitClose {
            if (started) runCatching { manager.stopServiceDiscovery(listener) }
        }
    }
}
