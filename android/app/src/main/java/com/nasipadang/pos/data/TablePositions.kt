package com.nasipadang.pos.data

import kotlin.math.abs

const val TABLE_WIDTH_DP = 156f
const val TABLE_HEIGHT_DP = 116f
const val TABLE_MARGIN_DP = 12f
const val TABLE_GAP_DP = 16f

fun findTablePosition(occupied: List<BoardPosition>, columns: Int): BoardPosition {
    require(columns > 0)
    var slot = 0
    while (true) {
        val candidate = BoardPosition(
            TABLE_MARGIN_DP + (slot % columns) * (TABLE_WIDTH_DP + TABLE_GAP_DP),
            TABLE_MARGIN_DP + (slot / columns) * (TABLE_HEIGHT_DP + TABLE_GAP_DP)
        )
        if (occupied.none { abs(it.x - candidate.x) < TABLE_WIDTH_DP + TABLE_GAP_DP &&
                abs(it.y - candidate.y) < TABLE_HEIGHT_DP + TABLE_GAP_DP }) return candidate
        slot++
    }
}
