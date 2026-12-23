package com.nasipadang.pos.ui.orders

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.Home
import androidx.compose.material3.Icon
import androidx.compose.ui.Alignment
import com.nasipadang.pos.ui.EmptyPanel
import com.nasipadang.pos.ui.SectionHeading
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.nasipadang.pos.data.OrderEntity
import com.nasipadang.pos.data.OrderKind
import com.nasipadang.pos.data.OrderChannel
import com.nasipadang.pos.data.DeliveryPartner
import com.nasipadang.pos.data.saleLabel
import com.nasipadang.pos.data.PaymentMethod
import com.nasipadang.pos.data.PosDao
import com.nasipadang.pos.data.PosTableEntity
import com.nasipadang.pos.data.formatRinggit
import com.nasipadang.pos.ui.history.ReasonDialog
import java.text.DateFormat
import java.util.Date
import java.util.Locale
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch

internal fun orderReference(id: String): String = id.take(8).uppercase(Locale.ROOT)

@Composable
fun OrderBoardScreen(dao: PosDao, onNewOrder: () -> Unit, modifier: Modifier = Modifier) {
    val orders by remember(dao) { dao.observeBoardOrders() }.collectAsState(initial = emptyList())
    val tables by remember(dao) { dao.observeTables() }.collectAsState(initial = emptyList())
    var selectedId by rememberSaveable { mutableStateOf<String?>(null) }
    var movingId by rememberSaveable { mutableStateOf<String?>(null) }
    val messages = remember { SnackbarHostState() }
    val scope = rememberCoroutineScope()
    androidx.compose.foundation.layout.Box(modifier) {
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            SectionHeading("Order board", "${orders.size} unpaid orders") {
                Button(onClick = onNewOrder) {
                    Icon(Icons.Default.Add, contentDescription = null)
                    Text("New order")
                }
            }
            if (orders.isEmpty()) {
                Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.Center) {
                    EmptyPanel(Icons.Default.Home, "No open orders",
                        "Create an order to place the first slip on the board.", "Create order", onNewOrder)
                }
            } else {
                Text("Tap a slip for details. Drag to arrange, or swipe empty space to move around.",
                    style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                PaperBoard(
                orders = orders, tables = tables, dao = dao,
                onOpen = { selectedId = it },
                onError = { message -> scope.launch { messages.showSnackbar(message) } },
                modifier = Modifier.weight(1f).fillMaxWidth()
                )
            }
        }
        SnackbarHost(hostState = messages, modifier = Modifier.align(androidx.compose.ui.Alignment.BottomCenter))
    }
    orders.find { it.order.id == selectedId }?.order?.let { order ->
        OrderDetails(dao, order, onDismiss = { selectedId = null }, onMove = {
            selectedId = null
            movingId = order.id
        })
    }
    orders.find { it.order.id == movingId }?.order?.let { order ->
        MoveTableDialog(dao, order, tables, onDismiss = { movingId = null })
    }
}

@Composable
internal fun OrderDetails(dao: PosDao, order: OrderEntity, onDismiss: () -> Unit, onMove: () -> Unit) {
    val lines by remember(dao, order.id) { dao.observeOrderLines(order.id) }.collectAsState(initial = emptyList())
    val charges by remember(dao, order.id) { dao.observeOrderCharges(order.id) }.collectAsState(initial = emptyList())
    var method by rememberSaveable { mutableStateOf(PaymentMethod.CASH) }
    var saving by remember { mutableStateOf(false) }
    var error by rememberSaveable { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()
    var cancelling by remember { mutableStateOf(false) }
    AlertDialog(
        onDismissRequest = { if (!saving) onDismiss() },
        title = { Text("Order ${orderReference(order.id)}") },
        text = {
            Column(modifier = Modifier.heightIn(max = 420.dp).verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(DateFormat.getDateTimeInstance(DateFormat.MEDIUM, DateFormat.SHORT).format(Date(order.createdAtMillis)))
                Text(order.saleLabel(), style = MaterialTheme.typography.labelLarge)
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
                OutlinedButton(enabled = !saving, onClick = onMove) {
                    Icon(Icons.Default.Edit, contentDescription = null); Text(" Change table or order type")
                }
                TextButton(enabled = !saving, onClick = { cancelling = true }) {
                    Icon(Icons.Default.Close, contentDescription = null, tint = MaterialTheme.colorScheme.error)
                    Text(" Cancel order", color = MaterialTheme.colorScheme.error)
                }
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
            }) {
                Icon(Icons.Default.Check, contentDescription = null)
                Text(if (saving) " Recording…" else " Record payment")
            }
        },
        dismissButton = { TextButton(enabled = !saving, onClick = onDismiss) { Text("Close") } }
    )
    if (cancelling) ReasonDialog("Cancel unpaid order", "Cancel order", onDismiss = { cancelling = false }) { reason ->
        dao.cancelOrder(order.id, reason)
        onDismiss()
    }
}

@Composable
internal fun MoveTableDialog(dao: PosDao, order: OrderEntity, tables: List<PosTableEntity>, onDismiss: () -> Unit) {
    var selected by rememberSaveable(order.id) {
        mutableStateOf(order.tableId ?: if (order.channel == OrderChannel.DELIVERY) "__delivery__" else "")
    }
    var adding by rememberSaveable { mutableStateOf(false) }
    var number by rememberSaveable { mutableStateOf("") }
    var name by rememberSaveable { mutableStateOf("") }
    var partner by rememberSaveable(order.id) { mutableStateOf(order.deliveryPartner) }
    var other by rememberSaveable(order.id) { mutableStateOf(order.deliveryOtherName.orEmpty()) }
    var saving by remember { mutableStateOf(false) }
    var error by rememberSaveable { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()
    AlertDialog(
        onDismissRequest = { if (!saving) onDismiss() },
        title = { Text(if (adding) "Add table" else "Change order destination") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                if (adding) {
                    OutlinedTextField(value = number, onValueChange = { number = it; error = null },
                        label = { Text("Table number") }, singleLine = true)
                    OutlinedTextField(value = name, onValueChange = { name = it },
                        label = { Text("Name (optional)") }, singleLine = true)
                } else {
                    ChoiceField("Destination", listOf("" to "Takeaway", "__delivery__" to "Delivery") + tables.map {
                        it.id to "${it.number} · ${it.name}"
                    }, selected) { selected = it; error = null }
                    if (selected == "__delivery__") {
                        ChoiceField("Delivery platform", DeliveryPartner.entries.map { it.name to it.label }, partner?.name) {
                            partner = DeliveryPartner.valueOf(it); error = null
                        }
                        if (partner == DeliveryPartner.OTHER) OutlinedTextField(value = other, onValueChange = { other = it },
                            label = { Text("Platform name") }, singleLine = true)
                    }
                    TextButton(onClick = { adding = true; error = null }) { Text("Add table") }
                }
                error?.let { Text(it, color = MaterialTheme.colorScheme.error) }
            }
        },
        confirmButton = {
            Button(enabled = !saving, onClick = {
                saving = true
                scope.launch {
                    try {
                        if (adding) {
                            selected = dao.createTable(number, name)
                            number = ""
                            name = ""
                            adding = false
                        } else {
                            val tableId = selected.takeUnless { it.isEmpty() || it == "__delivery__" }
                            val channel = when {
                                tableId != null -> OrderChannel.DINE_IN
                                selected == "__delivery__" -> OrderChannel.DELIVERY
                                else -> OrderChannel.TAKEAWAY
                            }
                            dao.moveOrderToTable(order.id, tableId, channel, partner, other)
                            onDismiss()
                        }
                    } catch (e: CancellationException) {
                        throw e
                    } catch (e: IllegalArgumentException) {
                        error = e.message
                    } catch (e: IllegalStateException) {
                        error = e.message ?: "Could not move the order."
                    } catch (e: Exception) {
                        error = "Could not save. Please try again."
                    } finally {
                        saving = false
                    }
                }
            }) { Text(if (adding) "Create table" else "Move order") }
        },
        dismissButton = {
            TextButton(enabled = !saving, onClick = {
                if (adding) { adding = false; error = null } else onDismiss()
            }) { Text(if (adding) "Back" else "Cancel") }
        }
    )
}
