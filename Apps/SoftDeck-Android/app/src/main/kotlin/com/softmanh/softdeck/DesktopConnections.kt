package com.softmanh.softdeck

import com.softmanh.softdeck.core.TileAction
import com.softmanh.softdeck.core.Deck
import com.softmanh.softdeck.core.ResourceBinding
import com.softmanh.softdeck.core.ResourceMacro
import com.softmanh.softdeck.core.ResourceMacroResult
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.TimeoutCancellationException
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.runInterruptible
import kotlinx.coroutines.withTimeout

internal data class PairingReview(val peer: PairingPeer, val code: String)
internal data class DesktopState(
    val trusted: List<TrustedAgent> = emptyList(),
    val resources: List<ResourceChoice> = emptyList(),
    val review: PairingReview? = null,
    val connected: TrustedAgent? = null,
    val busy: Boolean = false,
    val pairingNeedsAddress: Boolean = false,
    val sending: Boolean = false,
    val macroRunning: Boolean = false,
    val notice: Int? = null,
)

internal class DesktopConnections(
    private val scope: CoroutineScope,
    private val discovery: DeviceDiscovery,
    private val identity: LocalIdentity,
    private val trust: AgentTrustStore,
) {
    private val _state = MutableStateFlow(DesktopState())
    val state = _state.asStateFlow()
    private var approval: CompletableDeferred<Boolean>? = null
    private var operation: Job? = null
    private var command: Job? = null
    private var session: AgentControlSession? = null
    private var stopMacroRequested = false
    private var unresolvedInvitation: PairingInvitation? = null

    fun loadTrusted() = scope.launch { refreshTrust() }

    fun pair(rawInvitation: String, manual: ManualAgentAddress? = null) {
        if (operation != null || state.value.busy) return
        discardPairingAddress()
        launchOperation(R.string.pairing_failed) {
            val invitation = PairingInvitation.parse(rawInvitation)
            val address = manual ?: invitation.host?.let { ManualAgentAddress(it, "8270") }
            val endpoint = address?.let { runInterruptible(Dispatchers.IO) { it.resolve() } }
                ?: findPairingEndpoint(invitation) ?: return@launchOperation
            enroll(invitation, endpoint)
        }
    }

    fun pairWithAddress(address: ManualAgentAddress) {
        val invitation = unresolvedInvitation ?: return
        if (operation != null || state.value.busy) return
        discardPairingAddress()
        launchOperation(R.string.pairing_failed) {
            enroll(invitation, runInterruptible(Dispatchers.IO) { address.resolve() })
        }
    }

    fun discardPairingAddress() {
        unresolvedInvitation = null
        _state.update { it.copy(pairingNeedsAddress = false) }
    }

    private suspend fun findPairingEndpoint(invitation: PairingInvitation): AgentEndpoint? {
        return try {
            discovery.pairingEndpoint(invitation.service)
        } catch (_: TimeoutCancellationException) {
            requestPairingAddress(invitation)
            null
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            requestPairingAddress(invitation)
            null
        }
    }

    private fun requestPairingAddress(invitation: PairingInvitation) {
        invitation.validate()
        unresolvedInvitation = invitation
        _state.update { it.copy(pairingNeedsAddress = true) }
    }

    private suspend fun enroll(invitation: PairingInvitation, endpoint: AgentEndpoint) {
        val decision = CompletableDeferred<Boolean>()
        AgentPairing(identity, trust).pair(invitation, endpoint) { peer, code ->
            approval = decision
            _state.update { it.copy(review = PairingReview(peer, code)) }
            val accepted = decision.await()
            approval = null
            _state.update { it.copy(review = null) }
            accepted
        }
        _state.update { it.copy(notice = R.string.paired) }
    }

    fun approve() { approval?.complete(true) }

    fun connect(agent: TrustedAgent, manual: ManualAgentAddress? = null) {
        if (operation != null || state.value.busy) return
        launchOperation(R.string.connection_failed) {
            require(runInterruptible(Dispatchers.IO) { trust.list().contains(agent) })
            val address = manual ?: agent.controlHost?.let { ManualAgentAddress(it, "8271") }
            val endpoint = address?.let { runInterruptible(Dispatchers.IO) { it.resolve() } }
                ?: discovery.controlEndpoint(agent.controlServiceName())
            AgentControlSession.connect(endpoint, agent, identity).use { connection ->
                session = connection
                _state.update { it.copy(connected = agent, busy = false) }
                while (true) {
                    delay(15_000)
                    connection.ping()
                }
            }
        }
    }

    fun execute(action: TileAction) = send { active ->
        when (active.execute(action)) {
            AudioOutcome.Applied -> R.string.action_completed
            AudioOutcome.PermissionRequired -> R.string.action_permission
            AudioOutcome.RateLimited -> R.string.action_rate_limit
            AudioOutcome.Rejected -> R.string.action_rejected
        }
    }

    fun openResource(bindings: List<ResourceBinding>) {
        val agent = state.value.connected?.peer?.id ?: return notice(R.string.control_unavailable)
        val selected = bindings.firstOrNull { it.agentID.equals(agent, ignoreCase = true) }
            ?: return notice(R.string.resource_wrong_agent)
        send { active -> resourceResult(active.openResource(selected)) }
    }

    fun runMacro(macro: ResourceMacro) {
        val agent = state.value.connected?.peer?.id ?: return notice(R.string.control_unavailable)
        send { active ->
            stopMacroRequested = false
            _state.update { it.copy(macroRunning = true) }
            try {
                when (val result = withTimeout(45_000) {
                    macro.run(agent, { stopMacroRequested || active !== session }, { delay(500) }, active::openResource)
                }) {
                    ResourceMacroResult.Completed -> R.string.macro_completed
                    ResourceMacroResult.WrongAgent -> R.string.resource_wrong_agent
                    ResourceMacroResult.Stopped -> R.string.macro_stopped
                    is ResourceMacroResult.Failed -> resourceResult(result.code)
                }
            } finally {
                _state.update { it.copy(macroRunning = false) }
            }
        }
    }

    fun stopMacro() { stopMacroRequested = true }

    private fun resourceResult(code: String?): Int = when (code) {
        null -> R.string.resource_opened
        "unauthorized", "resourceApprovalRequired" -> R.string.resource_permission
        "resourceNotFound" -> R.string.resource_missing
        "resourceChanged" -> R.string.resource_changed
        "resourceUnsupported", "methodNotSupported" -> R.string.resource_unsupported
        "rateLimited" -> R.string.action_rate_limit
        "requestTimeout" -> R.string.action_unknown
        else -> R.string.action_rejected
    }

    fun loadResources() {
        val agent = state.value.connected ?: return notice(R.string.control_unavailable)
        send { active ->
            val resources = active.resources(agent.peer.id)
            if (active === session) _state.update { it.copy(resources = resources.orEmpty()) }
            if (resources == null) R.string.resource_permission else R.string.resource_catalog_loaded
        }
    }

    suspend fun publishedDeck(): Deck? {
        val active = session ?: return null
        val agent = state.value.connected?.peer?.id ?: return null
        val deck = active.studioDeck(agent) ?: return null
        return deck.takeIf { active === session && state.value.connected?.peer?.id == agent }
    }

    private fun send(operation: suspend (AgentControlSession) -> Int) {
        val active = session ?: return notice(R.string.control_unavailable)
        if (command?.isActive == true) return
        command = scope.launch {
            _state.update { it.copy(sending = true) }
            try {
                notice(operation(active))
            } catch (_: TimeoutCancellationException) {
                disconnect()
                notice(R.string.action_unknown)
            } catch (cancelled: CancellationException) {
                notice(R.string.action_unknown)
                throw cancelled
            } catch (_: Exception) {
                disconnect()
                notice(R.string.action_unknown)
            } finally {
                _state.update { it.copy(sending = false) }
            }
        }
    }

    fun forget(agent: TrustedAgent) {
        if (operation != null || state.value.busy) return
        launchOperation(R.string.operation_error) {
            runInterruptible(Dispatchers.IO) { trust.forget(agent) }
        }
    }

    fun disconnect() {
        discardPairingAddress()
        approval?.cancel()
        command?.cancel()
        operation?.cancel()
        session?.close()
        _state.update { it.copy(connected = null, review = null, resources = emptyList()) }
    }

    fun notice(resource: Int) { _state.update { it.copy(notice = resource) } }

    private suspend fun refreshTrust() {
        try {
            val known = runInterruptible(Dispatchers.IO) { trust.list() }
            _state.update { it.copy(trusted = known) }
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            _state.update { it.copy(trusted = emptyList(), notice = R.string.trust_failed) }
        }
    }

    private fun launchOperation(error: Int, block: suspend () -> Unit) {
        _state.update { it.copy(busy = true, notice = null) }
        operation = scope.launch {
            try {
                block()
            } catch (_: TimeoutCancellationException) {
                notice(error)
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (_: Exception) {
                notice(error)
            } finally {
                approval = null
                session = null
                operation = null
                _state.update { it.copy(busy = false, review = null, connected = null, resources = emptyList()) }
                if (error == R.string.pairing_failed || error == R.string.operation_error) refreshTrust()
            }
        }
    }
}
