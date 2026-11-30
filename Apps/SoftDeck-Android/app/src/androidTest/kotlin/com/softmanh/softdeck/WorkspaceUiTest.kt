package com.softmanh.softdeck

import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import java.util.UUID
import org.junit.Rule
import org.junit.Test

class WorkspaceUiTest {
    @get:Rule val compose = createAndroidComposeRule<MainActivity>()

    @Test fun createsLocalProfileAndShowsSecurityCenter() {
        compose.waitUntil(10_000) { compose.onAllNodesWithTag("create-profile").fetchSemanticsNodes().isNotEmpty() }
        compose.onNodeWithTag("create-profile").performClick()
        val name = "QA " + UUID.randomUUID().toString().take(8)
        compose.onNodeWithTag("name-field").performTextInput(name)
        compose.onNodeWithText(compose.activity.getString(R.string.save)).performClick()
        compose.waitUntil(10_000) { compose.onAllNodesWithText(name).fetchSemanticsNodes().isNotEmpty() }
        compose.onNodeWithText(name).assertExists()
        compose.onNodeWithText(compose.activity.getString(R.string.settings)).performClick()
        compose.onNodeWithText(compose.activity.getString(R.string.security_center)).assertExists()
    }
    @Test fun discoveryAndIdentityRespondToButtonActions() {
        fun label(id: Int) = compose.activity.getString(id)
        fun tap(id: Int) = compose.onNodeWithText(label(id)).performClick()
        fun await(id: Int) = compose.waitUntil(10_000) {
            compose.onAllNodesWithText(label(id)).fetchSemanticsNodes().isNotEmpty()
        }

        tap(R.string.devices)
        tap(R.string.scan)
        await(R.string.stop_scan)
        tap(R.string.stop_scan)
        await(R.string.scan)
        tap(R.string.settings)
        tap(R.string.local_identity)
        await(R.string.fingerprint)
    }

}
