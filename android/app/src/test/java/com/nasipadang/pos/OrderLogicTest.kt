package com.nasipadang.pos

import com.nasipadang.pos.data.PricedQuantity
import com.nasipadang.pos.data.calculateTotal
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class OrderLogicTest {
    @Test
    fun totalsQuantitiesAndCustomCharges() {
        assertEquals(1700L, calculateTotal(listOf(PricedQuantity(600, 2), PricedQuantity(200, 2)), listOf(100))!!)
    }

    @Test
    fun rejectsInvalidOrExcessiveTotals() {
        assertNull(calculateTotal(emptyList(), listOf(100)))
        assertNull(calculateTotal(listOf(PricedQuantity(600, 0)), emptyList()))
        assertNull(calculateTotal(listOf(PricedQuantity(600, 1000)), emptyList()))
        assertNull(calculateTotal(listOf(PricedQuantity(600, 1)), listOf(-100)))
        assertNull(calculateTotal(listOf(PricedQuantity(99_999_999, 2)), emptyList()))
    }
}
