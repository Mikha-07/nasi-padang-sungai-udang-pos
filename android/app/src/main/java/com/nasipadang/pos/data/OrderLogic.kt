package com.nasipadang.pos.data

const val MAX_ORDER_SEN = 99_999_999L
const val MAX_LINE_QUANTITY = 999

data class DraftLine(val foodItemId: String, val quantity: Int)
data class DraftCharge(val description: String, val amountSen: Long)
data class PricedQuantity(val unitPriceSen: Long, val quantity: Int)

enum class PaymentMethod(val label: String) {
    CASH("Cash"), CARD("Card"), DUITNOW_QR("DuitNow QR"), OTHER("Other")
}

/** Returns null for invalid amounts or totals outside the supported range. */
fun calculateTotal(lines: List<PricedQuantity>, charges: List<Long>): Long? {
    if (lines.isEmpty()) return null
    var total = 0L
    for (line in lines) {
        if (line.unitPriceSen !in 1..MAX_ORDER_SEN || line.quantity !in 1..MAX_LINE_QUANTITY) return null
        total += line.unitPriceSen * line.quantity
        if (total > MAX_ORDER_SEN) return null
    }
    for (charge in charges) {
        if (charge !in 1..MAX_ORDER_SEN) return null
        total += charge
        if (total > MAX_ORDER_SEN) return null
    }
    return total
}
