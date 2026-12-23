package com.nasipadang.pos

import com.nasipadang.pos.data.BoardPosition
import com.nasipadang.pos.data.findTablePosition
import org.junit.Assert.assertEquals
import org.junit.Test

class TablePositionsTest {
    @Test
    fun placesTablesInAvailableSpaces() {
        val first = findTablePosition(emptyList(), 2)
        val second = findTablePosition(listOf(first), 2)
        val third = findTablePosition(listOf(first, second), 2)
        assertEquals(BoardPosition(12f, 12f), first)
        assertEquals(BoardPosition(184f, 12f), second)
        assertEquals(BoardPosition(12f, 144f), third)
    }

    @Test
    fun respectsFreelyMovedTables() {
        assertEquals(BoardPosition(184f, 12f), findTablePosition(listOf(BoardPosition(12f, 30f)), 2))
    }
}
