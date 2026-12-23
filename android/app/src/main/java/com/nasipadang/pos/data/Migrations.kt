package com.nasipadang.pos.data

import androidx.room.migration.Migration
import androidx.sqlite.db.SupportSQLiteDatabase

val MIGRATION_1_2 = object : Migration(1, 2) {
    override fun migrate(db: SupportSQLiteDatabase) {
        db.execSQL("ALTER TABLE pos_tables ADD COLUMN archived INTEGER NOT NULL DEFAULT 0")
    }
}
