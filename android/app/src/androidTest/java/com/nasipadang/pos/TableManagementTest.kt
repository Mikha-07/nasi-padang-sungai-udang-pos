package com.nasipadang.pos

import androidx.room.Room
import androidx.test.platform.app.InstrumentationRegistry
import com.nasipadang.pos.data.BoardPosition
import com.nasipadang.pos.data.OrderChannel
import com.nasipadang.pos.data.DeliveryPartner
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
    fun occupancyFollowsOpenOrdersAndHistorySurvivesRemoval() = runBlocking {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val database = Room.inMemoryDatabaseBuilder(context, PosDatabase::class.java).build()
        try {
            val dao = database.posDao()
            val table = dao.createTable("1", "Window")
            dao.placeNewTables(2)
            dao.updateTable(table, "2", "Window side")
            dao.saveTablePosition(table, BoardPosition(45f, 70f))
            assertFalse(dao.readSnapshot().tables.single().occupied)
            val first = dao.createQuickOrder(1700, null, table)
            val second = dao.createQuickOrder(600, null, table)
            assertTrue(dao.readSnapshot().tables.single().occupied)
            dao.recordPayment(first, PaymentMethod.CASH)
            assertTrue(dao.readSnapshot().tables.single().occupied)
            try {
                dao.archiveTable(table)
                fail("A table with an unpaid order cannot be removed")
            } catch (_: IllegalArgumentException) { }
            dao.recordPayment(second, PaymentMethod.CARD)
            assertFalse(dao.readSnapshot().tables.single().occupied)
            assertEquals(OrderChannel.DINE_IN, dao.observeOrder(first).first()!!.channel)
            val delivery = dao.createQuickOrder(900, null, channel = OrderChannel.DELIVERY, partner = DeliveryPartner.GRABFOOD)
            assertEquals(OrderChannel.DELIVERY, dao.observeOrder(delivery).first()!!.channel)
            dao.moveOrderToTable(delivery, table)
            assertTrue(dao.readSnapshot().tables.single().occupied)
            dao.moveOrderToTable(delivery, null, OrderChannel.TAKEAWAY)
            assertFalse(dao.readSnapshot().tables.single().occupied)
            dao.archiveTable(table)
            assertTrue(dao.observeTables().first().isEmpty())
            assertEquals(table, dao.observeOrder(first).first()!!.tableId)
        } finally { database.close() }
    }
}
