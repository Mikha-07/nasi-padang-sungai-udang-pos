package com.nasipadang.pos

import android.database.sqlite.SQLiteDatabase
import androidx.room.Room
import androidx.test.platform.app.InstrumentationRegistry
import com.nasipadang.pos.data.MIGRATION_2_3
import com.nasipadang.pos.data.MIGRATION_3_4
import com.nasipadang.pos.data.MIGRATION_4_5
import com.nasipadang.pos.data.MIGRATION_5_6
import com.nasipadang.pos.data.OrderChannel
import com.nasipadang.pos.data.MIGRATION_1_2
import com.nasipadang.pos.data.PosDatabase
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Test
import java.util.UUID

class TableMigrationTest {
    @Test
    fun migratesExistingTablesAndOrders() = runBlocking {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val context = instrumentation.targetContext
        val name = "migration-test-${UUID.randomUUID()}.db"
        val file = context.getDatabasePath(name)
        file.parentFile?.mkdirs()
        val schema = instrumentation.context.assets.open("com.nasipadang.pos.data.PosDatabase/1.json")
            .bufferedReader().use { JSONObject(it.readText()).getJSONObject("database") }
        try {
            val legacy = SQLiteDatabase.openOrCreateDatabase(file, null)
            try {
                val entities = schema.getJSONArray("entities")
                for (i in 0 until entities.length()) {
                    val entity = entities.getJSONObject(i)
                    val table = entity.getString("tableName")
                    legacy.execSQL(entity.getString("createSql").replace("\${TABLE_NAME}", table))
                    val indices = entity.optJSONArray("indices") ?: continue
                    for (j in 0 until indices.length()) {
                        legacy.execSQL(indices.getJSONObject(j).getString("createSql").replace("\${TABLE_NAME}", table))
                    }
                }
                val setup = schema.getJSONArray("setupQueries")
                for (i in 0 until setup.length()) legacy.execSQL(setup.getString(i))
                legacy.execSQL("INSERT INTO pos_tables (id, number, name, occupied, positionX, positionY) VALUES ('table1','1','Window',1,12,12)")
                legacy.execSQL("INSERT INTO orders (id, tableId, kind, status, totalSen, createdAtMillis, paperX, paperY) VALUES ('order1','table1','QUICK_TOTAL','UNPAID',1700,1,12,12)")
                legacy.version = 1
            } finally {
                legacy.close()
            }
            val database = Room.databaseBuilder(context, PosDatabase::class.java, name)
                .addMigrations(MIGRATION_1_2, MIGRATION_2_3, MIGRATION_3_4, MIGRATION_4_5, MIGRATION_5_6).build()
            try {
                val table = database.posDao().observeTables().first().single()
                assertEquals("table1", table.id)
                assertFalse(table.archived)
                assertEquals("table1", database.posDao().observeOrder("order1").first()!!.tableId)
                assertEquals(OrderChannel.DINE_IN, database.posDao().observeOrder("order1").first()!!.channel)
            } finally {
                database.close()
            }
        } finally {
            context.deleteDatabase(name)
        }
    }
}
