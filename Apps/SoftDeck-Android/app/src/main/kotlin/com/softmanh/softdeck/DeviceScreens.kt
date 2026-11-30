package com.softmanh.softdeck

import android.Manifest
import android.content.pm.PackageManager
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.softmanh.softdeck.core.Backup
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.runInterruptible

@Composable
internal fun DevicesScreen(model: WorkspaceViewModel) {
    val nearby by model.nearby.collectAsStateWithLifecycle()
    val desktop = model.desktop
    val remote by desktop.state.collectAsStateWithLifecycle()
    val context = LocalContext.current
    var pasteInvitation by remember { mutableStateOf(false) }
    var showCamera by remember { mutableStateOf(false) }
    var readingImage by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val cameraPermission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        if (granted) showCamera = true else desktop.notice(R.string.camera_denied)
    }
    val openQr = rememberLauncherForActivityResult(ActivityResultContracts.GetContent()) { uri ->
        if (uri != null) scope.launch {
            readingImage = true
            try {
                val raw = runInterruptible(Dispatchers.IO) {
                    requireNotNull(context.contentResolver.openInputStream(uri)).use(::decodePairingQr)
                }
                desktop.pair(raw)
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (_: Exception) {
                desktop.notice(R.string.qr_image_error)
            } finally {
                readingImage = false
            }
        }
    }
    var forgetAgent by remember { mutableStateOf<TrustedAgent?>(null) }
    var manualAgent by remember { mutableStateOf<TrustedAgent?>(null) }
    val available = !remote.busy && remote.connected == null && !readingImage
    DisposableEffect(Unit) { onDispose { model.stopScan() } }

    Column(Modifier.verticalScroll(rememberScrollState()).padding(20.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Text(stringResource(R.string.devices), style = MaterialTheme.typography.headlineMedium)
        Button(onClick = model::toggleScan) {
            Text(stringResource(if (nearby == null) R.string.scan else R.string.stop_scan))
        }
        nearby?.let { result ->
            when {
                result.failed -> Text(stringResource(R.string.scan_error))
                result.services.isEmpty() -> Text(stringResource(R.string.scan_empty))
            }
            for (service in result.services) {
                OutlinedCard(Modifier.fillMaxWidth()) {
                    ListItem(headlineContent = { Text(service.serviceName) },
                        supportingContent = { Text(stringResource(R.string.unverified_service)) })
                }
            }
        }
        HorizontalDivider()
        Text(stringResource(R.string.pairing_help))
        Button(enabled = available, onClick = {
            if (ContextCompat.checkSelfPermission(context, Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) {
                showCamera = true
            } else {
                cameraPermission.launch(Manifest.permission.CAMERA)
            }
        }) { Text(stringResource(R.string.scan_qr)) }
        OutlinedButton(enabled = available, onClick = { openQr.launch("image/*") }) {
            Text(stringResource(R.string.open_qr_image))
        }
        OutlinedButton(enabled = available, onClick = { pasteInvitation = true }) {
            Text(stringResource(R.string.paste_invitation))
        }
        if (remote.busy) {
            LinearProgressIndicator(Modifier.fillMaxWidth())
            TextButton(onClick = desktop::disconnect) { Text(stringResource(R.string.cancel)) }
        }
        remote.notice?.let { Text(stringResource(it)) }
        remote.connected?.let {
            Text(stringResource(R.string.connected_to, it.peer.name))
            OutlinedButton(onClick = desktop::disconnect) { Text(stringResource(R.string.disconnect)) }
        }
        if (remote.trusted.isNotEmpty()) Text(stringResource(R.string.trusted_desktops),
            style = MaterialTheme.typography.titleMedium)
        for (agent in remote.trusted) {
            OutlinedCard(Modifier.fillMaxWidth()) {
                Column(Modifier.padding(12.dp)) {
                    Text(agent.peer.name, style = MaterialTheme.typography.titleSmall)
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        TextButton(enabled = available, onClick = { desktop.connect(agent) }) {
                            Text(stringResource(R.string.connect))
                        }
                    }
                    TextButton(enabled = available, onClick = { manualAgent = agent }) {
                        Text(stringResource(R.string.connect_by_address))
                    }
                    TextButton(enabled = available, onClick = { forgetAgent = agent }) {
                        Text(stringResource(R.string.forget))
                    }
                }
            }
        }
    }
    if (showCamera) {
        PairingCamera(
            onDismiss = { showCamera = false },
            onUnavailable = {
                showCamera = false
                desktop.notice(R.string.qr_unavailable)
            },
            onResult = { raw ->
                showCamera = false
                desktop.pair(raw)
            },
        )
    }
    var manualInvitation by remember { mutableStateOf<String?>(null) }
    if (pasteInvitation) {
        var text by remember { mutableStateOf("") }
        AlertDialog(onDismissRequest = { pasteInvitation = false },
            title = { Text(stringResource(R.string.paste_invitation)) },
            text = {
                OutlinedTextField(value = text, onValueChange = { text = it.take(2048) },
                    visualTransformation = PasswordVisualTransformation(),
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password),
                    label = { Text(stringResource(R.string.invitation)) }, singleLine = true)
            },
            confirmButton = {
                TextButton(enabled = text.isNotBlank(), onClick = {
                    pasteInvitation = false
                    desktop.pair(text)
                }) { Text(stringResource(R.string.connect)) }
            },
            dismissButton = {
                TextButton(enabled = text.isNotBlank(), onClick = {
                    pasteInvitation = false
                    manualInvitation = text
                }) { Text(stringResource(R.string.connect_by_address)) }
            },
        )
    }
    val enteredInvitation = manualInvitation
    val selectedAgent = manualAgent
    if (enteredInvitation != null || selectedAgent != null || remote.pairingNeedsAddress && !remote.busy) {
        AgentAddressDialog(
            portLabel = if (selectedAgent == null) R.string.pairing_port else R.string.control_port,
            onDismiss = {
                manualInvitation = null
                manualAgent = null
                desktop.discardPairingAddress()
            },
            onConnect = { address ->
                manualInvitation = null
                manualAgent = null
                when {
                    enteredInvitation != null -> desktop.pair(enteredInvitation, address)
                    selectedAgent != null -> desktop.connect(selectedAgent, address)
                    else -> desktop.pairWithAddress(address)
                }
            },
        )
    }
    remote.review?.let { review ->
        AlertDialog(onDismissRequest = desktop::disconnect,
            title = { Text(stringResource(R.string.pairing_review, review.peer.name)) },
            text = { Text(stringResource(R.string.pairing_compare, review.code)) },
            confirmButton = { TextButton(onClick = desktop::approve) { Text(stringResource(R.string.codes_match)) } },
            dismissButton = { TextButton(onClick = desktop::disconnect) { Text(stringResource(R.string.cancel)) } },
        )
    }
    forgetAgent?.let { agent ->
        AlertDialog(onDismissRequest = { forgetAgent = null },
            title = { Text(stringResource(R.string.forget)) },
            text = { Text(stringResource(R.string.forget_help, agent.peer.name)) },
            confirmButton = { TextButton(onClick = {
                forgetAgent = null
                desktop.forget(agent)
            }) { Text(stringResource(R.string.forget)) } },
            dismissButton = { TextButton(onClick = { forgetAgent = null }) { Text(stringResource(R.string.cancel)) } },
        )
    }
}

@Composable
private fun AgentAddressDialog(portLabel: Int, onDismiss: () -> Unit, onConnect: (ManualAgentAddress) -> Unit) {
    var host by remember { mutableStateOf("") }
    var port by remember { mutableStateOf("") }
    AlertDialog(onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.connect_by_address)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedTextField(host, { host = it.take(254) }, label = { Text(stringResource(R.string.lan_host)) },
                    singleLine = true)
                OutlinedTextField(port, { port = it.filter(Char::isDigit).take(5) },
                    label = { Text(stringResource(portLabel)) }, singleLine = true,
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number))
            }
        },
        confirmButton = {
            TextButton(enabled = host.isNotBlank() && (port.toIntOrNull() ?: 0) in 1..65535,
                onClick = { onConnect(ManualAgentAddress(host, port)) }) { Text(stringResource(R.string.connect)) }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.cancel)) } },
    )
}

@Composable
internal fun SettingsScreen(model: WorkspaceViewModel) {
    val fingerprint by model.fingerprint.collectAsStateWithLifecycle()
    val pending by model.pendingImport.collectAsStateWithLifecycle()
    var recovery by remember { mutableStateOf("") }
    var showRecovery by remember { mutableStateOf(false) }
    val export = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/json")) { uri ->
        if (uri != null) model.export(uri, recovery)
    }
    val open = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) model.previewImport(uri, recovery)
    }

    Column(Modifier.verticalScroll(rememberScrollState()).padding(20.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Text(stringResource(R.string.security_center), style = MaterialTheme.typography.headlineMedium)
        OutlinedButton(onClick = { model.loadIdentity() }) { Text(stringResource(R.string.local_identity)) }
        fingerprint?.let { value ->
            Text(stringResource(R.string.fingerprint), style = MaterialTheme.typography.titleSmall)
            Text(value, style = MaterialTheme.typography.bodySmall)
        }
        HorizontalDivider()
        Text(stringResource(R.string.backup), style = MaterialTheme.typography.headlineSmall)
        Text(stringResource(R.string.backup_scope))
        OutlinedTextField(
            value = recovery, onValueChange = { recovery = it.take(80) },
            modifier = Modifier.fillMaxWidth(),
            label = { Text(stringResource(R.string.recovery_code)) },
            visualTransformation = if (showRecovery) VisualTransformation.None else PasswordVisualTransformation(),
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password), singleLine = true,
        )
        TextButton(onClick = { showRecovery = !showRecovery }) {
            Text(stringResource(if (showRecovery) R.string.hide_code else R.string.show_code))
        }
        OutlinedButton(onClick = {
            recovery = Backup.generateRecoveryCode()
            showRecovery = true
        }) { Text(stringResource(R.string.generate_code)) }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Button(enabled = recovery.trim().length == 44, onClick = { export.launch("SoftDeck-Android-Backup.json") }) {
                Text(stringResource(R.string.export_backup))
            }
            OutlinedButton(enabled = recovery.trim().length == 44, onClick = { open.launch(arrayOf("application/json")) }) {
                Text(stringResource(R.string.open_backup))
            }
        }
    }
    pending?.let { preview ->
        AlertDialog(
            onDismissRequest = model::cancelImport,
            title = { Text(stringResource(R.string.restore_preview)) },
            text = { Text(pluralStringResource(R.plurals.restore_count, preview.profiles.size, preview.profiles.size)) },
            confirmButton = {
                TextButton(onClick = { model.importCopies() }) { Text(stringResource(R.string.restore_copies)) }
            },
            dismissButton = { TextButton(onClick = model::cancelImport) { Text(stringResource(R.string.cancel)) } },
        )
    }
}
