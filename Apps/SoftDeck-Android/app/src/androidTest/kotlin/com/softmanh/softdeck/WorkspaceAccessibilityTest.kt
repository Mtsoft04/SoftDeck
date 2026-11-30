package com.softmanh.softdeck

import android.os.Bundle
import android.os.SystemClock
import android.view.accessibility.AccessibilityNodeInfo
import androidx.room.Room
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import java.util.UUID
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertTrue
import org.junit.Test

class WorkspaceAccessibilityTest {
    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val automation = instrumentation.uiAutomation

    @Test fun changesPersistAcrossActivityLaunches() {
        val name = "QA " + UUID.randomUUID().toString().take(8)
        val database = Room.databaseBuilder(instrumentation.targetContext, WorkspaceDatabase::class.java,
            "softdeck-workspace").build()
        val store = WorkspaceRepository(database)
        try {
            assertTrue(runBlocking { store.workspace.first() }.profiles.none { it.name == name })
            try {
                ActivityScenario.launch(MainActivity::class.java).use {
                    click(label(R.string.new_profile))
                    val input = Bundle().apply {
                        putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE, name)
                    }
                    assertTrue(awaitNode { it.isEditable }.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, input))
                    click(label(R.string.save))
                    awaitText(name)
                }
                ActivityScenario.launch(MainActivity::class.java).use {
                    awaitText(name)
                    click(label(R.string.devices))
                    awaitText(label(R.string.scan))
                    click(label(R.string.settings))
                    awaitText(label(R.string.security_center))
                }
            } finally {
                runBlocking {
                    store.update { workspace ->
                        workspace.copy(profiles = workspace.profiles.filterNot {
                            it.name == name && it.decks.isEmpty() && it.folders.isEmpty()
                        })
                    }
                }
            }
        } finally {
            database.close()
        }
    }

    private fun label(resource: Int) = instrumentation.targetContext.getString(resource)

    private fun awaitText(label: String) = awaitNode { it.text?.toString() == label }

    private fun click(label: String) {
        var target = awaitText(label)
        while (!target.isClickable) target = checkNotNull(target.parent) { "No clickable parent for $label" }
        assertTrue("Click failed for $label", target.performAction(AccessibilityNodeInfo.ACTION_CLICK))
    }

    private fun awaitNode(matches: (AccessibilityNodeInfo) -> Boolean): AccessibilityNodeInfo {
        val timeout = SystemClock.uptimeMillis() + 10_000
        do {
            automation.waitForIdle(100, 1_500)
            automation.rootInActiveWindow?.find(matches)?.let { return it }
        } while (SystemClock.uptimeMillis() < timeout)
        error("Expected accessibility node was unavailable")
    }

    private fun AccessibilityNodeInfo.find(matches: (AccessibilityNodeInfo) -> Boolean): AccessibilityNodeInfo? {
        if (matches(this)) return this
        for (index in 0 until childCount) {
            getChild(index)?.find(matches)?.let { return it }
        }
        return null
    }
}
