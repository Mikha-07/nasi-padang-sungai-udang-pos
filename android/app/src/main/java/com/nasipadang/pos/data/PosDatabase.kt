package com.nasipadang.pos.data

import android.content.Context
import androidx.room.Dao
import androidx.room.Database
import androidx.room.Query
import androidx.room.Room
import androidx.room.RoomDatabase
import kotlinx.coroutines.flow.Flow

@Dao
interface PosReadDao {
    @Query("SELECT * FROM categories ORDER BY name")
    fun observeCategories(): Flow<List<CategoryEntity>>

    @Query("SELECT * FROM food_items ORDER BY name")
    fun observeFoodItems(): Flow<List<FoodItemEntity>>

    @Query("SELECT * FROM pos_tables ORDER BY number")
    fun observeTables(): Flow<List<PosTableEntity>>

    @Query("SELECT * FROM orders WHERE status = 'UNPAID' ORDER BY createdAtMillis")
    fun observeUnpaidOrders(): Flow<List<OrderEntity>>
}

@Database(
    entities = [CategoryEntity::class, FoodItemEntity::class, PosTableEntity::class,
        OrderEntity::class, OrderLineEntity::class, OrderChargeEntity::class, PaymentEntity::class],
    version = 1,
    exportSchema = true
)
abstract class PosDatabase : RoomDatabase() {
    abstract fun readDao(): PosReadDao

    companion object {
        @Volatile private var instance: PosDatabase? = null

        fun get(context: Context): PosDatabase = instance ?: synchronized(this) {
            instance ?: Room.databaseBuilder(context.applicationContext, PosDatabase::class.java, "nasipadang.db")
                .build().also { instance = it }
        }
    }
}
