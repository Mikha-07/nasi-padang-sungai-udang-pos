package com.nasipadang.pos

import com.nasipadang.pos.data.*
import java.time.LocalDate
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class SalesAnalyticsTest {
    private val today = LocalDate.of(2026, 12, 23)
    private fun time(day: LocalDate) = day.atStartOfDay(RESTAURANT_ZONE).toInstant().toEpochMilli()

    @Test
    fun countsPaymentsAndRefundsOnTheirOwnDates() {
        val order = OrderEntity(id = "o", tableId = null, kind = OrderKind.ITEMISED,
            status = OrderStatus.REFUNDED, totalSen = 1300, statusChangedAtMillis = time(today))
        val payment = PaymentEntity(orderId = "o", amountSen = 1300, method = "CASH", paidAtMillis = time(today.minusDays(1)))
        val line = OrderLineEntity(orderId = "o", foodItemId = "food", itemName = "Ayam Rendang", quantity = 2, unitPriceSen = 600)
        val record = TransactionRecord(order, listOf(line), emptyList(), payment)
        val current = summarizeSales(listOf(record), reportRange(ReportPeriod.DAY, today))
        assertEquals(0L, current.grossSen)
        assertEquals(1300L, current.refundSen)
        assertEquals(-1300L, current.netSen)
        val prior = summarizeSales(listOf(record), reportRange(ReportPeriod.DAY, today, -1))
        assertEquals(1300L, prior.grossSen)
        assertEquals(2L, prior.items.single().quantity)
        assertEquals(1200L, prior.items.single().revenueSen)
    }

    @Test
    fun assistantUsesRecordedDataAndExcludesQuickTotalsFromItems() {
        val order = OrderEntity(id = "q", tableId = null, kind = OrderKind.QUICK_TOTAL, status = OrderStatus.PAID, totalSen = 1700)
        val record = TransactionRecord(order, emptyList(), emptyList(),
            PaymentEntity(orderId = "q", amountSen = 1700, method = "CASH", paidAtMillis = time(today)))
        assertTrue(answerSalesQuestion("How much did we earn today?", listOf(record), emptyList(), today).contains("RM17.00"))
        assertTrue(answerSalesQuestion("What is our top-selling lauk today?", listOf(record), emptyList(), today).contains("No itemised sales"))
        assertEquals(LocalDate.of(2026, 12, 21), reportRange(ReportPeriod.WEEK, today).start)
    }
}
