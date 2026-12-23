package com.nasipadang.pos

import androidx.room.Room
import androidx.test.platform.app.InstrumentationRegistry
import com.nasipadang.pos.data.BoardPosition
import com.nasipadang.pos.data.PaymentMethod
import com.nasipadang.pos.data.PosDatabase
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test

class TableManagementTest {
    @Test
    fun occupancyIsIndependentAndRemovalPreservesHistory() = runBlocking {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val database = Room.inMemoryDatabaseBuilder(context, PosDatabase::class.java).build()
        try {
            val dao = database.posDao()
            val table = dao.createTable("1", "Window")
            dao.placeNewTables(2)
            dao.updateTable(table, "2", "Window side")
            dao.saveTablePosition(table, BoardPosition(45f, 70f))
            dao.setTableOccupied(table, true)
            val order = dao.createQuickOrder(1700, null, table)
            dao.recordPayment(order, PaymentMethod.CASH)
            assertTrue(dao.observeTables().first().single().occupied)
            val unpaid = dao.createQuickOrder(600, null, table)
            dao.setTableOccupied(table, false)
            assertFalse(dao.observeTables().first().single().occupied)
            try {
                dao.archiveTable(table)
                fail("A table with an unpaid order cannot be removed")
            } catch (expected: IllegalArgumentException) {
                assertEquals("This table has unpaid orders. Move or pay them first.", expected.message)
            }
            dao.recordPayment(unpaid, PaymentMethod.CARD)
            dao.archiveTable(table)
            assertTrue(dao.observeTables().first().isEmpty())
            assertEquals(table, dao.observeOrder(order).first()!!.tableId)
            assertEquals(table, dao.observeOrder(unpaid).first()!!.tableId)
        } finally {
            database.close()
        }
    }
}
