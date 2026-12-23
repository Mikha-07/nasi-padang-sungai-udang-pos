package com.nasipadang.pos.ui.reports

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.Card
import androidx.compose.material3.Button
import androidx.compose.material3.FilterChip
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import com.nasipadang.pos.data.DateRange
import com.nasipadang.pos.data.PosDao
import com.nasipadang.pos.data.RESTAURANT_ZONE
import com.nasipadang.pos.data.ReportPeriod
import com.nasipadang.pos.data.formatRinggit
import com.nasipadang.pos.data.reportRange
import com.nasipadang.pos.data.summarizeSales
import java.time.LocalDate

fun signedRinggit(amount: Long): String = if (amount < 0) "-${formatRinggit(-amount)}" else formatRinggit(amount)

@Composable
fun ReportsScreen(dao: PosDao, modifier: Modifier = Modifier, onExchange: () -> Unit = {}) {
    val records by remember(dao) { dao.observeHistory() }.collectAsState(initial = emptyList())
    var periodName by rememberSaveable { mutableStateOf(ReportPeriod.DAY.name) }
    var offset by rememberSaveable { mutableStateOf(0L) }
    var byRevenue by rememberSaveable { mutableStateOf(false) }
    val period = ReportPeriod.valueOf(periodName)
    val today = LocalDate.now(RESTAURANT_ZONE)
    val range = reportRange(period, today, offset)
    val summary = remember(records, range) { summarizeSales(records, range) }
    val previous = remember(records, period, today, offset) { summarizeSales(records, reportRange(period, today, offset - 1)) }
    val days = remember(range) { generateSequence(range.start) { it.plusDays(1) }.takeWhile { it < range.endExclusive }.toList() }
    val daily = remember(records, days) { days.map { it to summarizeSales(records, DateRange(it, it.plusDays(1))).grossSen } }
    val maxDay = daily.maxOfOrNull { it.second } ?: 0L
    val context = LocalContext.current
    Column(modifier, verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Button(onClick = { printSalesReport(context, range, summary) }) { Text("Print report") }
            TextButton(onClick = onExchange) { Text("Data exchange") }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            ReportPeriod.entries.forEach { choice ->
                FilterChip(selected = choice == period, onClick = { periodName = choice.name; offset = 0 },
                    label = { Text(choice.name.lowercase().replaceFirstChar(Char::uppercase)) })
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            TextButton(onClick = { offset-- }) { Text("Previous") }
            Text("${range.start} – ${range.endExclusive.minusDays(1)}", Modifier.weight(1f))
            TextButton(enabled = offset < 0, onClick = { offset++ }) { Text("Next") }
        }
        LazyColumn(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            item {
                Card(Modifier.fillMaxWidth()) {
                    Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(5.dp)) {
                        Text("Sales summary", style = MaterialTheme.typography.titleLarge)
                        Text("Gross sales  ${formatRinggit(summary.grossSen)}")
                        Text("Refunds  ${formatRinggit(summary.refundSen)}")
                        Text("Net sales  ${signedRinggit(summary.netSen)}", style = MaterialTheme.typography.titleMedium)
                        Text("Payments  ${summary.transactionCount}")
                        Text("Average payment  ${formatRinggit(summary.averageSen)}")
                        Text("Previous period net  ${signedRinggit(previous.netSen)}")
                        Text("Change  ${signedRinggit(summary.netSen - previous.netSen)}")
                        Text("Discounts and ingredient costs are not recorded yet.",
                            style = MaterialTheme.typography.bodySmall)
                    }
                }
            }
            if (days.size > 1) {
                item { Text("Gross sales by day", style = MaterialTheme.typography.titleLarge) }
                items(daily) { (day, amount) ->
                    Column {
                        Text("$day · ${formatRinggit(amount)}")
                        LinearProgressIndicator(progress = { if (maxDay == 0L) 0f else amount.toFloat() / maxDay }, modifier = Modifier.fillMaxWidth())
                    }
                }
            }
            item {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    FilterChip(selected = !byRevenue, onClick = { byRevenue = false }, label = { Text("By quantity") })
                    FilterChip(selected = byRevenue, onClick = { byRevenue = true }, label = { Text("By revenue") })
                }
                Text("Itemised sales before refunds", style = MaterialTheme.typography.titleMedium)
            }
            val ranked = if (byRevenue) summary.items.sortedByDescending { it.revenueSen } else summary.items.sortedByDescending { it.quantity }
            if (ranked.isEmpty()) item { Text("No itemised sales in this period.") }
            items(ranked, key = { it.foodId }) {
                Text("${it.name} · ${it.quantity} portions · ${formatRinggit(it.revenueSen)}")
            }
        }
    }
}
