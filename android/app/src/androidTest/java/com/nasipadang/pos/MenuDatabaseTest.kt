package com.nasipadang.pos

import androidx.room.Room
import androidx.test.platform.app.InstrumentationRegistry
import com.nasipadang.pos.data.CategoryEntity
import com.nasipadang.pos.data.FoodItemEntity
import com.nasipadang.pos.data.PosDatabase
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.fail
import org.junit.Test

class MenuDatabaseTest {
    @Test
    fun savesAndEditsMenuLocally() = runBlocking {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val database = Room.inMemoryDatabaseBuilder(context, PosDatabase::class.java).build()
        try {
            val dao = database.posDao()
            val category = CategoryEntity(name = "Lauk")
            dao.saveCategory(category, true)
            val food = FoodItemEntity(categoryId = category.id, name = "Ayam Rendang", priceSen = 600)
            dao.saveFood(food, true)
            dao.saveCategory(category.copy(name = "Dishes"), false)
            dao.saveFood(food.copy(priceSen = 700, enabled = false), false)
            assertEquals("Dishes", dao.observeCategories().first().single().name)
            val saved = dao.observeFoodItems().first().single()
            assertEquals(700L, saved.priceSen)
            assertFalse(saved.enabled)
            try {
                dao.saveCategory(CategoryEntity(name = "dishes"), true)
                fail("Duplicate categories must be rejected")
            } catch (expected: IllegalArgumentException) {
                assertEquals("This category already exists.", expected.message)
            }
        } finally {
            database.close()
        }
    }
}
