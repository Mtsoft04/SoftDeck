package com.softmanh.softdeck

import android.os.Bundle
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import com.softmanh.softdeck.core.TileAction
import com.softmanh.softdeck.core.ResourceMacro
import com.softmanh.softdeck.core.ResourceMacroResult
import java.io.File
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeNotNull
import org.junit.Test

class PhysicalAgentLanTest {
    @Test fun pairsAndControlsTheWindowsTestAgent() {
        val arguments = InstrumentationRegistry.getArguments()
        val invitation = arguments.getString("softdeckWindowsInvitation")
        assumeNotNull(invitation)
        val host = requireNotNull(arguments.getString("softdeckWindowsHost"))
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val identity = LocalIdentity()
        val store = AgentTrustStore(context)
        runBlocking {
            val data = File(context.filesDir, requireNotNull(invitation)).readText()
            val pairEndpoint = ManualAgentAddress(host, "8270").resolve()
            val controlEndpoint = ManualAgentAddress(host, "8271").resolve()
            val pair = AgentPairing(identity, store)
            val invitationData = PairingInvitation.parse(data)
            assertTrue(runCatching {
                pair.pair(invitationData.copy(pin = ByteArray(32).base64()), pairEndpoint) { _, _ -> false }
            }.isFailure)
            val paired = pair.pair(invitationData, pairEndpoint) { _, code ->
                InstrumentationRegistry.getInstrumentation().sendStatus(2, Bundle().apply {
                    putString("softdeckTestCode", code)
                })
                true
            }
            val agent = store.list().single { it.peer.id == paired.peer.id }
            try {
                assertEquals("windows", agent.peer.platform)
                AgentControlSession.connect(controlEndpoint, agent, identity).use { session ->
                    val approved = requireNotNull(session.resources(agent.peer.id))
                    val published = requireNotNull(session.studioDeck(agent.peer.id))
                    assertEquals(1, published.studio?.revision)
                    val steps = published.tiles.map { it.resources.single() }
                    assertEquals(approved.map { it.binding }, steps)
                    val binding = steps.first()
                    val foreign = binding.copy(agentID = java.util.UUID.randomUUID().toString())
                    assertEquals("unauthorized", session.openResource(foreign))
                    delay(400)
                    val unknown = binding.copy(resourceID = java.util.UUID.randomUUID().toString())
                    assertEquals("resourceNotFound", session.openResource(unknown))
                    delay(400)
                    assertEquals(null, session.openResource(binding))
                    delay(500)
                    val macro = ResourceMacro(steps)
                    val desktop = DesktopConnections(this, DeviceDiscovery(context), identity, store)
                    try {
                        desktop.connect(agent, ManualAgentAddress(host, "8271"))
                        withTimeout(10_000) { desktop.state.first { it.connected != null } }
                        desktop.runMacro(macro)
                        withTimeout(10_000) {
                            desktop.state.first { !it.macroRunning && it.notice == R.string.macro_completed }
                        }
                    } finally { desktop.disconnect() }
                    var stepCount = 0
                    assertEquals(ResourceMacroResult.Stopped,
                        macro.run(agent.peer.id, { stepCount == 1 }, { }) { stepCount++; null })
                    assertEquals(1, stepCount)
                    assertEquals(ResourceMacroResult.Failed("resourceNotFound"),
                        macro.run(agent.peer.id, { false }, { }) { "resourceNotFound" })
                    InstrumentationRegistry.getInstrumentation().sendStatus(2, Bundle().apply {
                        putString("softdeckTestOpened", "true")
                    })
                    withTimeout(12_000) {
                        while (runCatching { session.ping() }.isSuccess) delay(250)
                    }
                }
                assertTrue(runCatching { AgentControlSession.connect(controlEndpoint, agent, identity).close() }.isFailure)
            } finally { store.forget(agent) }
        }
    }

    @Test fun discoversPairsAndControlsTheMacTestAgent() {
        val arguments = InstrumentationRegistry.getArguments()
        val qrFile = arguments.getString("softdeckTestQrFile")
        assumeNotNull(qrFile)
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val rawInvitation = File(context.filesDir, requireNotNull(qrFile)).inputStream().use(::decodePairingQr)
        val invitation = PairingInvitation.parse(rawInvitation)
        val host = arguments.getString("softdeckTestHost")

        fun manualAddress(port: String) = host?.let {
            ManualAgentAddress(it, requireNotNull(arguments.getString(port)))
        }

        val discovery = DeviceDiscovery(context)
        val identity = LocalIdentity()
        val store = AgentTrustStore(context)
        ActivityScenario.launch(MainActivity::class.java).use {
            val agent = runBlocking {
                val pairingAddress = manualAddress("softdeckPairingPort")
                val endpoint = pairingAddress?.resolve() ?: run {
                    val result = withTimeout(20_000) {
                        discovery.observe().first { result -> result.services.any { it.serviceName == invitation.service } }
                    }
                    assertTrue(result.services.any { it.serviceName == invitation.service })
                    discovery.pairingEndpoint(invitation.service)
                }
                var unpinnedApproval = false
                val pairing = AgentPairing(identity, store)
                val badPin = invitation.copy(pin = ByteArray(32).base64())
                val rejected = runCatching {
                    pairing.pair(badPin, endpoint) { _, _ ->
                        unpinnedApproval = true
                        false
                    }
                }.isFailure
                assertTrue("A different TLS certificate pin must fail before approval", rejected && !unpinnedApproval)
                val desktop = DesktopConnections(this, discovery, identity, store)
                try {
                    desktop.pair(rawInvitation)
                    val route = withTimeout(18_000) {
                        desktop.state.first { it.review != null || it.pairingNeedsAddress && !it.busy }
                    }
                    if (route.pairingNeedsAddress) desktop.pairWithAddress(requireNotNull(pairingAddress))
                    val review = withTimeout(12_000) { requireNotNull(desktop.state.first { it.review != null }.review) }
                    InstrumentationRegistry.getInstrumentation().sendStatus(2, Bundle().apply {
                        putString("softdeckTestCode", review.code)
                        putString("softdeckTestRoute", if (route.pairingNeedsAddress) "address fallback" else "Bonjour")
                    })
                    desktop.approve()
                    withTimeout(12_000) {
                        desktop.state.first { state ->
                            !state.busy && state.trusted.any { it.peer.id == review.peer.id }
                        }.trusted.first { it.peer.id == review.peer.id }
                    }
                } finally {
                    desktop.disconnect()
                }
            }
            try {
                assertEquals(agent, AgentTrustStore(context).list().first { it.peer.id == agent.peer.id })
                runBlocking {
                    val endpoint = manualAddress("softdeckControlPort")?.resolve()
                        ?: discovery.controlEndpoint(agent.controlServiceName())
                    AgentControlSession.connect(endpoint, agent, identity).use { session ->
                        val approved = requireNotNull(session.resources(agent.peer.id)).single()
                        val published = requireNotNull(session.studioDeck(agent.peer.id))
                        assertEquals(7, published.studio?.revision)
                        val binding = published.tiles.single().resources.single()
                        assertEquals(approved.binding, binding)
                        val unknown = binding.copy(resourceID = java.util.UUID.randomUUID().toString())
                        assertEquals("resourceNotFound", session.openResource(unknown))
                        val resourceResult = withTimeout(2_000) {
                            var reply = session.openResource(binding)
                            while (reply == "rateLimited") {
                                delay(350)
                                reply = session.openResource(binding)
                            }
                            reply
                        }
                        assertEquals(null, resourceResult)
                        assertEquals(AudioOutcome.PermissionRequired, session.execute(TileAction.Mute))
                        val result = withTimeout(2_000) {
                            var reply = session.execute(TileAction.Mute)
                            while (reply == AudioOutcome.RateLimited) {
                                delay(350)
                                reply = session.execute(TileAction.Mute)
                            }
                            reply
                        }
                        assertEquals(AudioOutcome.Applied, result)
                        withTimeout(12_000) {
                            while (runCatching { session.ping() }.isSuccess) delay(250)
                        }
                    }
                    val rejected = runCatching { AgentControlSession.connect(endpoint, agent, identity).close() }.isFailure
                    assertTrue("The revoked identity must not authenticate again", rejected)
                }
            } finally {
                store.forget(agent)
            }
        }
    }
}
