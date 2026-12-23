package com.nasipadang.pos

import com.nasipadang.pos.data.FoodItemEntity
import com.nasipadang.pos.data.OrderEntity
import com.nasipadang.pos.data.OrderKind
import com.nasipadang.pos.data.OrderLineEntity
import com.nasipadang.pos.data.OrderStatus
import com.nasipadang.pos.data.PosTableEntity
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Test

class PosModelsTest {
    @Test
    fun newOrdersAreUnpaidAndHaveDistinctIds() {
        val first = OrderEntity(tableId = null, kind = OrderKind.ITEMISED, totalSen = 1700)
        val second = OrderEntity(tableId = null, kind = OrderKind.QUICK_TOTAL, totalSen = 1700)
        assertEquals(OrderStatus.UNPAID, first.status)
        assertNotEquals(first.id, second.id)
        assertNotEquals(first.kind, second.kind)
    }

    @Test
    fun soldPriceRemainsTheOriginalPriceWhenMenuChanges() {
        val food = FoodItemEntity(categoryId = "lauk", name = "Ayam Rendang", priceSen = 600)
        val line = OrderLineEntity(orderId = "order", foodItemId = food.id,
            itemName = food.name, quantity = 2, unitPriceSen = food.priceSen)
        val updatedFood = food.copy(priceSen = 700)
        assertEquals(700L, updatedFood.priceSen)
        assertEquals(600L, line.unitPriceSen)
        assertEquals("Ayam Rendang", line.itemName)
    }

    @Test
    fun paymentDoesNotChangeTableOccupancy() {
        val table = PosTableEntity(number = "1", name = "Table 1", occupied = true)
        val order = OrderEntity(tableId = table.id, kind = OrderKind.QUICK_TOTAL, totalSen = 1000)
        val paid = order.copy(status = OrderStatus.PAID)
        assertEquals(table.id, paid.tableId)
        assertEquals(true, table.occupied)
        assertFalse(PosTableEntity(number = "2", name = "Table 2").occupied)
    }
}
