package com.nasipadang.pos

import com.nasipadang.pos.data.BoardPosition
import com.nasipadang.pos.data.findInitialPosition
import org.junit.Assert.assertEquals
import org.junit.Test

class BoardPositionsTest {
    @Test
    fun placesNewPapersWithoutOverlappingExistingPapers() {
        val first = findInitialPosition(emptyList(), 2)
        val second = findInitialPosition(listOf(first), 2)
        val third = findInitialPosition(listOf(first, second), 2)
        assertEquals(BoardPosition(12f, 12f), first)
        assertEquals(BoardPosition(256f, 12f), second)
        assertEquals(BoardPosition(12f, 328f), third)
    }

    @Test
    fun respectsFreelyMovedPapersWhenFindingSpace() {
        val result = findInitialPosition(listOf(BoardPosition(12f, 30f)), 2)
        assertEquals(BoardPosition(256f, 12f), result)
    }
}
