package com.nasipadang.pos.ui.tables

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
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
import com.nasipadang.pos.data.PosDao
import com.nasipadang.pos.data.formatRinggit
import com.nasipadang.pos.ui.EmptyPanel
import com.nasipadang.pos.ui.SectionHeading
import com.nasipadang.pos.ui.orders.MoveTableDialog
import com.nasipadang.pos.ui.orders.OrderDetails
import com.nasipadang.pos.ui.orders.orderReference
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Place

@Composable
fun FloorOrdersScreen(dao: PosDao, modifier: Modifier = Modifier, onNewOrder: (String?) -> Unit, onPaperBoard: () -> Unit) {
    val tables by remember(dao) { dao.observeTables() }.collectAsState(initial = emptyList())
    val orders by remember(dao) { dao.observeBoardOrders() }.collectAsState(initial = emptyList())
    var managing by rememberSaveable { mutableStateOf(false) }
    var adding by rememberSaveable { mutableStateOf(false) }
    var selectedTable by rememberSaveable { mutableStateOf<String?>(null) }
    var showUnassigned by rememberSaveable { mutableStateOf(false) }
    var selectedOrder by rememberSaveable { mutableStateOf<String?>(null) }
    var movingOrder by rememberSaveable { mutableStateOf<String?>(null) }
    val unassigned = orders.filter { it.order.tableId == null }
    BackHandler(enabled = managing) { managing = false }

    Column(modifier, verticalArrangement = Arrangement.spacedBy(10.dp)) {
        if (managing) {
            TextButton(onClick = { managing = false }) { Text("Back to floor plan") }
            TablesScreen(dao, Modifier.weight(1f))
        } else {
            SectionHeading("Tables and open orders", "${tables.size} tables · ${orders.size} open orders") {
                Button(onClick = { onNewOrder(null) }) { Text("Order without table") }
            }
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalAlignment = Alignment.CenterVertically) {
                OutlinedButton(onClick = { managing = true }) { Text("Arrange tables") }
                if (unassigned.isNotEmpty()) {
                    TextButton(onClick = { showUnassigned = true }) { Text("No table (${unassigned.size})") }
                }
                TextButton(onClick = onPaperBoard) { Text("Paper board") }
            }
            if (tables.isEmpty()) {
                Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    EmptyPanel(Icons.Default.Place, "Set up your floor plan",
                        "Add tables, then tap one to start an order.", "Add first table", { adding = true })
                }
            } else {
                Text("Tap a vacant table to start an order. Tap an occupied table to view its orders.", color = MaterialTheme.colorScheme.onSurfaceVariant,
                    style = MaterialTheme.typography.bodyMedium)
                TableFloorPlan(dao, tables, onOpen = { id ->
                    if (tables.find { it.id == id }?.occupied == false && orders.none { it.order.tableId == id }) onNewOrder(id)
                    else selectedTable = id
                }, onError = {},
                    modifier = Modifier.fillMaxSize(), orders = orders, editable = false)
            }
        }
    }
    if (adding) TableEditor(dao, null) { adding = false }
    val table = tables.find { it.id == selectedTable }
    if ((table != null || showUnassigned) && selectedOrder == null && movingOrder == null) {
        val list = if (showUnassigned) unassigned else orders.filter { it.order.tableId == table?.id }
        AlertDialog(onDismissRequest = { selectedTable = null; showUnassigned = false },
            title = { Text(if (showUnassigned) "Orders without a table" else "Table ${table?.number}") },
            text = {
                Column(Modifier.heightIn(max = 420.dp).verticalScroll(rememberScrollState()),
                    verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    if (list.isEmpty()) Text("No open orders at this table.")
                    list.forEach { entry ->
                        OrderPreview(entry, onClick = { selectedOrder = entry.order.id })
                    }
                }
            },
            confirmButton = {
                if (!showUnassigned) Button(onClick = {
                    val id = table?.id
                    selectedTable = null
                    onNewOrder(id)
                }) { Text("New order") }
            },
            dismissButton = { TextButton(onClick = { selectedTable = null; showUnassigned = false }) { Text("Close") } })
    }
    orders.find { it.order.id == selectedOrder }?.order?.let { order ->
        OrderDetails(dao, order, onDismiss = { selectedOrder = null }, onMove = {
            selectedOrder = null; movingOrder = order.id
        })
    }
    orders.find { it.order.id == movingOrder }?.order?.let { order ->
        MoveTableDialog(dao, order, tables, onDismiss = { movingOrder = null; selectedTable = null; showUnassigned = false })
    }
}

@Composable
private fun OrderPreview(entry: BoardOrder, onClick: () -> Unit) {
    OutlinedButton(onClick = onClick, modifier = Modifier.fillMaxWidth()) {
        Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Text("Order ${orderReference(entry.order.id)}", style = MaterialTheme.typography.titleMedium)
            Text(entry.lines.take(2).joinToString(", ") { "${it.quantity} × ${it.itemName}" }
                .ifEmpty { entry.order.description ?: "Quick total" }, maxLines = 2)
            Text(formatRinggit(entry.order.totalSen), style = MaterialTheme.typography.titleMedium)
        }
    }
}
