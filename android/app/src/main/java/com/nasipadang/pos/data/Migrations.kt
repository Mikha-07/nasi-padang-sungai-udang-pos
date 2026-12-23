package com.nasipadang.pos.data

import androidx.room.migration.Migration
import androidx.sqlite.db.SupportSQLiteDatabase

val MIGRATION_1_2 = object : Migration(1, 2) {
    override fun migrate(db: SupportSQLiteDatabase) {
        db.execSQL("ALTER TABLE pos_tables ADD COLUMN archived INTEGER NOT NULL DEFAULT 0")
    }
}

val MIGRATION_2_3 = object : Migration(2, 3) {
    override fun migrate(db: SupportSQLiteDatabase) {
        db.execSQL("ALTER TABLE orders ADD COLUMN statusReason TEXT")
        db.execSQL("ALTER TABLE orders ADD COLUMN statusChangedAtMillis INTEGER")
    }
}

val MIGRATION_3_4 = object : Migration(3, 4) {
    override fun migrate(db: SupportSQLiteDatabase) {
        db.execSQL("ALTER TABLE food_items ADD COLUMN photoBase64 TEXT")
    }
}

val MIGRATION_4_5 = object : Migration(4, 5) {
    override fun migrate(db: SupportSQLiteDatabase) {
        db.execSQL("ALTER TABLE orders ADD COLUMN channel TEXT NOT NULL DEFAULT 'TAKEAWAY'")
        db.execSQL("UPDATE orders SET channel = 'DINE_IN' WHERE tableId IS NOT NULL")
        db.execSQL("UPDATE pos_tables SET occupied = 0")
    }
}
