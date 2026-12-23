package com.nasipadang.pos

import androidx.room.Room
import androidx.test.platform.app.InstrumentationRegistry
import com.nasipadang.pos.data.DeliveryPartner
import com.nasipadang.pos.data.ExpenseCategory
import com.nasipadang.pos.data.OrderChannel
import com.nasipadang.pos.data.PosDatabase
import com.nasipadang.pos.data.decodeExpenses
import com.nasipadang.pos.data.encodeSnapshot
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class MoneyOutDatabaseTest {
    @Test fun expensesAndDeliverySurviveSnapshotAndVoiding() = runBlocking {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val db = Room.inMemoryDatabaseBuilder(context, PosDatabase::class.java).build()
        try {
            val dao = db.posDao()
            dao.saveExpense(ExpenseCategory.STOCK, 1250, "2026-12-23", "Chicken")
            val expense = dao.observeExpenses().first().single()
            val orderId = dao.createQuickOrder(1700, null, channel = OrderChannel.DELIVERY,
                partner = DeliveryPartner.SHOPEEFOOD)
            assertEquals(DeliveryPartner.SHOPEEFOOD, dao.observeOrder(orderId).first()!!.deliveryPartner)
            dao.voidExpense(expense.id)
            val snapshot = JSONObject(encodeSnapshot(dao.readSnapshot()))
            val decoded = decodeExpenses(snapshot.getJSONArray("expenses")).single()
            assertEquals(1250L, decoded.amountSen)
            assertTrue(decoded.voided)
            assertEquals("SHOPEEFOOD", snapshot.getJSONArray("orders").getJSONObject(0).getString("deliveryPartner"))
        } finally {
            db.close()
        }
    }
}
