package com.nasipadang.pos

import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipe
import androidx.room.Room
import androidx.test.platform.app.InstrumentationRegistry
import com.nasipadang.pos.data.PosDatabase
import com.nasipadang.pos.ui.orders.PaperBoard
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertFalse
import org.junit.Rule
import org.junit.Test
import java.util.concurrent.atomic.AtomicBoolean

class PaperBoardUiTest {
    @get:Rule val compose = createComposeRule()

    @Test
    fun draggingASlipSavesItsPosition() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val database = Room.inMemoryDatabaseBuilder(context, PosDatabase::class.java).build()
        val dao = database.posDao()
        val opened = AtomicBoolean(false)
        val id = runBlocking {
            val orderId = dao.createQuickOrder(1700, "Test order")
            dao.placeNewBoardOrders(1)
            orderId
        }
        val boardOrders = dao.observeBoardOrders()
        try {
            compose.setContent {
                val orders by boardOrders.collectAsState(initial = emptyList())
                PaperBoard(orders = orders, tables = emptyList(), dao = dao,
                    onOpen = { opened.set(true) }, onError = { throw AssertionError(it) },
                    modifier = Modifier.fillMaxSize())
            }
            val reference = id.take(8).uppercase(java.util.Locale.ROOT)
            val slip = compose.onNodeWithContentDescription("Order $reference. Drag to move, tap for details.")
            slip.performTouchInput {
                swipe(start = center, end = center + Offset(60f, 50f), durationMillis = 700)
            }
            compose.waitUntil(timeoutMillis = 10_000) {
                runBlocking { dao.observeOrder(id).first()!!.paperX > 12f }
            }
            assertFalse(opened.get())
        } finally {
            database.close()
        }
    }
}
