package com.softmanh.softdeck

import android.content.Context
import androidx.room.Dao
import androidx.room.Database
import androidx.room.Entity
import androidx.room.Insert
import androidx.room.OnConflictStrategy
import androidx.room.PrimaryKey
import androidx.room.Query
import androidx.room.Room
import androidx.room.RoomDatabase
import androidx.room.withTransaction
import com.softmanh.softdeck.core.Workspace
import com.softmanh.softdeck.core.WorkspaceCodec
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.map

@Entity
internal data class WorkspaceRow(@PrimaryKey val id: Int, val revision: Long, val contents: String)

@Dao
internal interface WorkspaceDao {
    @Query("SELECT * FROM WorkspaceRow WHERE id = 1")
    fun observe(): Flow<WorkspaceRow?>

    @Query("SELECT * FROM WorkspaceRow WHERE id = 1")
    suspend fun current(): WorkspaceRow?

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun save(row: WorkspaceRow)
}

@Database(entities = [WorkspaceRow::class], version = 1, exportSchema = true)
internal abstract class WorkspaceDatabase : RoomDatabase() {
    abstract fun workspaces(): WorkspaceDao
}

internal class WorkspaceRepository(private val database: WorkspaceDatabase) {
    private val dao = database.workspaces()
    val workspace: Flow<Workspace> = dao.observe().map { row ->
        row?.let { WorkspaceCodec.decode(it.contents) } ?: Workspace()
    }

    suspend fun update(transform: (Workspace) -> Workspace) = database.withTransaction {
        val row = dao.current()
        val previous = row?.let { WorkspaceCodec.decode(it.contents) } ?: Workspace()
        val contents = WorkspaceCodec.encode(transform(previous))
        dao.save(WorkspaceRow(1, Math.addExact(row?.revision ?: 0L, 1L), contents))
    }

    companion object {
        fun local(context: Context) = WorkspaceRepository(
            Room.databaseBuilder(context.applicationContext, WorkspaceDatabase::class.java, "softdeck-workspace").build(),
        )
    }
}
