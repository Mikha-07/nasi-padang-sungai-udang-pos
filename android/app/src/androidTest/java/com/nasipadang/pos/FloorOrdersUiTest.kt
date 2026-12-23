package com.nasipadang.pos

import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.room.Room
import androidx.test.platform.app.InstrumentationRegistry
import com.nasipadang.pos.data.PosDatabase
import com.nasipadang.pos.ui.tables.FloorOrdersScreen
import com.nasipadang.pos.ui.theme.NasiPadangPOSTheme
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import java.util.concurrent.atomic.AtomicReference

class FloorOrdersUiTest {
    @get:Rule val compose = createComposeRule()

    @Test fun vacantTableStartsAnOrderForThatTable() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val db = Room.inMemoryDatabaseBuilder(context, PosDatabase::class.java).build()
        try {
            val dao = db.posDao()
            val id = runBlocking { dao.createTable("1", "Window").also { dao.placeNewTables(2) } }
            val selected = AtomicReference<String?>(null)
            compose.setContent {
                NasiPadangPOSTheme {
                    FloorOrdersScreen(dao, Modifier.fillMaxSize(), onNewOrder = { selected.set(it) }, onPaperBoard = {})
                }
            }
            compose.waitUntil(15_000) { compose.onAllNodesWithText("Table 1").fetchSemanticsNodes().isNotEmpty() }
            compose.onNodeWithText("Table 1").performClick()
            assertEquals(id, selected.get())
        } finally { db.close() }
    }
}
