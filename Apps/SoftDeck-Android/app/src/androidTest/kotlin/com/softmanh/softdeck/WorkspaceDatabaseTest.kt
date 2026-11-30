package com.softmanh.softdeck

import androidx.room.Room
import androidx.test.platform.app.InstrumentationRegistry
import com.softmanh.softdeck.core.Profile
import com.softmanh.softdeck.core.Workspace
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.fail
import org.junit.Test

class WorkspaceDatabaseTest {
    @Test fun serializesWritesAndKeepsLastValidWorkspace() = runBlocking {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val database = Room.inMemoryDatabaseBuilder(context, WorkspaceDatabase::class.java).build()
        try {
            val store = WorkspaceRepository(database)
            listOf("One", "Two").map { title ->
                async { store.update { it.copy(profiles = it.profiles + Profile(name = title)) } }
            }.awaitAll()
            val before = store.workspace.first()
            assertEquals(setOf("One", "Two"), before.profiles.map(Profile::name).toSet())
            try {
                store.update { Workspace(schema = 99) }
                fail("Invalid transaction unexpectedly succeeded")
            } catch (_: IllegalArgumentException) {
                assertEquals(before, store.workspace.first())
            }
        } finally {
            database.close()
        }
    }
}
