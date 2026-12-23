package com.nasipadang.pos.ui.tables

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.List
import androidx.compose.material.icons.filled.Place
import androidx.compose.material.icons.filled.Send
import androidx.compose.material.icons.filled.ShoppingCart
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.nasipadang.pos.data.BoardOrder
import com.nasipadang.pos.data.OrderChannel
import com.nasipadang.pos.data.PosDao
import com.nasipadang.pos.data.formatRinggit
import com.nasipadang.pos.data.saleLabel
import com.nasipadang.pos.ui.EmptyPanel
import com.nasipadang.pos.ui.SectionHeading
import com.nasipadang.pos.ui.orders.MoveTableDialog
import com.nasipadang.pos.ui.orders.OrderDetails
import com.nasipadang.pos.ui.orders.orderReference

@Composable
fun FloorOrdersScreen(dao: PosDao, modifier: Modifier = Modifier, onNewOrder: (String?) -> Unit,
    onPaperBoard: () -> Unit, onCounterOrder: (OrderChannel) -> Unit = { onNewOrder(null) }) {
    val tables by remember(dao) { dao.observeTables() }.collectAsState(initial = emptyList())
    val orders by remember(dao) { dao.observeBoardOrders() }.collectAsState(initial = emptyList())
    var managing by rememberSaveable { mutableStateOf(false) }
    var adding by rememberSaveable { mutableStateOf(false) }
    var selectedTable by rememberSaveable { mutableStateOf<String?>(null) }
    var selectedOrder by rememberSaveable { mutableStateOf<String?>(null) }
    var movingOrder by rememberSaveable { mutableStateOf<String?>(null) }
    val counterOrders = orders.filter { it.order.channel != OrderChannel.DINE_IN }
    BackHandler(enabled = managing) { managing = false }
    BoxWithConstraints(modifier) {
        val wide = maxWidth >= 700.dp
        Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            if (managing) {
                TextButton(onClick = { managing = false }) { Text("Back to Sales") }
                TablesScreen(dao, Modifier.weight(1f))
            } else {
                SectionHeading("Dine-in tables", "${tables.size} tables · ${orders.count { it.order.channel == OrderChannel.DINE_IN }} open orders") {
                    OutlinedButton(onClick = { managing = true }) { Text("Edit layout") }
                }
                val floor: @Composable (Modifier) -> Unit = { areaModifier ->
                    Column(areaModifier, verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        if (tables.isEmpty()) {
                            Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.Center) {
                                EmptyPanel(Icons.Default.Place, "Set up your tables",
                                    "Add tables, then tap one to start a dine-in order.", "Add first table", { adding = true })
                            }
                        } else {
                            Text("Tap a table to start or view an order.", style = MaterialTheme.typography.bodyMedium,
                                color = MaterialTheme.colorScheme.onSurfaceVariant)
                            TableFloorPlan(dao, tables, onOpen = { id ->
                                if (orders.none { it.order.tableId == id }) onNewOrder(id) else selectedTable = id
                            }, onError = {}, modifier = Modifier.weight(1f).fillMaxWidth(), orders = orders, editable = false)
                        }
                    }
                }
                if (wide) {
                    Row(Modifier.weight(1f).fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        floor(Modifier.weight(1f).fillMaxHeight())
                        CounterPanel(Modifier.width(260.dp).fillMaxHeight(), counterOrders, onCounterOrder,
                            onSelect = { selectedOrder = it }, onPaperBoard = onPaperBoard)
                    }
                } else {
                    floor(Modifier.weight(1f).fillMaxWidth())
                    CounterPanel(Modifier.fillMaxWidth().heightIn(max = 210.dp), counterOrders, onCounterOrder,
                        onSelect = { selectedOrder = it }, onPaperBoard = onPaperBoard)
                }
            }
        }
    }
    if (adding) TableEditor(dao, null) { adding = false }
    val table = tables.find { it.id == selectedTable }
    if (table != null && selectedOrder == null && movingOrder == null) {
        val list = orders.filter { it.order.tableId == table.id }
        AlertDialog(onDismissRequest = { selectedTable = null }, title = { Text("Table ${table.number}") },
            text = {
                Column(Modifier.heightIn(max = 420.dp).verticalScroll(rememberScrollState()),
                    verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    list.forEach { entry -> OrderPreview(entry) { selectedTable = null; selectedOrder = entry.order.id } }
                }
            },
            confirmButton = { Button(onClick = { selectedTable = null; onNewOrder(table.id) }) { Text("New order") } },
            dismissButton = { TextButton(onClick = { selectedTable = null }) { Text("Close") } })
    }
    orders.find { it.order.id == selectedOrder }?.order?.let { order ->
        OrderDetails(dao, order, onDismiss = { selectedOrder = null }, onMove = {
            selectedOrder = null; movingOrder = order.id
        })
    }
    orders.find { it.order.id == movingOrder }?.order?.let { order ->
        MoveTableDialog(dao, order, tables, onDismiss = { movingOrder = null; selectedTable = null })
    }
}

@Composable
private fun CounterPanel(modifier: Modifier, orders: List<BoardOrder>, onNew: (OrderChannel) -> Unit,
    onSelect: (String) -> Unit, onPaperBoard: () -> Unit) {
    Card(modifier) {
        Column(Modifier.fillMaxWidth().padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text("Counter", style = MaterialTheme.typography.titleLarge)
            Text("${orders.size} open takeaway and delivery orders", style = MaterialTheme.typography.bodySmall)
            Button(onClick = { onNew(OrderChannel.TAKEAWAY) }, modifier = Modifier.fillMaxWidth()) {
                Icon(Icons.Default.ShoppingCart, null); Text(" New takeaway")
            }
            OutlinedButton(onClick = { onNew(OrderChannel.DELIVERY) }, modifier = Modifier.fillMaxWidth()) {
                Icon(Icons.Default.Send, null); Text(" New delivery")
            }
            TextButton(onClick = onPaperBoard) { Icon(Icons.Default.List, null); Text(" Order slips") }
            Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                if (orders.isEmpty()) Text("No open counter orders.", style = MaterialTheme.typography.bodySmall)
                orders.forEach { entry -> OrderPreview(entry) { onSelect(entry.order.id) } }
            }
        }
    }
}

@Composable
private fun OrderPreview(entry: BoardOrder, onClick: () -> Unit) {
    OutlinedButton(onClick = onClick, modifier = Modifier.fillMaxWidth()) {
        Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Text("${entry.order.saleLabel()} · ${orderReference(entry.order.id)}", style = MaterialTheme.typography.titleMedium)
            Text(entry.lines.take(2).joinToString(", ") { "${it.quantity} × ${it.itemName}" }
                .ifEmpty { entry.order.description ?: "Quick total" }, maxLines = 2)
            Text(formatRinggit(entry.order.totalSen), style = MaterialTheme.typography.titleMedium)
        }
    }
}
