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
    fun breakdownGroupsDeliveryAndExcludesVoidedOrOutOfPeriodExpenses() {
        val order = OrderEntity(id = "delivery", tableId = null, kind = OrderKind.QUICK_TOTAL,
            status = OrderStatus.PAID, totalSen = 1700, channel = OrderChannel.DELIVERY,
            deliveryPartner = DeliveryPartner.GRABFOOD)
        val payment = PaymentEntity(orderId = order.id, amountSen = 1700, method = "CASH", paidAtMillis = time(today))
        val expenses = listOf(
            ExpenseEntity(category = ExpenseCategory.STOCK, amountSen = 500, date = today.toString()),
            ExpenseEntity(category = ExpenseCategory.RENT, amountSen = 100, date = today.toString(), voided = true),
            ExpenseEntity(category = ExpenseCategory.WAGES, amountSen = 200, date = today.minusDays(1).toString())
        )
        val result = reportBreakdown(listOf(TransactionRecord(order, emptyList(), emptyList(), payment)),
            expenses, reportRange(ReportPeriod.DAY, today))
        assertEquals(1700L, result.channels.single().amountSen)
        assertTrue(result.channels.single().label.contains("GrabFood"))
        assertEquals("Cash", result.paymentMethods.single().label)
        assertEquals(500L, result.expenseTotalSen)
        assertEquals(1700L, result.graph.sumOf { it.amountSen })
    }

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
