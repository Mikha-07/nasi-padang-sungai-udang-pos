package com.nasipadang.pos.data

import java.time.Instant
import java.time.LocalDate

data class ReportAmount(val label: String, val amountSen: Long)
data class ReportPoint(val label: String, val amountSen: Long)
data class ReportBreakdown(
    val channels: List<ReportAmount>,
    val paymentMethods: List<ReportAmount>,
    val expenses: List<ReportAmount>,
    val graph: List<ReportPoint>
) {
    val expenseTotalSen: Long get() = expenses.sumOf { it.amountSen }
}

fun reportBreakdown(records: List<TransactionRecord>, expenses: List<ExpenseEntity>, range: DateRange): ReportBreakdown {
    val paid = records.filter {
        it.order.status in setOf(OrderStatus.PAID, OrderStatus.REFUNDED) &&
            it.payment?.let { payment -> range.contains(payment.paidAtMillis) } == true
    }
    fun totals(values: List<Pair<String, Long>>) = values.groupBy({ it.first }, { it.second })
        .map { (label, amounts) -> ReportAmount(label, amounts.sum()) }.sortedByDescending { it.amountSen }
    val channels = totals(paid.map { it.order.saleLabel() to it.payment!!.amountSen })
    val methods = totals(paid.map {
        val payment = it.payment!!
        (PaymentMethod.entries.find { method -> method.name == payment.method }?.label ?: payment.method) to payment.amountSen
    })
    val out = totals(expenses.filter {
        !it.voided && it.date >= range.start.toString() && it.date < range.endExclusive.toString()
    }.map { it.category.label to it.amountSen })
    val graph = if (range.endExclusive == range.start.plusDays(1)) {
        val hourly = paid.groupBy { Instant.ofEpochMilli(it.payment!!.paidAtMillis).atZone(RESTAURANT_ZONE).hour }
        (0..23).map { hour ->
            ReportPoint("%02d:00".format(java.util.Locale.ROOT, hour), hourly[hour]?.sumOf { it.payment!!.amountSen } ?: 0L)
        }
    } else {
        val daily = paid.groupBy { Instant.ofEpochMilli(it.payment!!.paidAtMillis).atZone(RESTAURANT_ZONE).toLocalDate() }
        generateSequence(range.start) { it.plusDays(1) }.takeWhile { it < range.endExclusive }.map { date: LocalDate ->
            ReportPoint(date.toString(), daily[date]?.sumOf { it.payment!!.amountSen } ?: 0L)
        }.toList()
    }
    return ReportBreakdown(channels, methods, out, graph)
}
