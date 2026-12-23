package com.nasipadang.pos.data

import java.time.LocalDate
import java.util.Locale

fun formatSignedRinggit(amount: Long): String = if (amount < 0) "-${formatRinggit(-amount)}" else formatRinggit(amount)

/** Handles supported restaurant questions using recorded local sales. */
fun answerSalesQuestion(
    question: String,
    records: List<TransactionRecord>,
    menu: List<FoodItemEntity>,
    today: LocalDate = LocalDate.now(RESTAURANT_ZONE)
): String {
    val q = question.trim().lowercase(Locale.ROOT)
    fun has(vararg words: String) = words.any { q.contains(it) }
    val period = when {
        has("month", "bulan") -> ReportPeriod.MONTH
        has("week", "minggu") -> ReportPeriod.WEEK
        else -> ReportPeriod.DAY
    }
    val offset = if (has("yesterday", "semalam", "last week", "last month", "minggu lepas", "bulan lepas")) -1L else 0L
    val range = reportRange(period, today, offset)
    val label = "${range.start} to ${range.endExclusive.minusDays(1)}"
    val summary = summarizeSales(records, range)
    if (has("compare", "comparison", "banding") && has("today", "hari ini") && has("yesterday", "semalam")) {
        val current = summarizeSales(records, reportRange(ReportPeriod.DAY, today))
        val prior = summarizeSales(records, reportRange(ReportPeriod.DAY, today, -1))
        return "Net sales today: ${formatSignedRinggit(current.netSen)}. Yesterday: ${formatSignedRinggit(prior.netSen)}. Change: ${formatSignedRinggit(current.netSen - prior.netSen)}."
    }
    if (has("average", "purata", "avg")) {
        return if (summary.transactionCount == 0) "No payments were recorded for $label."
        else "Average payment for $label: ${formatRinggit(summary.averageSen)} across ${summary.transactionCount} payments."
    }
    val food = menu.filter { it.name.isNotBlank() && q.contains(it.name.lowercase(Locale.ROOT)) }
        .maxByOrNull { it.name.length }
    if (food != null && has("how many", "portion", "berapa", "pcs", "quantity", "kuantiti")) {
        val count = summary.items.filter { it.foodId == food.id }.sumOf { it.quantity }
        return "${food.name}: $count portions sold for $label, before refunds. Quick totals are excluded."
    }
    if (has("top", "best", "highest", "terlaris", "paling")) {
        val revenue = has("revenue", "hasil", "ringgit")
        val top = if (revenue) summary.items.maxByOrNull { it.revenueSen } else summary.items.maxByOrNull { it.quantity }
        return if (top == null) "No itemised sales were recorded for $label. Quick totals do not identify food items."
        else "${top.name} led by ${if (revenue) "revenue" else "quantity"} for $label: ${top.quantity} portions, ${formatRinggit(top.revenueSen)} before refunds."
    }
    if (has("refund", "pulangan")) return "Full refunds for $label: ${formatRinggit(summary.refundSen)}."
    if (has("sales", "jualan", "earn", "revenue", "gross", "net", "untung", "profit", "payment", "transaksi")) {
        if (has("profit", "untung")) return "Gross profit is unavailable because ingredient costs are not recorded."
        return "For $label, gross sales were ${formatRinggit(summary.grossSen)}, refunds ${formatRinggit(summary.refundSen)}, and net sales ${formatSignedRinggit(summary.netSen)} across ${summary.transactionCount} payments."
    }
    return "I can answer questions about sales, refunds, average payments, top foods and portions. Try “What is our top-selling lauk today?”"
}
