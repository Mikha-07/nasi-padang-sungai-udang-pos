package com.nasipadang.pos.ui.expenses

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.FilterChip
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.rememberScrollState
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
import com.nasipadang.pos.data.ExpenseCategory
import com.nasipadang.pos.data.PosDao
import com.nasipadang.pos.data.RESTAURANT_ZONE
import com.nasipadang.pos.data.formatRinggit
import com.nasipadang.pos.data.parseRinggit
import com.nasipadang.pos.ui.SectionHeading
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import java.time.LocalDate

@Composable
fun MoneyOutScreen(dao: PosDao, modifier: Modifier = Modifier) {
    val expenses by remember(dao) { dao.observeExpenses() }.collectAsState(initial = emptyList())
    var adding by rememberSaveable { mutableStateOf(false) }
    var voidId by rememberSaveable { mutableStateOf<String?>(null) }
    var message by rememberSaveable { mutableStateOf("") }
    val scope = rememberCoroutineScope()
    Column(modifier, verticalArrangement = Arrangement.spacedBy(10.dp)) {
        SectionHeading("Money out", "Record spending such as ingredients, rent or wages.") {
            Button(onClick = { adding = true }) { Icon(Icons.Default.Add, null); Text(" Add expense") }
        }
        if (message.isNotEmpty()) Text(message)
        if (expenses.isEmpty()) Text("No expenses recorded yet.")
        LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            items(expenses, key = { it.id }) { expense ->
                Card(Modifier.fillMaxWidth()) {
                    Column(Modifier.fillMaxWidth().padding(12.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text(expense.category.label, style = MaterialTheme.typography.titleMedium)
                        Text("${expense.date} · ${formatRinggit(expense.amountSen)}")
                        if (expense.note.isNotBlank()) Text(expense.note)
                        if (expense.voided) Text("Voided", color = MaterialTheme.colorScheme.error)
                        else TextButton(onClick = { voidId = expense.id }) { Text("Void expense") }
                    }
                }
            }
        }
    }
    if (adding) ExpenseEditor(dao, onClose = { adding = false }, onSaved = { message = "Expense saved." })
    voidId?.let { id ->
        AlertDialog(onDismissRequest = { voidId = null }, title = { Text("Void this expense?") },
            text = { Text("It will remain in the list and stop counting in reports.") },
            confirmButton = { Button(onClick = {
                voidId = null
                scope.launch {
                    try { dao.voidExpense(id); message = "Expense voided." }
                    catch (e: CancellationException) { throw e }
                    catch (_: Exception) { message = "Could not void the expense." }
                }
            }) { Text("Void expense") } },
            dismissButton = { TextButton(onClick = { voidId = null }) { Text("Keep") } })
    }
}

@Composable
private fun ExpenseEditor(dao: PosDao, onClose: () -> Unit, onSaved: () -> Unit) {
    var category by rememberSaveable { mutableStateOf(ExpenseCategory.STOCK) }
    var amount by rememberSaveable { mutableStateOf("") }
    var date by rememberSaveable { mutableStateOf(LocalDate.now(RESTAURANT_ZONE).toString()) }
    var note by rememberSaveable { mutableStateOf("") }
    var error by rememberSaveable { mutableStateOf<String?>(null) }
    var saving by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    AlertDialog(onDismissRequest = { if (!saving) onClose() }, title = { Text("Add expense") },
        text = {
            Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("Category", style = MaterialTheme.typography.labelLarge)
                Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    ExpenseCategory.entries.forEach {
                        FilterChip(selected = category == it, onClick = { category = it }, label = { Text(it.label) })
                    }
                }
                OutlinedTextField(value = amount, onValueChange = { amount = it }, label = { Text("Amount (RM)") }, singleLine = true)
                OutlinedTextField(value = date, onValueChange = { date = it }, label = { Text("Date (YYYY-MM-DD)") }, singleLine = true)
                OutlinedTextField(value = note, onValueChange = { note = it }, label = { Text("Note (optional)") })
                error?.let { Text(it, color = MaterialTheme.colorScheme.error) }
            }
        }, confirmButton = { Button(enabled = !saving, onClick = {
            val sen = parseRinggit(amount)
            if (sen == null) error = "Enter a valid amount."
            else {
                saving = true
                scope.launch {
                    try { dao.saveExpense(category, sen, date.trim(), note); onSaved(); onClose() }
                    catch (e: CancellationException) { throw e }
                    catch (e: IllegalArgumentException) { error = e.message }
                    catch (_: Exception) { error = "Could not save the expense." }
                    finally { saving = false }
                }
            }
        }) { Text("Save expense") } },
        dismissButton = { TextButton(enabled = !saving, onClick = onClose) { Text("Cancel") } })
}
