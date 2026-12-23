package com.nasipadang.pos

import com.nasipadang.pos.data.formatRinggit
import com.nasipadang.pos.data.parseRinggit
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class MoneyTest {
    @Test
    fun parsesRinggitWithoutRounding() {
        assertEquals(600L, parseRinggit("6")!!)
        assertEquals(650L, parseRinggit(" 6.5 ")!!)
        assertEquals(1L, parseRinggit("0.01")!!)
        assertEquals(99_999_999L, parseRinggit("999999.99")!!)
    }

    @Test
    fun rejectsInvalidPrices() {
        listOf("", "0", "-1", "1.234", "abc", "1000000", "1,50").forEach {
            assertNull(parseRinggit(it))
        }
    }

    @Test
    fun formatsWholeSen() {
        assertEquals("RM6.00", formatRinggit(600))
        assertEquals("RM0.01", formatRinggit(1))
        assertEquals("RM17.50", formatRinggit(1750))
    }
}
