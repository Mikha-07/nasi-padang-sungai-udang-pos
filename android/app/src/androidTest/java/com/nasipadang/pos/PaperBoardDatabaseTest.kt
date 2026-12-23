package com.nasipadang.pos

import androidx.room.Room
import androidx.test.platform.app.InstrumentationRegistry
import com.nasipadang.pos.data.BoardPosition
import com.nasipadang.pos.data.PaymentMethod
import com.nasipadang.pos.data.PosDatabase
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.fail
import org.junit.Test

class PaperBoardDatabaseTest {
    @Test
    fun savesPositionsMovesTablesAndHidesPaidOrders() = runBlocking {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val database = Room.inMemoryDatabaseBuilder(context, PosDatabase::class.java).build()
        try {
            val dao = database.posDao()
            val tableA = dao.createTableForBoard("1", "")
            val tableB = dao.createTableForBoard("2", "")
            val first = dao.createQuickOrder(600, null, tableA)
            val second = dao.createQuickOrder(400, null, tableA)
            dao.placeNewBoardOrders(2)
            val placed = dao.observeBoardOrders().first().associateBy { it.order.id }
            assertNotEquals(placed.getValue(first).order.paperX, placed.getValue(second).order.paperX)
            dao.saveBoardPosition(first, BoardPosition(83.5f, 147.25f))
            dao.moveOrderToTable(first, tableB)
            val moved = dao.observeOrder(first).first()!!
            assertEquals(83.5f, moved.paperX, 0.01f)
            assertEquals(147.25f, moved.paperY, 0.01f)
            assertEquals(tableB, moved.tableId)
            assertEquals(tableA, dao.observeOrder(second).first()!!.tableId)
            dao.recordPayment(first, PaymentMethod.CASH)
            assertEquals(listOf(second), dao.observeBoardOrders().first().map { it.order.id })
            try {
                dao.moveOrderToTable(first, tableA)
                fail("Paid orders cannot be moved")
            } catch (expected: IllegalStateException) {
                assertEquals("This order is no longer on the board.", expected.message)
            }
        } finally {
            database.close()
        }
    }
}
