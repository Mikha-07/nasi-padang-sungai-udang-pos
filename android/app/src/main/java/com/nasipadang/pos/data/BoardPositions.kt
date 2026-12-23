package com.nasipadang.pos.data

import kotlin.math.abs

const val PAPER_WIDTH_DP = 228f
const val PAPER_HEIGHT_DP = 300f
const val BOARD_MARGIN_DP = 12f
const val PAPER_GAP_DP = 16f

data class BoardPosition(val x: Float, val y: Float)

/** Finds a starting space for a new slip. Saved slips can be moved freely afterward. */
fun findInitialPosition(occupied: List<BoardPosition>, columns: Int): BoardPosition {
    require(columns > 0)
    var slot = 0
    while (true) {
        val candidate = BoardPosition(
            BOARD_MARGIN_DP + (slot % columns) * (PAPER_WIDTH_DP + PAPER_GAP_DP),
            BOARD_MARGIN_DP + (slot / columns) * (PAPER_HEIGHT_DP + PAPER_GAP_DP)
        )
        val overlaps = occupied.any {
            abs(it.x - candidate.x) < PAPER_WIDTH_DP + PAPER_GAP_DP &&
                abs(it.y - candidate.y) < PAPER_HEIGHT_DP + PAPER_GAP_DP
        }
        if (!overlaps) return candidate
        slot++
    }
}
