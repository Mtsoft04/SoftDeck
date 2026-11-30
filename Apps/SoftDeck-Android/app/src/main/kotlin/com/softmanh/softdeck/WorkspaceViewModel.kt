package com.softmanh.softdeck

import android.content.ContentResolver
import android.net.Uri
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.softmanh.softdeck.core.Backup
import com.softmanh.softdeck.core.Deck
import com.softmanh.softdeck.core.Folder
import com.softmanh.softdeck.core.Profile
import com.softmanh.softdeck.core.Workspace
import java.io.ByteArrayOutputStream
import java.util.UUID
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.catch
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext

internal class WorkspaceViewModel(
    private val repository: WorkspaceRepository,
    private val discovery: DeviceDiscovery,
    private val identity: LocalIdentity,
    private val resolver: ContentResolver,
    trust: AgentTrustStore,
) : ViewModel() {
    private val _workspace = MutableStateFlow<Workspace?>(null)
    val workspace = _workspace.asStateFlow()
    private val _workspaceError = MutableStateFlow(false)
    val workspaceError = _workspaceError.asStateFlow()
    private val _feedback = MutableStateFlow<Int?>(null)
    val feedback = _feedback.asStateFlow()
    private val _nearby = MutableStateFlow<DiscoveryResults?>(null)
    val nearby = _nearby.asStateFlow()
    private val _fingerprint = MutableStateFlow<String?>(null)
    val fingerprint = _fingerprint.asStateFlow()
    private val _pendingImport = MutableStateFlow<Workspace?>(null)
    val pendingImport = _pendingImport.asStateFlow()
    private var scan: Job? = null
    private val operations = Mutex()
    val desktop = DesktopConnections(viewModelScope, discovery, identity, trust)

    init {
        desktop.loadTrusted()
        viewModelScope.launch {
            repository.workspace.catch { _workspaceError.value = true }.collect { _workspace.value = it }
        }
        viewModelScope.launch {
            desktop.state.map { it.connected?.peer?.id }.distinctUntilChanged().collectLatest { agent ->
                if (agent == null) return@collectLatest
                while (true) {
                    delay(15_000)
                    val followed = _workspace.value?.profiles.orEmpty().any { profile ->
                        profile.decks.any { it.studio?.agentID?.equals(agent, ignoreCase = true) == true }
                    }
                    if (followed) {
                        try {
                            val incoming = desktop.publishedDeck()
                            val source = incoming?.studio
                            if (incoming != null && source != null && _workspace.value?.profiles.orEmpty().any { profile ->
                                    profile.decks.any { existing ->
                                        val origin = existing.studio
                                        origin?.agentID == source.agentID && origin.deckID == source.deckID &&
                                            origin.revision < source.revision
                                    }
                                }) storePublished(incoming)
                        } catch (timeout: kotlinx.coroutines.TimeoutCancellationException) {
                            desktop.disconnect()
                        } catch (cancelled: CancellationException) {
                            throw cancelled
                        } catch (_: Exception) {
                            _feedback.value = R.string.studio_share_needed
                        }
                    }
                }
            }
        }
    }

    fun importStudioDeck(profileId: String) = operation {
        val incoming = desktop.publishedDeck()
        if (incoming == null) {
            _feedback.value = R.string.studio_share_needed
            return@operation
        }
        storePublished(incoming, profileId)
        _feedback.value = R.string.studio_deck_saved
    }

    private suspend fun storePublished(incoming: Deck, intoProfile: String? = null) {
        val source = requireNotNull(incoming.studio)
        repository.update { workspace ->
            workspace.copy(profiles = workspace.profiles.map { profile ->
                if (intoProfile != null && profile.id != intoProfile) return@map profile
                val previous = profile.decks.firstOrNull {
                    val origin = it.studio
                    origin?.agentID == source.agentID && origin.deckID == source.deckID
                }
                when {
                    previous == null && intoProfile == null -> profile
                    previous == null -> profile.copy(decks = profile.decks + incoming)
                    requireNotNull(previous.studio).revision < source.revision ->
                        profile.copy(decks = profile.decks.map {
                            if (it.id == previous.id) incoming.copy(id = previous.id, folder = previous.folder) else it
                        })
                    else -> profile
                }
            })
        }
    }

    fun dismissFeedback() { _feedback.value = null }

    fun update(transform: (Workspace) -> Workspace) = operation {
        repository.update(transform)
    }

    fun toggleScan() {
        if (scan != null) {
            stopScan()
        } else {
            _nearby.value = DiscoveryResults()
            scan = viewModelScope.launch {
                discovery.observe().collect { _nearby.value = it }
            }
        }
    }

    fun stopScan() {
        scan?.cancel()
        scan = null
        _nearby.value = null
    }

    fun loadIdentity() = operation {
        _fingerprint.value = withContext(Dispatchers.IO) { identity.fingerprint() }
    }

    fun export(uri: Uri, recovery: String) = operation {
        val snapshot = requireNotNull(_workspace.value)
        withContext(Dispatchers.IO) {
            val file = Backup.exportWorkspace(snapshot, recovery)
            requireNotNull(resolver.openOutputStream(uri, "wt")).use { it.write(file) }
        }
        _feedback.value = R.string.backup_written
    }

    fun previewImport(uri: Uri, recovery: String) = operation {
        _pendingImport.value = null
        val archive = withContext(Dispatchers.IO) {
            val bytes = requireNotNull(resolver.openInputStream(uri)).use { input ->
                val output = ByteArrayOutputStream()
                val buffer = ByteArray(8192)
                while (true) {
                    val read = input.read(buffer)
                    if (read == -1) break
                    require(output.size() + read <= Backup.MAX_FILE_BYTES)
                    output.write(buffer, 0, read)
                }
                output.toByteArray()
            }
            Backup.importWorkspace(bytes, recovery)
        }
        _pendingImport.value = archive
    }

    fun cancelImport() { _pendingImport.value = null }

    fun importCopies() = operation {
        val preview = _pendingImport.value ?: return@operation
        val copies = preview.profiles.map { profile ->
            val ids = profile.folders.associate { it.id to UUID.randomUUID().toString() }
            Profile(name = profile.name,
                folders = profile.folders.map { Folder(requireNotNull(ids[it.id]), it.name, ids[it.parent]) },
                decks = profile.decks.map { Deck(name = it.name, folder = ids[it.folder], tiles = it.tiles) })
        }
        repository.update { it.copy(profiles = it.profiles + copies) }
        _pendingImport.value = null
        _feedback.value = R.string.backup_imported
    }

    private fun operation(block: suspend () -> Unit): Job = viewModelScope.launch {
        try {
            operations.withLock { block() }
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            _feedback.value = R.string.operation_error
        }
    }
}
