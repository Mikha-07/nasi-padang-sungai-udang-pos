package com.nasipadang.pos

import com.nasipadang.pos.data.foodSearchScore
import com.nasipadang.pos.data.normalizeFoodSearch
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class FoodSearchTest {
    @Test fun matchesNamesAndCategories() {
        assertEquals("nasi ayam", normalizeFoodSearch("Nási-AYAM"))
        assertEquals(0, foodSearchScore("Ayam Goreng", "Lauk", "ayam goreng"))
        assertEquals(1, foodSearchScore("Ayam Goreng", "Lauk", "ayam"))
        assertEquals(3, foodSearchScore("Ayam Goreng", "Lauk", "lauk ayam"))
        assertNull(foodSearchScore("Ayam Goreng", "Lauk", "ikan"))
    }
}
