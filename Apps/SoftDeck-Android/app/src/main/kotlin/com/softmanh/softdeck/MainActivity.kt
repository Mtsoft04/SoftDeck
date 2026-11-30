package com.softmanh.softdeck

import android.os.Bundle
import android.graphics.BitmapFactory
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.lifecycle.viewmodel.initializer
import androidx.lifecycle.viewmodel.viewModelFactory
import androidx.navigation.NavGraph.Companion.findStartDestination
import androidx.navigation.NavHostController
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.currentBackStackEntryAsState
import androidx.navigation.compose.rememberNavController
import com.softmanh.softdeck.core.Deck
import com.softmanh.softdeck.core.Folder
import com.softmanh.softdeck.core.Profile
import com.softmanh.softdeck.core.ResourceBinding
import com.softmanh.softdeck.core.ResourceMacro
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.layout.heightIn
import com.softmanh.softdeck.core.Tile
import com.softmanh.softdeck.core.TileAction
import kotlinx.serialization.Serializable

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val context = applicationContext
        val factory = viewModelFactory {
            initializer {
                WorkspaceViewModel(
                    WorkspaceRepository.local(context), DeviceDiscovery(context), LocalIdentity(), context.contentResolver,
                    AgentTrustStore(context),
                )
            }
        }
        setContent {
            val model = viewModel<WorkspaceViewModel>(factory = factory)
            MaterialTheme(colorScheme = darkColorScheme(
                primary = Color(0xFF76E1C6),
                onPrimary = Color(0xFF002D25),
                background = Color(0xFF111518),
                surface = Color(0xFF191F23),
                secondaryContainer = Color(0xFF25413D),
                onSecondaryContainer = Color(0xFFD0F4EC),
            )) { SoftDeck(model) }
        }
    }
}

@Serializable private data object LibraryRoute
@Serializable private data object DevicesRoute
@Serializable private data object SettingsRoute

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun SoftDeck(model: WorkspaceViewModel) {
    val nav = rememberNavController()
    val entry by nav.currentBackStackEntryAsState()
    val feedback by model.feedback.collectAsStateWithLifecycle()
    val snackbar = remember { SnackbarHostState() }
    val message = feedback?.let { stringResource(it) }
    LaunchedEffect(message) {
        if (message != null) {
            snackbar.showSnackbar(message)
            model.dismissFeedback()
        }
    }
    LifecycleEventEffect(Lifecycle.Event.ON_STOP) {
        model.stopScan()
        model.desktop.disconnect()
    }

    Scaffold(
        topBar = { TopAppBar(title = { Text(stringResource(R.string.app_name)) }) },
        bottomBar = {
            NavigationBar {
                val destination = entry?.destination?.route.orEmpty()
                NavigationBarItem(
                    selected = destination == LibraryRoute::class.qualifiedName,
                    onClick = { nav.select(LibraryRoute) },
                    icon = { Text("▦") }, label = { Text(stringResource(R.string.library)) },
                )
                NavigationBarItem(
                    selected = destination == DevicesRoute::class.qualifiedName,
                    onClick = { nav.select(DevicesRoute) },
                    icon = { Text("◉") }, label = { Text(stringResource(R.string.devices)) },
                )
                NavigationBarItem(
                    selected = destination == SettingsRoute::class.qualifiedName,
                    onClick = { nav.select(SettingsRoute) },
                    icon = { Text("⚙") }, label = { Text(stringResource(R.string.settings)) },
                )
            }
        },
        snackbarHost = { SnackbarHost(snackbar) },
    ) { insets ->
        NavHost(nav, startDestination = LibraryRoute, modifier = Modifier.padding(insets)) {
            composable<LibraryRoute> { LibraryScreen(model) }
            composable<DevicesRoute> { DevicesScreen(model) }
            composable<SettingsRoute> { SettingsScreen(model) }
        }
    }
}

private fun <T : Any> NavHostController.select(route: T) = navigate(route) {
    popUpTo(graph.findStartDestination().id) { saveState = true }
    launchSingleTop = true
    restoreState = true
}

private enum class CreateItem { Profile, Folder, Deck }

@Composable
private fun LibraryScreen(model: WorkspaceViewModel) {
    val state by model.workspace.collectAsStateWithLifecycle()
    val failed by model.workspaceError.collectAsStateWithLifecycle()
    val workspace = state
    if (workspace == null) {
        Box(Modifier.padding(20.dp)) {
            Text(stringResource(if (failed) R.string.workspace_error else R.string.workspace_loading))
        }
        return
    }
    var profileId by rememberSaveable { mutableStateOf<String?>(null) }
    var folderId by rememberSaveable { mutableStateOf<String?>(null) }
    var deckId by rememberSaveable { mutableStateOf<String?>(null) }
    var create by remember { mutableStateOf<CreateItem?>(null) }
    var rename by remember { mutableStateOf(false) }
    var confirmDelete by remember { mutableStateOf(false) }
    val resourceCatalog = remember(workspace) {
        workspace.profiles.flatMap { it.decks }.filter { it.studio != null }
            .flatMap { it.tiles }.filter { it.resources.isNotEmpty() }.distinctBy { it.resources }
    }
    val profile = workspace.profiles.find { it.id == profileId }
    val folder = profile?.folders?.find { it.id == folderId }
    val deck = profile?.decks?.find { it.id == deckId }

    fun up() {
        when {
            deckId != null -> deckId = null
            folderId != null -> folderId = folder?.parent
            else -> profileId = null
        }
    }
    BackHandler(profileId != null) { up() }

    if (profile != null && deck != null) {
        DeckScreen(deck, model.desktop, resourceCatalog, onBack = { up() }, onRename = { rename = true }, onDelete = { confirmDelete = true }) { slot, tile ->
            model.update { current ->
                val owner = requireNotNull(current.profiles.find { it.id == profile.id })
                val decks = owner.decks.map { candidate ->
                    when {
                        candidate.id != deck.id -> candidate
                        tile != null -> candidate.replacing(tile)
                        else -> candidate.copy(tiles = candidate.tiles.filterNot { it.slot == slot })
                    }
                }
                current.replacing(owner.copy(decks = decks))
            }
        }
    } else {
        LazyColumn(contentPadding = PaddingValues(20.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            item {
                if (profile != null) TextButton(onClick = { up() }) { Text(stringResource(R.string.back)) }
                Text(folder?.name ?: profile?.name ?: stringResource(R.string.profiles),
                    style = MaterialTheme.typography.headlineMedium)
            }
            if (profile == null) {
                if (workspace.profiles.isEmpty()) item { Text(stringResource(R.string.no_profiles)) }
                item {
                    Button(onClick = { create = CreateItem.Profile }, Modifier.testTag("create-profile")) {
                        Text(stringResource(R.string.new_profile))
                    }
                }
                items(workspace.profiles, key = Profile::id) { item ->
                    LibraryItem(item.name, pluralStringResource(R.plurals.count_decks, item.decks.size, item.decks.size)) {
                        profileId = item.id
                    }
                }
            } else {
                item {
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Button(onClick = { create = CreateItem.Deck }) { Text(stringResource(R.string.new_deck)) }
                        OutlinedButton(onClick = { create = CreateItem.Folder }) {
                            Text(stringResource(R.string.new_folder))
                        }
                    }
                    if (folder == null) OutlinedButton(onClick = { model.importStudioDeck(profile.id) }) {
                        Text(stringResource(R.string.studio_download))
                    }
                }
                item {
                    val empty = if (folder == null) profile.folders.isEmpty() && profile.decks.isEmpty()
                    else profile.folders.none { it.parent == folder.id } && profile.decks.none { it.folder == folder.id }
                    ItemCommands(onRename = { rename = true }, onDelete = { confirmDelete = true }, canDelete = empty)
                }
                items(profile.folders.filter { it.parent == folderId }, key = Folder::id) { item ->
                    LibraryItem(item.name, stringResource(R.string.folder)) { folderId = item.id }
                }
                items(profile.decks.filter { it.folder == folderId }, key = Deck::id) { item ->
                    LibraryItem(item.name, stringResource(R.string.deck)) { deckId = item.id }
                }
            }
        }
    }

    create?.let { type ->
        val label = when (type) {
            CreateItem.Profile -> R.string.new_profile
            CreateItem.Folder -> R.string.new_folder
            CreateItem.Deck -> R.string.new_deck
        }
        NameDialog(label, onDismiss = { create = null }) { name ->
            val ownerId = profileId
            val parentId = folderId
            model.update { state ->
                if (type == CreateItem.Profile) {
                    state.copy(profiles = state.profiles + Profile(name = name))
                } else {
                    val owner = requireNotNull(state.profiles.find { it.id == ownerId })
                    val next = when (type) {
                        CreateItem.Folder -> owner.copy(folders = owner.folders + Folder(name = name, parent = parentId))
                        CreateItem.Deck -> owner.copy(decks = owner.decks + Deck(name = name, folder = parentId))
                        CreateItem.Profile -> owner
                    }
                    state.replacing(next)
                }
            }
            create = null
        }
    }

    if (rename && profile != null) {
        NameDialog(R.string.rename, initial = deck?.name ?: folder?.name ?: profile.name,
            onDismiss = { rename = false }) { name ->
            model.update { state ->
                val owner = requireNotNull(state.profiles.find { it.id == profile.id })
                val edited = when {
                    deck != null -> owner.copy(decks = owner.decks.map { if (it.id == deck.id) it.copy(name = name) else it })
                    folder != null -> owner.copy(folders = owner.folders.map {
                        if (it.id == folder.id) it.copy(name = name) else it
                    })
                    else -> owner.copy(name = name)
                }
                state.replacing(edited)
            }
            rename = false
        }
    }
    if (confirmDelete && profile != null) {
        AlertDialog(onDismissRequest = { confirmDelete = false },
            title = { Text(stringResource(R.string.delete)) },
            text = { Text(stringResource(R.string.delete_item, deck?.name ?: folder?.name ?: profile.name)) },
            confirmButton = {
                TextButton(onClick = {
                    model.update { state ->
                        val owner = requireNotNull(state.profiles.find { it.id == profile.id })
                        when {
                            deck != null -> state.replacing(owner.copy(decks = owner.decks.filterNot { it.id == deck.id }))
                            folder != null -> state.replacing(owner.copy(
                                folders = owner.folders.filterNot { it.id == folder.id },
                            ))
                            else -> {
                                require(owner.folders.isEmpty() && owner.decks.isEmpty())
                                state.copy(profiles = state.profiles.filterNot { it.id == profile.id })
                            }
                        }
                    }
                    confirmDelete = false
                    up()
                }) { Text(stringResource(R.string.delete)) }
            },
            dismissButton = {
                TextButton(onClick = { confirmDelete = false }) { Text(stringResource(R.string.cancel)) }
            },
        )
    }
}

@Composable
private fun LibraryItem(title: String, caption: String, onClick: () -> Unit) {
    OutlinedCard(onClick = onClick, modifier = Modifier.fillMaxWidth()) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(title, style = MaterialTheme.typography.titleMedium)
            Text(caption, style = MaterialTheme.typography.bodySmall)
        }
    }
}

@Composable
private fun DeckScreen(deck: Deck, desktop: DesktopConnections, catalog: List<Tile>, onBack: () -> Unit, onRename: () -> Unit,
    onDelete: () -> Unit, onSave: (Int, Tile?) -> Unit) {
    val remote by desktop.state.collectAsStateWithLifecycle()
    var editing by rememberSaveable(deck.id) { mutableStateOf(false) }
    var editedSlot by remember { mutableStateOf<Int?>(null) }
    var localNotice by remember { mutableStateOf<Int?>(null) }
    val origin = deck.studio
    val cells = deck.tiles.associateBy(Tile::slot)
    Column(Modifier.fillMaxSize().padding(20.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        TextButton(onClick = onBack) { Text(stringResource(R.string.back)) }
        Text(deck.name, style = MaterialTheme.typography.headlineMedium)
        Text(remote.connected?.let { stringResource(R.string.connected_to, it.peer.name) }
            ?: stringResource(R.string.control_unavailable))
        if (origin == null) {
            ItemCommands(onRename = onRename, onDelete = onDelete, canDelete = true)
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Button(onClick = { editing = !editing; localNotice = null }) {
                    Text(stringResource(if (editing) R.string.done else R.string.edit_deck))
                }
                if (editing) OutlinedButton(onClick = desktop::loadResources, enabled = !remote.sending) {
                    Text(stringResource(R.string.resource_catalog_load))
                }
            }
        } else {
            Text(stringResource(R.string.studio_revision, origin.revision))
            TextButton(onClick = onDelete) { Text(stringResource(R.string.delete)) }
        }
        if (remote.macroRunning) {
            OutlinedButton(onClick = desktop::stopMacro) { Text(stringResource(R.string.macro_stop)) }
        }
        (localNotice ?: remote.notice)?.let {
            Text(stringResource(it), color = MaterialTheme.colorScheme.primary)
        }
        LazyVerticalGrid(columns = deck.columns?.let { GridCells.Fixed(it.coerceAtMost(6)) } ?: GridCells.Adaptive(98.dp), horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)) {
            items(deck.slots) { slot ->
                val tile = cells[slot]
                val macro = tile?.macro
                FilledTonalButton(
                    onClick = {
                        if (editing) editedSlot = slot
                        else if (macro != null) {
                            localNotice = null
                            desktop.runMacro(macro)
                        } else if (tile != null && tile.resources.isNotEmpty()) {
                            localNotice = null
                            desktop.openResource(tile.resources)
                        } else if (tile?.action == TileAction.Label) localNotice = R.string.label_only
                        else if (tile != null) {
                            localNotice = null
                            desktop.execute(tile.action)
                        }
                    },
                    enabled = editing || tile?.enabled == true && !remote.sending,
                    contentPadding = PaddingValues(8.dp),
                    modifier = Modifier.testTag("tile-$slot"),
                ) {
                    Column {
                        tile?.icon?.let { key -> deck.icons[key]?.let { StudioTileImage(it) } }
                        Text(tile?.title ?: stringResource(R.string.empty_tile), maxLines = 2)
                        if (macro != null) {
                            Text(stringResource(R.string.macro_steps, macro.steps.size),
                                style = MaterialTheme.typography.labelSmall)
                        }
                        if (tile != null && tile.resources.isNotEmpty() && tile.resources.none {
                                it.agentID.equals(remote.connected?.peer?.id, ignoreCase = true)
                            }) Text(stringResource(R.string.resource_offline), style = MaterialTheme.typography.labelSmall)
                    }
                }
            }
        }
    }
    editedSlot?.let { slot ->
        TileDialog(cells[slot], catalog, remote.resources, onDismiss = { editedSlot = null },
            onRemove = {
                onSave(slot, null)
                editedSlot = null
            },
            onSave = { title, action, resources, macro ->
                val original = cells[slot]
                onSave(slot, Tile(slot, title, action, resources = resources, enabled = original?.enabled ?: true,
                    icon = original?.icon, macro = macro))
                editedSlot = null
            })
    }
}

@Composable
private fun StudioTileImage(encoded: String) {
    val image = remember(encoded) {
        runCatching {
            val bytes = java.util.Base64.getDecoder().decode(encoded)
            val options = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size, options)
            require(options.outWidth in 1..512 && options.outHeight in 1..512)
            options.inJustDecodeBounds = false
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size, options)?.asImageBitmap()
        }.getOrNull()
    }
    if (image != null) Image(image, contentDescription = null, modifier = Modifier.size(28.dp))
}

@Composable
private fun NameDialog(label: Int, initial: String = "", onDismiss: () -> Unit, onSave: (String) -> Unit) {
    var name by remember(initial) { mutableStateOf(initial) }
    AlertDialog(
        onDismissRequest = onDismiss, title = { Text(stringResource(label)) },
        text = {
            OutlinedTextField(name, { name = it.take(96) }, label = { Text(stringResource(R.string.name)) },
                singleLine = true, modifier = Modifier.testTag("name-field"))
        },
        confirmButton = {
            TextButton(enabled = name.isNotBlank(), onClick = { onSave(name.trim()) }) {
                Text(stringResource(R.string.save))
            }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.cancel)) } },
    )
}

@Composable
private fun ItemCommands(onRename: () -> Unit, onDelete: () -> Unit, canDelete: Boolean) {
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        TextButton(onClick = onRename) { Text(stringResource(R.string.rename)) }
        TextButton(onClick = onDelete, enabled = canDelete) { Text(stringResource(R.string.delete)) }
    }
}

@Composable
private fun TileDialog(tile: Tile?, catalog: List<Tile>, approved: List<ResourceChoice>, onDismiss: () -> Unit, onRemove: () -> Unit,
    onSave: (String, TileAction, List<ResourceBinding>, ResourceMacro?) -> Unit) {
    var title by remember { mutableStateOf(tile?.title.orEmpty()) }
    var action by remember { mutableStateOf(tile?.action ?: TileAction.Label) }
    var bindings by remember { mutableStateOf(tile?.resources.orEmpty()) }
    var steps by remember { mutableStateOf(tile?.macro?.steps.orEmpty()) }
    var macroMode by remember { mutableStateOf(tile?.macro != null) }
    var expanded by remember { mutableStateOf(false) }
    var query by remember { mutableStateOf("") }
    AlertDialog(
        onDismissRequest = onDismiss, title = { Text(stringResource(R.string.edit_tile)) },
        text = {
            Column(Modifier.heightIn(max = 420.dp).verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedTextField(title, { title = it.take(96) }, singleLine = true,
                    label = { Text(stringResource(R.string.name)) })
                if (approved.isNotEmpty() || catalog.isNotEmpty()) {
                    OutlinedTextField(query, { query = it.take(120) }, singleLine = true,
                        label = { Text(stringResource(R.string.resource_search)) })
                }
                Box {
                    OutlinedButton(onClick = { expanded = true }) {
                        Text(stringResource(when {
                            macroMode -> R.string.resource_macro
                            bindings.isEmpty() -> action.nameResource()
                            else -> R.string.resource_binding
                        }))
                    }
                    DropdownMenu(expanded, onDismissRequest = { expanded = false }) {
                        DropdownMenuItem(text = { Text(stringResource(R.string.resource_macro)) }, onClick = {
                            macroMode = true
                            action = TileAction.Label
                            bindings = emptyList()
                            expanded = false
                        })
                        TileAction.entries.forEach { candidate ->
                            DropdownMenuItem(text = { Text(stringResource(candidate.nameResource())) },
                                onClick = {
                                    macroMode = false
                                    steps = emptyList()
                                    action = candidate
                                    bindings = emptyList()
                                    expanded = false
                                })
                        }
                        approved.filter { resource ->
                            resource.title.contains(query, ignoreCase = true) && (!macroMode ||
                                steps.size < ResourceMacro.MAX_STEPS && steps.firstOrNull()?.agentID
                                    ?.equals(resource.binding.agentID, ignoreCase = true) != false)
                        }.forEach { resource ->
                            DropdownMenuItem(text = { Text("${resource.title} · ${resource.binding.mode}") },
                                onClick = {
                                    if (macroMode) steps = steps + resource.binding
                                    else bindings = bindings.filterNot { it.agentID == resource.binding.agentID } + resource.binding
                                    action = TileAction.Label
                                    if (title.isBlank()) title = resource.title
                                    expanded = false
                                })
                        }
                        catalog.filter { !macroMode && it.title.contains(query, ignoreCase = true) }.forEach { resource ->
                            DropdownMenuItem(text = { Text(resource.title) }, onClick = {
                                val owners = resource.resources.map(ResourceBinding::agentID).toSet()
                                bindings = bindings.filterNot { it.agentID in owners } + resource.resources
                                action = TileAction.Label
                                if (title.isBlank()) title = resource.title
                                expanded = false
                            })
                        }
                    }
                }
                if (macroMode) {
                    Text(stringResource(R.string.macro_help))
                    steps.forEachIndexed { index, binding ->
                        val name = approved.firstOrNull { it.binding == binding }?.title
                            ?: stringResource(R.string.resource_binding)
                        Text("${index + 1}. $name · ${binding.mode}")
                        Row {
                            TextButton(enabled = index > 0, onClick = {
                                steps = steps.toMutableList().apply { add(index - 1, removeAt(index)) }
                            }) { Text(stringResource(R.string.macro_move_up)) }
                            TextButton(onClick = { steps = steps.filterIndexed { position, _ -> position != index } }) {
                                Text(stringResource(R.string.delete))
                            }
                        }
                    }
                }
                if (tile != null) TextButton(onClick = onRemove) { Text(stringResource(R.string.clear_tile)) }
            }
        },
        confirmButton = {
            TextButton(enabled = title.isNotBlank() && (!macroMode || steps.size >= 2),
                onClick = { onSave(title.trim(), action, bindings, if (macroMode) ResourceMacro(steps) else null) }) {
                Text(stringResource(R.string.save))
            }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.cancel)) } },
    )
}

private fun TileAction.nameResource(): Int = when (this) {
    TileAction.Label -> R.string.label_only
    TileAction.VolumeUp -> R.string.volume_up
    TileAction.VolumeDown -> R.string.volume_down
    TileAction.Mute -> R.string.mute
    TileAction.Unmute -> R.string.unmute
}
