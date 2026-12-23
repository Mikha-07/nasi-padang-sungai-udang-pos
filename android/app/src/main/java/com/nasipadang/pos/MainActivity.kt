package com.nasipadang.pos

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.DateRange
import androidx.compose.material.icons.filled.Home
import androidx.compose.material.icons.filled.Info
import androidx.compose.material.icons.filled.List
import androidx.compose.material.icons.filled.Place
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.ShoppingCart
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationRail
import androidx.compose.material3.NavigationRailItem
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.unit.dp
import com.nasipadang.pos.data.PosDatabase
import com.nasipadang.pos.data.OrderChannel
import com.nasipadang.pos.ui.assistant.AssistantScreen
import com.nasipadang.pos.ui.exchange.DataExchangeScreen
import com.nasipadang.pos.ui.expenses.MoneyOutScreen
import com.nasipadang.pos.ui.history.HistoryScreen
import com.nasipadang.pos.ui.reports.ReportsScreen
import com.nasipadang.pos.ui.menu.MenuScreen
import com.nasipadang.pos.ui.orders.NewOrderScreen
import com.nasipadang.pos.ui.orders.OrderBoardScreen
import com.nasipadang.pos.ui.tables.TablesScreen
import com.nasipadang.pos.ui.theme.NasiPadangPOSTheme

private enum class Screen(val label: String, val icon: ImageVector) {
    BOARD("Order slips", Icons.Default.Home), FLOOR("Sales", Icons.Default.Place), MENU("Food menu", Icons.Default.List),
    HISTORY("Sales history", Icons.Default.DateRange),
    REPORTS("Sales reports", Icons.Default.Info), MONEY_OUT("Money out", Icons.Default.ShoppingCart),
    ASSISTANT("Sales help", Icons.Default.Search)
}

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val database = PosDatabase.get(applicationContext)
        setContent { NasiPadangPOSTheme { PosHome(database) } }
    }
}

@Composable
private fun BrandHeader(showLogo: Boolean) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        if (showLogo) {
            Image(painterResource(R.drawable.jpos_mark), contentDescription = "J-POS logo",
                modifier = Modifier.size(44.dp).clip(RoundedCornerShape(12.dp)).background(Color(0xFFFFF1E3)).padding(4.dp))
        }
        Column {
            Text("J-POS", style = MaterialTheme.typography.titleLarge, color = MaterialTheme.colorScheme.primary)
            Text("Nasi Padang Sungai Udang", style = MaterialTheme.typography.labelLarge,
                color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}

@Composable
private fun PosHome(database: PosDatabase) {
    var screen by rememberSaveable { mutableStateOf(Screen.BOARD) }
    var creatingOrder by rememberSaveable { mutableStateOf(false) }
    var orderTableId by rememberSaveable { mutableStateOf<String?>(null) }
    var orderChannel by rememberSaveable { mutableStateOf(OrderChannel.TAKEAWAY) }
    var exchanging by rememberSaveable { mutableStateOf(false) }
    var more by rememberSaveable { mutableStateOf(false) }
    val dao = database.posDao()
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val useRail = maxWidth >= 840.dp
        val showNavigation = !creatingOrder && !exchanging
        Row(Modifier.fillMaxSize()) {
            if (useRail && showNavigation) {
                NavigationRail(modifier = Modifier.width(112.dp)) {
                    Image(painterResource(R.drawable.jpos_mark), contentDescription = null,
                        modifier = Modifier.size(42.dp))
                    Spacer(Modifier.height(16.dp))
                    Screen.entries.forEach { destination ->
                        NavigationRailItem(selected = screen == destination, onClick = { screen = destination },
                            icon = { Icon(destination.icon, contentDescription = null) },
                            label = { Text(destination.label) })
                    }
                }
            }
            Scaffold(modifier = Modifier.weight(1f), bottomBar = {
                if (!useRail && showNavigation) {
                    NavigationBar {
                        Screen.entries.filter { it in listOf(Screen.BOARD, Screen.FLOOR, Screen.MENU, Screen.MONEY_OUT) }.forEach { destination ->
                            NavigationBarItem(selected = screen == destination, onClick = { screen = destination },
                                icon = { Icon(destination.icon, contentDescription = null) },
                                label = { Text(destination.label) })
                        }
                        NavigationBarItem(selected = screen in listOf(Screen.HISTORY, Screen.REPORTS, Screen.ASSISTANT),
                            onClick = { more = true }, icon = {
                                Box {
                                    Icon(Icons.Default.MoreVert, contentDescription = null)
                                    DropdownMenu(expanded = more, onDismissRequest = { more = false }) {
                                        listOf(Screen.HISTORY, Screen.REPORTS, Screen.ASSISTANT).forEach { destination ->
                                            DropdownMenuItem(text = { Text(destination.label) }, leadingIcon = { Icon(destination.icon, null) },
                                                onClick = { screen = destination; more = false })
                                        }
                                    }
                                }
                            }, label = { Text("More") })
                    }
                }
            }) { padding ->
                Column(Modifier.fillMaxSize().padding(padding).padding(horizontal = if (useRail) 28.dp else 16.dp, vertical = 12.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    BrandHeader(showLogo = !useRail || !showNavigation)
                    Text(if (creatingOrder) "New order" else if (exchanging) "Data exchange" else screen.label,
                        style = MaterialTheme.typography.headlineMedium)
                    if (creatingOrder) {
                        NewOrderScreen(dao, onClose = { creatingOrder = false; orderTableId = null },
                            modifier = Modifier.weight(1f), initialTableId = orderTableId, initialChannel = orderChannel)
                    } else when (screen) {
                        Screen.FLOOR -> com.nasipadang.pos.ui.tables.FloorOrdersScreen(dao, Modifier.weight(1f), onNewOrder = {
                            orderTableId = it; orderChannel = if (it == null) OrderChannel.TAKEAWAY else OrderChannel.DINE_IN
                            creatingOrder = true
                        }, onPaperBoard = { screen = Screen.BOARD }, onCounterOrder = {
                            orderTableId = null; orderChannel = it; creatingOrder = true
                        })
                        Screen.BOARD -> OrderBoardScreen(dao, onNewOrder = {
                            orderTableId = null; orderChannel = OrderChannel.TAKEAWAY; creatingOrder = true
                        }, modifier = Modifier.weight(1f))
                        Screen.MENU -> MenuScreen(dao, Modifier.weight(1f))
                        Screen.HISTORY -> HistoryScreen(dao, Modifier.weight(1f))
                        Screen.MONEY_OUT -> MoneyOutScreen(dao, Modifier.weight(1f))
                        Screen.REPORTS -> if (exchanging) {
                            DataExchangeScreen(dao, onClose = { exchanging = false }, modifier = Modifier.weight(1f))
                        } else {
                            ReportsScreen(dao, Modifier.weight(1f), onExchange = { exchanging = true })
                        }
                        Screen.ASSISTANT -> AssistantScreen(dao, Modifier.weight(1f))
                    }
                }
            }
        }
    }
}
