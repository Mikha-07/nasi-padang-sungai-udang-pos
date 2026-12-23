package com.nasipadang.pos.ui.history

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
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.FilterChip
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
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
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import com.nasipadang.pos.data.OrderStatus
import com.nasipadang.pos.data.PosDao
import com.nasipadang.pos.data.TransactionRecord
import com.nasipadang.pos.data.formatRinggit
import com.nasipadang.pos.data.saleLabel
import com.nasipadang.pos.ui.orders.orderReference
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeParseException
import java.text.DateFormat
import java.util.Date
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch

val RestaurantZone: ZoneId = ZoneId.of("Asia/Kuala_Lumpur")

fun TransactionRecord.eventTime(): Long =
    order.statusChangedAtMillis ?: payment?.paidAtMillis ?: order.createdAtMillis

fun formatEventTime(time: Long): String =
    DateFormat.getDateTimeInstance(DateFormat.MEDIUM, DateFormat.SHORT).apply {
        timeZone = java.util.TimeZone.getTimeZone(RestaurantZone)
    }.format(Date(time))

private fun statusColor(status: OrderStatus): Color = when (status) {
    OrderStatus.PAID -> Color(0xFFE0F1E3)
    OrderStatus.REFUNDED -> Color(0xFFFFE1D8)
    OrderStatus.CANCELLED -> Color(0xFFE6E8EC)
    OrderStatus.UNPAID -> Color(0xFFFFEDC8)
}

private fun statusLabel(status: OrderStatus) = status.name.lowercase().replaceFirstChar(Char::uppercase)

@Composable
fun HistoryScreen(dao: PosDao, modifier: Modifier = Modifier) {
    val records by remember(dao) { dao.observeHistory() }.collectAsState(initial = emptyList())
    var filter by rememberSaveable { mutableStateOf("All") }
    var from by rememberSaveable { mutableStateOf("") }
    var to by rememberSaveable { mutableStateOf("") }
    var selected by rememberSaveable { mutableStateOf<String?>(null) }
    fun dateOrNull(value: String): LocalDate? = try {
        if (value.isBlank()) null else LocalDate.parse(value.trim())
    } catch (_: DateTimeParseException) { null }
    val start = dateOrNull(from)
    val end = dateOrNull(to)
    val invalid = (from.isNotBlank() && start == null) || (to.isNotBlank() && end == null) ||
        (start != null && end != null && start > end)
    val visible = if (invalid) emptyList() else records.filter {
        val day = Instant.ofEpochMilli(it.eventTime()).atZone(RestaurantZone).toLocalDate()
        (filter == "All" || it.order.status.name == filter) &&
            (start == null || day >= start) && (end == null || day <= end)
    }.sortedByDescending { it.eventTime() }
    Column(modifier, verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            listOf("All", "PAID", "CANCELLED", "REFUNDED").forEach {
                FilterChip(selected = filter == it, onClick = { filter = it },
                    label = { Text(if (it == "All") it else it.lowercase().replaceFirstChar(Char::uppercase)) })
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            OutlinedTextField(value = from, onValueChange = { from = it }, modifier = Modifier.weight(1f),
                label = { Text("From YYYY-MM-DD") }, singleLine = true)
            OutlinedTextField(value = to, onValueChange = { to = it }, modifier = Modifier.weight(1f),
                label = { Text("To YYYY-MM-DD") }, singleLine = true)
        }
        if (invalid) Text("Enter valid dates in order.", color = MaterialTheme.colorScheme.error)
        if (visible.isEmpty() && !invalid) Text("No transactions match this filter.")
        LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            items(visible, key = { it.order.id }) { record ->
                Card(modifier = Modifier.fillMaxWidth(), colors = CardDefaults.cardColors(containerColor = statusColor(record.order.status))) {
                    Column(Modifier.padding(12.dp)) {
                        Text("Order ${orderReference(record.order.id)} · ${statusLabel(record.order.status)}",
                            style = MaterialTheme.typography.titleMedium)
                        Text(record.order.saleLabel(), style = MaterialTheme.typography.labelLarge)
                        Text(formatEventTime(record.eventTime()))
                        Text(formatRinggit(record.order.totalSen))
                        TextButton(onClick = { selected = record.order.id }) { Text("View details") }
                    }
                }
            }
        }
    }
    records.find { it.order.id == selected }?.let { record ->
        var refund by remember { mutableStateOf(false) }
        AlertDialog(onDismissRequest = { selected = null }, title = { Text("Order ${orderReference(record.order.id)}") },
            text = {
                Column(Modifier.heightIn(max = 420.dp).verticalScroll(rememberScrollState()),
                    verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text("${statusLabel(record.order.status)} · ${record.order.saleLabel()} · ${formatEventTime(record.eventTime())}")
                    record.lines.forEach { Text("${it.quantity} × ${it.itemName} · ${formatRinggit(it.unitPriceSen * it.quantity)}") }
                    record.charges.forEach { Text("${it.description} · ${formatRinggit(it.amountSen)}") }
                    record.order.description?.let { Text(it) }
                    Text("Total ${formatRinggit(record.order.totalSen)}")
                    record.payment?.let { Text("Payment: ${it.method}") }
                    record.order.statusReason?.let { Text("Reason: $it") }
                }
            },
            confirmButton = {
                if (record.order.status == OrderStatus.PAID) TextButton(onClick = { refund = true }) { Text("Record refund") }
            },
            dismissButton = { TextButton(onClick = { selected = null }) { Text("Close") } })
        if (refund) ReasonDialog("Record full refund", "Refund", onDismiss = { refund = false }) { reason ->
            dao.refundOrder(record.order.id, reason)
            refund = false
        }
    }
}

@Composable
fun ReasonDialog(title: String, actionLabel: String, onDismiss: () -> Unit, action: suspend (String) -> Unit) {
    var reason by rememberSaveable { mutableStateOf("") }
    var error by rememberSaveable { mutableStateOf<String?>(null) }
    var saving by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    AlertDialog(onDismissRequest = { if (!saving) onDismiss() }, title = { Text(title) },
        text = {
            OutlinedTextField(value = reason, onValueChange = { reason = it; error = null },
                label = { Text("Reason") }, isError = error != null, supportingText = { error?.let { Text(it) } })
        },
        confirmButton = {
            Button(enabled = !saving, onClick = {
                saving = true
                scope.launch {
                    try {
                        action(reason)
                        onDismiss()
                    } catch (e: CancellationException) { throw e }
                    catch (e: IllegalArgumentException) { error = e.message }
                    catch (e: IllegalStateException) { error = e.message }
                    catch (e: Exception) { error = "Could not save. Please try again." }
                    finally { saving = false }
                }
            }) { Text(actionLabel) }
        },
        dismissButton = { TextButton(enabled = !saving, onClick = onDismiss) { Text("Cancel") } })
}
