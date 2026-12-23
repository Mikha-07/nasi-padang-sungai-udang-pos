package com.nasipadang.pos.data

import android.content.Context
import androidx.room.Dao
import androidx.room.Database
import androidx.room.Insert
import androidx.room.Query
import androidx.room.Room
import androidx.room.RoomDatabase
import androidx.room.Transaction
import androidx.room.Update
import kotlinx.coroutines.flow.Flow

@Dao
abstract class PosDao {
    @Query("SELECT * FROM categories ORDER BY name COLLATE NOCASE")
    abstract fun observeCategories(): Flow<List<CategoryEntity>>

    @Query("SELECT * FROM food_items ORDER BY name COLLATE NOCASE")
    abstract fun observeFoodItems(): Flow<List<FoodItemEntity>>

    @Query("SELECT * FROM pos_tables ORDER BY number")
    abstract fun observeTables(): Flow<List<PosTableEntity>>

    @Query("SELECT * FROM orders WHERE status = 'UNPAID' ORDER BY createdAtMillis")
    abstract fun observeUnpaidOrders(): Flow<List<OrderEntity>>

    @Query("SELECT COUNT(*) FROM categories WHERE name = :name COLLATE NOCASE AND id != :id")
    protected abstract suspend fun categoryNameCount(name: String, id: String): Int

    @Query("SELECT COUNT(*) FROM categories WHERE id = :id")
    protected abstract suspend fun categoryExists(id: String): Int

    @Query("SELECT COUNT(*) FROM food_items WHERE categoryId = :categoryId AND name = :name COLLATE NOCASE AND id != :id")
    protected abstract suspend fun foodNameCount(categoryId: String, name: String, id: String): Int

    @Insert
    protected abstract suspend fun insertCategory(category: CategoryEntity)

    @Update
    protected abstract suspend fun updateCategory(category: CategoryEntity): Int

    @Insert
    protected abstract suspend fun insertFood(item: FoodItemEntity)

    @Update
    protected abstract suspend fun updateFood(item: FoodItemEntity): Int

    @Transaction
    open suspend fun saveCategory(category: CategoryEntity, isNew: Boolean) {
        val cleaned = category.copy(name = category.name.trim())
        require(cleaned.name.isNotEmpty() && cleaned.name.length <= 80) { "Enter a category name of up to 80 characters." }
        require(categoryNameCount(cleaned.name, cleaned.id) == 0) { "This category already exists." }
        if (isNew) insertCategory(cleaned)
        else check(updateCategory(cleaned) == 1) { "Category no longer exists." }
    }

    @Transaction
    open suspend fun saveFood(item: FoodItemEntity, isNew: Boolean) {
        val cleaned = item.copy(name = item.name.trim())
        require(cleaned.name.isNotEmpty() && cleaned.name.length <= 80) { "Enter a food name of up to 80 characters." }
        require(cleaned.priceSen in 1..99_999_999L) { "Enter a price between RM0.01 and RM999999.99." }
        require(categoryExists(cleaned.categoryId) == 1) { "Select an existing category." }
        require(foodNameCount(cleaned.categoryId, cleaned.name, cleaned.id) == 0) { "This food already exists in the category." }
        if (isNew) insertFood(cleaned)
        else check(updateFood(cleaned) == 1) { "Food item no longer exists." }
    }
}

@Database(
    entities = [CategoryEntity::class, FoodItemEntity::class, PosTableEntity::class,
        OrderEntity::class, OrderLineEntity::class, OrderChargeEntity::class, PaymentEntity::class],
    version = 1,
    exportSchema = true
)
abstract class PosDatabase : RoomDatabase() {
    abstract fun posDao(): PosDao

    companion object {
        @Volatile private var instance: PosDatabase? = null

        fun get(context: Context): PosDatabase = instance ?: synchronized(this) {
            instance ?: Room.databaseBuilder(context.applicationContext, PosDatabase::class.java, "nasipadang.db")
                .build().also { instance = it }
        }
    }
}
