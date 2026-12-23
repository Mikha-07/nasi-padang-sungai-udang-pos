package com.nasipadang.pos

import androidx.room.Room
import androidx.test.platform.app.InstrumentationRegistry
import com.nasipadang.pos.data.CategoryEntity
import com.nasipadang.pos.data.DraftCharge
import com.nasipadang.pos.data.DraftLine
import com.nasipadang.pos.data.FoodItemEntity
import com.nasipadang.pos.data.OrderKind
import com.nasipadang.pos.data.OrderStatus
import com.nasipadang.pos.data.PaymentMethod
import com.nasipadang.pos.data.PosDatabase
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.fail
import org.junit.Test

class OrderDatabaseTest {
    @Test
    fun createsOrdersAndRecordsPaymentOnce() = runBlocking {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val database = Room.inMemoryDatabaseBuilder(context, PosDatabase::class.java).build()
        try {
            val dao = database.posDao()
            val category = CategoryEntity(name = "Lauk")
            dao.saveCategory(category, true)
            val food = FoodItemEntity(categoryId = category.id, name = "Ayam Rendang", priceSen = 600)
            dao.saveFood(food, true)
            val id = dao.createItemisedOrder(listOf(DraftLine(food.id, 2)), listOf(DraftCharge("Extra", 100)))
            dao.saveFood(food.copy(priceSen = 700), false)
            val order = dao.observeOrder(id).first()!!
            assertEquals(1300L, order.totalSen)
            assertEquals(OrderStatus.UNPAID, order.status)
            assertEquals(600L, dao.observeOrderLines(id).first().single().unitPriceSen)
            assertEquals(100L, dao.observeOrderCharges(id).first().single().amountSen)
            dao.recordPayment(id, PaymentMethod.CASH)
            assertEquals(OrderStatus.PAID, dao.observeOrder(id).first()!!.status)
            assertEquals(1300L, dao.paymentForOrder(id)!!.amountSen)
            try {
                dao.recordPayment(id, PaymentMethod.CARD)
                fail("An order must only be paid once")
            } catch (expected: IllegalStateException) {
                assertEquals("This order is no longer unpaid.", expected.message)
            }
            val quick = dao.createQuickOrder(1700, "Customer total")
            assertEquals(OrderKind.QUICK_TOTAL, dao.observeOrder(quick).first()!!.kind)
            assertEquals(emptyList<Any>(), dao.observeOrderLines(quick).first())
            assertNull(dao.paymentForOrder(quick))
        } finally {
            database.close()
        }
    }
}
