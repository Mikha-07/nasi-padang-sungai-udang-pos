package com.nasipadang.pos

import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipe
import androidx.room.Room
import androidx.test.platform.app.InstrumentationRegistry
import com.nasipadang.pos.data.PosDatabase
import com.nasipadang.pos.ui.tables.TablesScreen
import com.nasipadang.pos.ui.theme.NasiPadangPOSTheme
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import org.junit.Rule
import org.junit.Test

class TableUiTest {
    @get:Rule val compose = createComposeRule()

    @Test
    fun marksOccupancyAndDragsTable() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val database = Room.inMemoryDatabaseBuilder(context, PosDatabase::class.java).build()
        val dao = database.posDao()
        runBlocking {
            dao.createTable("1", "Window")
            dao.placeNewTables(3)
        }
        try {
            compose.setContent { NasiPadangPOSTheme { TablesScreen(dao, Modifier.fillMaxSize()) } }
            compose.waitUntil(15_000) { compose.onAllNodesWithText("Table 1").fetchSemanticsNodes().isNotEmpty() }
            compose.onNodeWithText("Table 1").performClick()
            compose.onNodeWithText("Mark occupied").performClick()
            compose.waitUntil(10_000) { runBlocking { dao.observeTables().first().single().occupied } }
            compose.onNodeWithText("Close").performClick()
            compose.onNodeWithText("Table 1").performTouchInput {
                swipe(start = center, end = center + Offset(80f, 55f), durationMillis = 700)
            }
            compose.waitUntil(10_000) { runBlocking { dao.observeTables().first().single().positionX > 12f } }
        } finally {
            database.close()
        }
    }
}
