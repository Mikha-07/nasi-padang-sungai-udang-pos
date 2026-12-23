package com.nasipadang.pos

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.nasipadang.pos.data.PosDatabase
import com.nasipadang.pos.ui.menu.MenuScreen
import com.nasipadang.pos.ui.orders.NewOrderScreen
import com.nasipadang.pos.ui.orders.OrderBoardScreen
import com.nasipadang.pos.ui.theme.NasiPadangPOSTheme

private enum class Screen(val label: String) {
    BOARD("Board"), MENU("Menu"), TABLES("Tables"), REPORTS("Reports")
}

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val database = PosDatabase.get(applicationContext)
        setContent {
            NasiPadangPOSTheme {
                PosHome(database)
            }
        }
    }
}

@Composable
private fun PosHome(database: PosDatabase) {
    var screen by rememberSaveable { mutableStateOf(Screen.BOARD) }
    var creatingOrder by rememberSaveable { mutableStateOf(false) }
    val dao = database.posDao()
    val tables by remember(dao) { dao.observeTables() }.collectAsState(initial = emptyList())

    Scaffold(
        bottomBar = {
            if (!creatingOrder) {
                NavigationBar {
                    Screen.entries.forEach { destination ->
                        NavigationBarItem(
                            selected = screen == destination,
                            onClick = { screen = destination },
                            icon = { Text(destination.label.take(1)) },
                            label = { Text(destination.label) }
                        )
                    }
                }
            }
        }
    ) { padding ->
        Column(
            modifier = Modifier.fillMaxSize().padding(padding).padding(24.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Text("Nasi Padang Sungai Udang", style = MaterialTheme.typography.titleMedium)
            Text(if (creatingOrder) "New order" else screen.label, style = MaterialTheme.typography.headlineLarge)
            when (screen) {
                Screen.BOARD -> if (creatingOrder) {
                    NewOrderScreen(dao, onClose = { creatingOrder = false }, modifier = Modifier.weight(1f))
                } else {
                    OrderBoardScreen(dao, onNewOrder = { creatingOrder = true }, modifier = Modifier.weight(1f))
                }
                Screen.MENU -> MenuScreen(dao, Modifier.weight(1f))
                Screen.TABLES -> Text("Tables: ${tables.size}\nTable management will be added later.")
                Screen.REPORTS -> Text("Sales reports will be added in a later phase.")
            }
        }
    }
}
