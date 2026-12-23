package com.nasipadang.pos.ui.reports

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Info
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Switch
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
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import com.nasipadang.pos.data.PosDao
import com.nasipadang.pos.data.RESTAURANT_ZONE
import com.nasipadang.pos.data.ReportAmount
import com.nasipadang.pos.data.ReportPeriod
import com.nasipadang.pos.data.formatRinggit
import com.nasipadang.pos.data.reportBreakdown
import com.nasipadang.pos.data.reportRange
import com.nasipadang.pos.data.summarizeSales
import java.time.LocalDate

fun signedRinggit(amount: Long): String = if (amount < 0) "-${formatRinggit(-amount)}" else formatRinggit(amount)

@Composable
fun ReportsScreen(dao: PosDao, modifier: Modifier = Modifier, onExchange: () -> Unit = {}) {
    val records by remember(dao) { dao.observeHistory() }.collectAsState(initial = emptyList())
    val expenses by remember(dao) { dao.observeExpenses() }.collectAsState(initial = emptyList())
    var periodName by rememberSaveable { mutableStateOf(ReportPeriod.DAY.name) }
    var offset by rememberSaveable { mutableStateOf(0L) }
    var byRevenue by rememberSaveable { mutableStateOf(false) }
    var showGraph by rememberSaveable { mutableStateOf(false) }
    var includeExpenses by rememberSaveable { mutableStateOf(false) }
    val period = ReportPeriod.valueOf(periodName)
    val today = LocalDate.now(RESTAURANT_ZONE)
    val range = reportRange(period, today, offset)
    val summary = remember(records, range) { summarizeSales(records, range) }
    val breakdown = remember(records, expenses, range) { reportBreakdown(records, expenses, range) }
    val previous = remember(records, period, today, offset) { summarizeSales(records, reportRange(period, today, offset - 1)) }
    val context = LocalContext.current
    Column(modifier, verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Button(onClick = { printSalesReport(context, range, summary, breakdown, includeExpenses, showGraph) }) {
                PrintIcon()
                Text(" Print report")
            }
            TextButton(onClick = onExchange) { Text("Data exchange") }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            ReportPeriod.entries.forEach { choice ->
                FilterChip(selected = choice == period, onClick = { periodName = choice.name; offset = 0 },
                    label = { Text(choice.name.lowercase().replaceFirstChar(Char::uppercase)) })
            }
        }
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            TextButton(onClick = { offset-- }) { Text("Previous") }
            Text("${range.start} – ${range.endExclusive.minusDays(1)}", Modifier.weight(1f))
            TextButton(enabled = offset < 0, onClick = { offset++ }) { Text("Next") }
        }
        LazyColumn(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            item {
                Card(Modifier.fillMaxWidth()) {
                    Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(5.dp)) {
                        Text("Sales summary", style = MaterialTheme.typography.titleLarge)
                        Text("Gross sales  ${formatRinggit(summary.grossSen)}")
                        Text("Payments received in this period.", style = MaterialTheme.typography.bodySmall)
                        Text("Refunds  ${formatRinggit(summary.refundSen)}")
                        Text("Refunds are counted on the day they are issued.", style = MaterialTheme.typography.bodySmall)
                        Text("Net sales  ${signedRinggit(summary.netSen)}", style = MaterialTheme.typography.titleMedium)
                        Text("Gross sales less refunds.")
                        Text("Payments  ${summary.transactionCount} · Average  ${formatRinggit(summary.averageSen)}")
                        Text("Previous period net  ${signedRinggit(previous.netSen)}")
                        Text("Change  ${signedRinggit(summary.netSen - previous.netSen)}")
                    }
                }
            }
            item {
                ReportToggle("Show sales graph", showGraph) { showGraph = it }
            }
            if (showGraph) item {
                Column(verticalArrangement = Arrangement.spacedBy(5.dp)) {
                    Text(if (period == ReportPeriod.DAY) "Gross sales by hour" else "Gross sales by day",
                        style = MaterialTheme.typography.titleLarge)
                    val max = breakdown.graph.maxOfOrNull { it.amountSen } ?: 0L
                    if (max == 0L) Text("No payments in this period.")
                    else breakdown.graph.filter { it.amountSen > 0 }.forEach { point ->
                        Text("${point.label} · ${formatRinggit(point.amountSen)}")
                        LinearProgressIndicator(progress = { point.amountSen.toFloat() / max }, modifier = Modifier.fillMaxWidth())
                    }
                }
            }
            item { AmountSection("Sales by order type", "Gross payments before refunds.", breakdown.channels) }
            item { AmountSection("Sales by payment method", "Gross payments before refunds.", breakdown.paymentMethods) }
            item {
                ReportToggle("Include Money out", includeExpenses) { includeExpenses = it }
            }
            if (includeExpenses) item {
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    AmountSection("Recorded expenses", "Expenses dated within this period, excluding voids.", breakdown.expenses)
                    Text("Money out  ${formatRinggit(breakdown.expenseTotalSen)}")
                    Text("Net sales less recorded expenses  ${signedRinggit(summary.netSen - breakdown.expenseTotalSen)}",
                        style = MaterialTheme.typography.titleMedium)
                    Text("This includes only expenses entered in Money out.", style = MaterialTheme.typography.bodySmall)
                }
            }
            item {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    FilterChip(selected = !byRevenue, onClick = { byRevenue = false }, label = { Text("By quantity") })
                    FilterChip(selected = byRevenue, onClick = { byRevenue = true }, label = { Text("By revenue") })
                }
                Text("Food sold before refunds", style = MaterialTheme.typography.titleLarge)
            }
            val ranked = if (byRevenue) summary.items.sortedByDescending { it.revenueSen } else summary.items.sortedByDescending { it.quantity }
            if (ranked.isEmpty()) item { Text("No itemised sales in this period.") }
            items(ranked, key = { it.foodId }) {
                Text("${it.name} · ${it.quantity} portions · ${formatRinggit(it.revenueSen)}")
            }
        }
    }
}

@Composable
private fun PrintIcon() {
    val color = MaterialTheme.colorScheme.onPrimary
    Canvas(Modifier.size(20.dp)) {
        val w = size.width
        val stroke = w * 0.09f
        drawRect(color, Offset(w * 0.25f, w * 0.05f), Size(w * 0.5f, w * 0.3f), style = Stroke(stroke))
        drawRect(color, Offset(w * 0.08f, w * 0.32f), Size(w * 0.84f, w * 0.43f), style = Stroke(stroke))
        drawRect(color, Offset(w * 0.25f, w * 0.65f), Size(w * 0.5f, w * 0.3f), style = Stroke(stroke))
    }
}

@Composable
private fun ReportToggle(label: String, checked: Boolean, onChange: (Boolean) -> Unit) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Icon(Icons.Default.Info, contentDescription = null, tint = MaterialTheme.colorScheme.primary)
        Text(label, Modifier.weight(1f).padding(start = 8.dp))
        Switch(checked = checked, onCheckedChange = onChange)
    }
}

@Composable
private fun AmountSection(title: String, explanation: String, amounts: List<ReportAmount>) {
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(title, style = MaterialTheme.typography.titleLarge)
        Text(explanation, style = MaterialTheme.typography.bodySmall)
        if (amounts.isEmpty()) Text("No entries in this period.")
        amounts.forEach {
            Row(Modifier.fillMaxWidth()) {
                Text(it.label, Modifier.weight(1f))
                Text(formatRinggit(it.amountSen))
            }
        }
    }
}
