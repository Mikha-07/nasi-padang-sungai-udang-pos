package com.nasipadang.pos

import androidx.room.Room
import androidx.test.platform.app.InstrumentationRegistry
import com.nasipadang.pos.data.OrderStatus
import com.nasipadang.pos.data.PaymentMethod
import com.nasipadang.pos.data.PosDatabase
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.fail
import org.junit.Test

class TransactionHistoryTest {
    @Test
    fun preservesCancelledAndRefundedOrders() = runBlocking {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val db = Room.inMemoryDatabaseBuilder(context, PosDatabase::class.java).build()
        try {
            val dao = db.posDao()
            val cancelled = dao.createQuickOrder(600, null)
            dao.cancelOrder(cancelled, "Customer left")
            assertNull(dao.paymentForOrder(cancelled))
            val refunded = dao.createQuickOrder(1700, null)
            dao.recordPayment(refunded, PaymentMethod.CASH)
            dao.refundOrder(refunded, "Returned")
            val history = dao.observeHistory().first().associateBy { it.order.id }
            assertEquals(OrderStatus.CANCELLED, history.getValue(cancelled).order.status)
            assertEquals(OrderStatus.REFUNDED, history.getValue(refunded).order.status)
            assertEquals(1700L, history.getValue(refunded).payment!!.amountSen)
            try {
                dao.refundOrder(refunded, "Again")
                fail("A second refund must be rejected")
            } catch (_: IllegalStateException) { }
        } finally { db.close() }
    }
}
