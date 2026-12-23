package com.nasipadang.pos

import androidx.room.Room
import androidx.test.platform.app.InstrumentationRegistry
import com.nasipadang.pos.data.CategoryEntity
import com.nasipadang.pos.data.FoodItemEntity
import com.nasipadang.pos.data.PosDatabase
import com.nasipadang.pos.data.decodeCatalog
import com.nasipadang.pos.data.encodeCatalog
import com.nasipadang.pos.data.catalog
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Test

class MenuPhotoTest {
    @Test
    fun photoSurvivesCatalogExchange() = runBlocking {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val db = Room.inMemoryDatabaseBuilder(context, PosDatabase::class.java).build()
        try {
            val dao = db.posDao()
            val category = CategoryEntity(name = "Lauk")
            dao.saveCategory(category, true)
            val food = FoodItemEntity(categoryId = category.id, name = "Ayam", priceSen = 600, photoBase64 = "YWJj")
            dao.saveFood(food, true)
            val catalog = decodeCatalog(encodeCatalog(dao.readSnapshot().catalog()))
            assertEquals("YWJj", catalog.foods.single().photoBase64)
            dao.replaceCatalog(catalog)
            assertEquals("YWJj", dao.readSnapshot().foods.single().photoBase64)
        } finally { db.close() }
    }
}
