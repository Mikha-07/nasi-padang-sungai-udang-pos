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

val MIGRATION_5_6 = object : Migration(5, 6) {
    override fun migrate(db: SupportSQLiteDatabase) {
        db.execSQL("ALTER TABLE orders ADD COLUMN deliveryPartner TEXT")
        db.execSQL("ALTER TABLE orders ADD COLUMN deliveryOtherName TEXT")
        db.execSQL("UPDATE orders SET deliveryPartner = 'OTHER' WHERE channel = 'DELIVERY'")
        db.execSQL("CREATE TABLE IF NOT EXISTS expenses (id TEXT NOT NULL, category TEXT NOT NULL, amountSen INTEGER NOT NULL, date TEXT NOT NULL, note TEXT NOT NULL, voided INTEGER NOT NULL, updatedAtMillis INTEGER NOT NULL, PRIMARY KEY(id))")
        db.execSQL("CREATE INDEX IF NOT EXISTS index_expenses_date ON expenses(date)")
    }
}
