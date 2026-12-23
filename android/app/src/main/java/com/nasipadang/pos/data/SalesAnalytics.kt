package com.nasipadang.pos.data

import java.time.DayOfWeek
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.temporal.TemporalAdjusters

val RESTAURANT_ZONE: ZoneId = ZoneId.of("Asia/Kuala_Lumpur")

enum class ReportPeriod { DAY, WEEK, MONTH }

data class DateRange(val start: LocalDate, val endExclusive: LocalDate) {
    fun contains(time: Long): Boolean {
        val day = Instant.ofEpochMilli(time).atZone(RESTAURANT_ZONE).toLocalDate()
        return day >= start && day < endExclusive
    }
}

fun reportRange(period: ReportPeriod, anchor: LocalDate, offset: Long = 0): DateRange = when (period) {
    ReportPeriod.DAY -> anchor.plusDays(offset).let { DateRange(it, it.plusDays(1)) }
    ReportPeriod.WEEK -> anchor.with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY)).plusWeeks(offset)
        .let { DateRange(it, it.plusWeeks(1)) }
    ReportPeriod.MONTH -> anchor.withDayOfMonth(1).plusMonths(offset).let { DateRange(it, it.plusMonths(1)) }
}

data class ItemSales(val foodId: String, val name: String, val quantity: Long, val revenueSen: Long)

data class SalesSummary(
    val grossSen: Long,
    val refundSen: Long,
    val transactionCount: Int,
    val items: List<ItemSales>
) {
    val netSen: Long get() = grossSen - refundSen
    val averageSen: Long get() = if (transactionCount == 0) 0 else (grossSen + transactionCount / 2) / transactionCount
}

/** Sales are counted on the payment date and full refunds on the refund date. */
fun summarizeSales(records: List<TransactionRecord>, range: DateRange): SalesSummary {
    var gross = 0L
    var refunds = 0L
    var count = 0
    val items = mutableMapOf<String, ItemSales>()
    for (record in records) {
        val payment = record.payment ?: continue
        if (record.order.status != OrderStatus.PAID && record.order.status != OrderStatus.REFUNDED) continue
        if (range.contains(payment.paidAtMillis)) {
            gross += payment.amountSen
            count++
            for (line in record.lines) {
                val old = items[line.foodItemId]
                items[line.foodItemId] = ItemSales(line.foodItemId, old?.name ?: line.itemName,
                    (old?.quantity ?: 0) + line.quantity,
                    (old?.revenueSen ?: 0) + line.unitPriceSen * line.quantity)
            }
        }
        val refundedAt = record.order.statusChangedAtMillis
        if (record.order.status == OrderStatus.REFUNDED && refundedAt != null && range.contains(refundedAt)) {
            refunds += payment.amountSen
        }
    }
    return SalesSummary(gross, refunds, count, items.values.toList())
}
