package com.nasipadang.pos.ui.orders

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.nasipadang.pos.data.OrderEntity
import com.nasipadang.pos.data.OrderKind
import com.nasipadang.pos.data.PaymentMethod
import com.nasipadang.pos.data.PosDao
import com.nasipadang.pos.data.formatRinggit
import java.text.DateFormat
import java.util.Date
import java.util.Locale
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch

private fun orderReference(id: String): String = id.take(8).uppercase(Locale.ROOT)

@Composable
fun OrderBoardScreen(dao: PosDao, onNewOrder: () -> Unit, modifier: Modifier = Modifier) {
    val orders by remember(dao) { dao.observeUnpaidOrders() }.collectAsState(initial = emptyList())
    val tables by remember(dao) { dao.observeTables() }.collectAsState(initial = emptyList())
    var selectedId by rememberSaveable { mutableStateOf<String?>(null) }
    Column(modifier, verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Button(onClick = onNewOrder, modifier = Modifier.fillMaxWidth()) { Text("New order") }
        Text("Unpaid orders (${orders.size})", style = MaterialTheme.typography.titleLarge)
        if (orders.isEmpty()) Text("No unpaid orders yet.")
        LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            items(orders, key = { it.id }) { order ->
                val table = tables.find { it.id == order.tableId }
                Card(modifier = Modifier.fillMaxWidth()) {
                    Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        Text("Order ${orderReference(order.id)}", style = MaterialTheme.typography.titleMedium)
                        Text(table?.let { "Table ${it.number} · ${it.name}" } ?: "No table")
                        Text(if (order.kind == OrderKind.ITEMISED) "Itemised" else "Quick total")
                        order.description?.let { Text(it) }
                        Text(formatRinggit(order.totalSen), style = MaterialTheme.typography.titleLarge)
                        TextButton(onClick = { selectedId = order.id }) { Text("View / record payment") }
                    }
                }
            }
        }
    }
    orders.find { it.id == selectedId }?.let { order ->
        OrderDetails(dao, order, onDismiss = { selectedId = null })
    }
}

@Composable
private fun OrderDetails(dao: PosDao, order: OrderEntity, onDismiss: () -> Unit) {
    val lines by remember(dao, order.id) { dao.observeOrderLines(order.id) }.collectAsState(initial = emptyList())
    val charges by remember(dao, order.id) { dao.observeOrderCharges(order.id) }.collectAsState(initial = emptyList())
    var method by rememberSaveable { mutableStateOf(PaymentMethod.CASH) }
    var saving by remember { mutableStateOf(false) }
    var error by rememberSaveable { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()
    AlertDialog(
        onDismissRequest = { if (!saving) onDismiss() },
        title = { Text("Order ${orderReference(order.id)}") },
        text = {
            Column(modifier = Modifier.heightIn(max = 420.dp).verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(DateFormat.getDateTimeInstance(DateFormat.MEDIUM, DateFormat.SHORT).format(Date(order.createdAtMillis)))
                if (order.kind == OrderKind.ITEMISED) {
                    lines.forEach { line ->
                        Text("${line.itemName} × ${line.quantity} · ${formatRinggit(line.unitPriceSen * line.quantity)}")
                    }
                    charges.forEach { Text("${it.description} · ${formatRinggit(it.amountSen)}") }
                } else {
                    Text("Quick total")
                    order.description?.let { Text(it) }
                }
                Text("Total  ${formatRinggit(order.totalSen)}", style = MaterialTheme.typography.titleLarge)
                ChoiceField("Payment method", PaymentMethod.entries.map { it.name to it.label }, method.name) {
                    method = PaymentMethod.valueOf(it)
                }
                error?.let { Text(it, color = MaterialTheme.colorScheme.error) }
            }
        },
        confirmButton = {
            Button(enabled = !saving, onClick = {
                saving = true
                scope.launch {
                    try {
                        dao.recordPayment(order.id, method)
                        onDismiss()
                    } catch (e: CancellationException) {
                        throw e
                    } catch (e: IllegalStateException) {
                        error = e.message ?: "This order could not be paid."
                    } catch (e: Exception) {
                        error = "Could not record payment. Please try again."
                    } finally {
                        saving = false
                    }
                }
            }) { Text(if (saving) "Recording…" else "Record payment") }
        },
        dismissButton = { TextButton(enabled = !saving, onClick = onDismiss) { Text("Close") } }
    )
}
