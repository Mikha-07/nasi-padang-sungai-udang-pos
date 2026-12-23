package com.nasipadang.pos.ui.orders

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.background
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.ui.platform.LocalConfiguration
import com.nasipadang.pos.ui.MenuPhoto
import com.nasipadang.pos.data.foodSearchScore
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.FilterChip
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.Saver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import com.nasipadang.pos.data.DraftCharge
import com.nasipadang.pos.data.DraftLine
import com.nasipadang.pos.data.MAX_LINE_QUANTITY
import com.nasipadang.pos.data.OrderKind
import com.nasipadang.pos.data.OrderChannel
import com.nasipadang.pos.data.DeliveryPartner
import com.nasipadang.pos.data.PosDao
import com.nasipadang.pos.data.PricedQuantity
import com.nasipadang.pos.data.calculateTotal
import com.nasipadang.pos.data.formatRinggit
import com.nasipadang.pos.data.parseRinggit
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch

private val QuantitySaver = Saver<Map<String, Int>, ArrayList<String>>(
    save = { values -> ArrayList(values.map { (id, quantity) -> "$id:$quantity" }) },
    restore = { values -> values.associate { value -> value.substringBefore(':') to value.substringAfter(':').toInt() } }
)

private val ChargeSaver = Saver<List<DraftCharge>, ArrayList<String>>(
    save = { values -> ArrayList(values.flatMap { listOf(it.description, it.amountSen.toString()) }) },
    restore = { values -> values.chunked(2).map { DraftCharge(it[0], it[1].toLong()) } }
)

@Composable
internal fun ChoiceField(label: String, options: List<Pair<String, String>>, selected: String?, onSelect: (String) -> Unit) {
    var expanded by remember { mutableStateOf(false) }
    Column {
        Text(label, style = MaterialTheme.typography.labelLarge)
        Box {
            OutlinedButton(onClick = { expanded = true }) {
                Text(options.find { it.first == selected }?.second ?: "Select")
            }
            DropdownMenu(expanded = expanded, onDismissRequest = { expanded = false }) {
                options.forEach { (id, name) ->
                    DropdownMenuItem(text = { Text(name) }, onClick = {
                        onSelect(id)
                        expanded = false
                    })
                }
            }
        }
    }
}

@Composable
@OptIn(ExperimentalFoundationApi::class)
fun NewOrderScreen(dao: PosDao, onClose: () -> Unit, modifier: Modifier = Modifier, initialTableId: String? = null,
    initialChannel: OrderChannel = if (initialTableId == null) OrderChannel.TAKEAWAY else OrderChannel.DINE_IN) {
    val foods by remember(dao) { dao.observeFoodItems() }.collectAsState(initial = emptyList())
    val categories by remember(dao) { dao.observeCategories() }.collectAsState(initial = emptyList())
    val tables by remember(dao) { dao.observeTables() }.collectAsState(initial = emptyList())
    val popular by remember(dao) { dao.observeFoodPopularity() }.collectAsState(initial = emptyList())
    var kind by rememberSaveable { mutableStateOf(OrderKind.ITEMISED) }
    var quantities by rememberSaveable(stateSaver = QuantitySaver) { mutableStateOf(emptyMap<String, Int>()) }
    var charges by rememberSaveable(stateSaver = ChargeSaver) { mutableStateOf(emptyList<DraftCharge>()) }
    var quickPrice by rememberSaveable { mutableStateOf("") }
    var description by rememberSaveable { mutableStateOf("") }
    var search by rememberSaveable { mutableStateOf("") }
    var categoryFilter by rememberSaveable { mutableStateOf<String?>(null) }
    var popularOnly by rememberSaveable { mutableStateOf(false) }
    var tableId by rememberSaveable(initialTableId) { mutableStateOf(initialTableId.orEmpty()) }
    var channel by rememberSaveable(initialChannel) { mutableStateOf(initialChannel) }
    var partner by rememberSaveable { mutableStateOf<DeliveryPartner?>(null) }
    var otherPartner by rememberSaveable { mutableStateOf("") }
    var showCharge by remember { mutableStateOf(false) }
    var showReview by rememberSaveable { mutableStateOf(false) }
    var confirmDiscard by remember { mutableStateOf(false) }
    var saving by remember { mutableStateOf(false) }
    var error by rememberSaveable { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()
    val available = foods.filter { it.enabled }
    val byId = available.associateBy { it.id }
    val columns = if (LocalConfiguration.current.screenWidthDp >= 850) 2 else 1
    val priced = quantities.mapNotNull { (id, count) -> byId[id]?.let { PricedQuantity(it.priceSen, count) } }
    val itemTotal = if (priced.size == quantities.size) calculateTotal(priced, charges.map { it.amountSen }) else null
    val total = if (kind == OrderKind.ITEMISED) itemTotal else parseRinggit(quickPrice)
    val hasDraft = quantities.isNotEmpty() || charges.isNotEmpty() || quickPrice.isNotBlank() ||
        description.isNotBlank() || tableId != initialTableId.orEmpty() || channel != initialChannel ||
        partner != null || otherPartner.isNotBlank()
    val goBack = { if (!saving) { if (hasDraft) confirmDiscard = true else onClose() } }
    BackHandler(onBack = goBack)

    Column(modifier, verticalArrangement = Arrangement.spacedBy(8.dp)) {
        TextButton(onClick = goBack, enabled = !saving) { Text("Back") }
        LazyColumn(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            item {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    FilterChip(selected = kind == OrderKind.ITEMISED, onClick = {
                        kind = OrderKind.ITEMISED; error = null
                    }, label = { Text("Itemised") })
                    FilterChip(selected = kind == OrderKind.QUICK_TOTAL, onClick = {
                        kind = OrderKind.QUICK_TOTAL; error = null
                    }, label = { Text("Quick total") })
                }
            }
            item {
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text("Order type", style = MaterialTheme.typography.labelLarge)
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        OrderChannel.entries.forEach { option ->
                            FilterChip(selected = channel == option, onClick = {
                                channel = option; error = null
                                if (option != OrderChannel.DINE_IN) tableId = ""
                            }, label = { Text(option.label) })
                        }
                    }
                    if (channel == OrderChannel.DINE_IN) {
                        if (tables.isEmpty()) Text("Add a table in the floor plan first.")
                        else ChoiceField("Table", tables.map { it.id to "${it.number} · ${it.name}" }, tableId) { tableId = it }
                    }
                    if (channel == OrderChannel.DELIVERY) {
                        Text("Delivery platform", style = MaterialTheme.typography.labelLarge)
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            DeliveryPartner.entries.forEach { option ->
                                FilterChip(selected = partner == option, onClick = { partner = option; error = null },
                                    label = { Text(option.label) })
                            }
                        }
                        if (partner == DeliveryPartner.OTHER) OutlinedTextField(value = otherPartner,
                            onValueChange = { otherPartner = it; error = null }, label = { Text("Platform name") },
                            singleLine = true, modifier = Modifier.fillMaxWidth())
                    }
                }
            }
            if (kind == OrderKind.QUICK_TOTAL) {
                item {
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        OutlinedTextField(value = quickPrice, onValueChange = { quickPrice = it; error = null },
                            label = { Text("Total (RM)") }, singleLine = true, modifier = Modifier.fillMaxWidth(),
                            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal))
                        OutlinedTextField(value = description, onValueChange = { description = it; error = null },
                            label = { Text("Description (optional)") }, modifier = Modifier.fillMaxWidth())
                    }
                }
            } else {
                stickyHeader {
                    Column(Modifier.fillMaxWidth().background(MaterialTheme.colorScheme.background).padding(vertical = 6.dp),
                        verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        OutlinedTextField(value = search, onValueChange = {
                            search = it
                            if (it.isNotBlank()) { categoryFilter = null; popularOnly = false }
                        },
                            label = { Text("Find food or category") }, singleLine = true, modifier = Modifier.fillMaxWidth(),
                            leadingIcon = { Icon(Icons.Default.Search, contentDescription = null) },
                            trailingIcon = { if (search.isNotEmpty()) IconButton(onClick = { search = "" }) {
                                Icon(Icons.Default.Close, contentDescription = "Clear search")
                            } })
                        Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            FilterChip(selected = categoryFilter == null && !popularOnly, onClick = {
                                categoryFilter = null; popularOnly = false
                            }, label = { Text("All food") })
                            if (popular.isNotEmpty()) FilterChip(selected = popularOnly, onClick = {
                                popularOnly = true; categoryFilter = null; search = ""
                            }, label = { Text("Popular") })
                            categories.forEach { category ->
                                FilterChip(selected = categoryFilter == category.id, onClick = { categoryFilter = category.id; popularOnly = false },
                                    label = { Text(category.name) })
                            }
                        }
                    }
                }
                if (priced.size != quantities.size || available.isEmpty()) item {
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        if (priced.size != quantities.size) {
                            Text("A selected food is unavailable. Clear the selection and add available items.",
                                color = MaterialTheme.colorScheme.error)
                        }
                        if (available.isEmpty()) Text("No enabled foods. Add food in Menu first.")
                    }
                }
                val popularity = popular.associate { it.foodItemId to it.quantity }
                val categoryNames = categories.associate { it.id to it.name }
                val filtered = available.mapNotNull { food ->
                    val score = foodSearchScore(food.name, categoryNames[food.categoryId].orEmpty(), search)
                    if (score != null && (categoryFilter == null || food.categoryId == categoryFilter) &&
                        (!popularOnly || food.id in popularity)) food to score else null
                }.sortedWith(compareBy<Pair<com.nasipadang.pos.data.FoodItemEntity, Int>> { it.second }
                    .thenByDescending { popularity[it.first.id] ?: 0L }.thenBy { it.first.name.lowercase() })
                    .map { it.first }
                if (filtered.isEmpty() && available.isNotEmpty()) {
                    item {
                        Text("No matching food. Try another name or category.")
                        TextButton(onClick = { search = ""; categoryFilter = null; popularOnly = false }) { Text("Show all food") }
                    }
                }
                items(filtered.chunked(columns)) { row ->
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    row.forEach { food ->
                    val count = quantities[food.id] ?: 0
                    Card(onClick = {
                        if (count < MAX_LINE_QUANTITY) quantities = quantities + (food.id to count + 1)
                        error = null
                    }, modifier = Modifier.weight(1f), colors = CardDefaults.cardColors(
                        containerColor = if (count > 0) MaterialTheme.colorScheme.primaryContainer
                            else MaterialTheme.colorScheme.surfaceVariant
                    )) {
                        Row(modifier = Modifier.fillMaxWidth().padding(8.dp), verticalAlignment = Alignment.CenterVertically) {
                            MenuPhoto(food.photoBase64, Modifier.size(56.dp))
                            Column(modifier = Modifier.weight(1f)) {
                                Text(food.name, style = MaterialTheme.typography.titleMedium)
                                Text(formatRinggit(food.priceSen))
                            }
                            TextButton(enabled = count > 0, onClick = {
                                quantities = quantities.toMutableMap().apply {
                                    if (count <= 1) remove(food.id) else put(food.id, count - 1)
                                }
                                error = null
                            }) { Text("−") }
                            Text(count.toString())
                            TextButton(enabled = count < MAX_LINE_QUANTITY, onClick = {
                                quantities = quantities + (food.id to count + 1)
                                error = null
                            }) { Text("+") }
                        }
                    }
                    }
                    repeat(columns - row.size) { Spacer(Modifier.weight(1f)) }
                    }
                }
            }
        }
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Column(Modifier.weight(1f)) {
                Text(if (kind == OrderKind.ITEMISED) "${quantities.values.sum()} items selected" else "Quick total",
                    style = MaterialTheme.typography.labelLarge, color = MaterialTheme.colorScheme.onSurfaceVariant)
                Text(total?.let(::formatRinggit) ?: "—", style = MaterialTheme.typography.headlineSmall)
            }
            if (kind == OrderKind.ITEMISED) {
                OutlinedButton(enabled = quantities.isNotEmpty() || charges.isNotEmpty(), onClick = { showReview = true }) {
                    Text("Review")
                }
            }
        }
        error?.let { Text(it, color = MaterialTheme.colorScheme.error) }
        Button(enabled = !saving, modifier = Modifier.fillMaxWidth(), onClick = {
            if (channel == OrderChannel.DINE_IN && tableId.isEmpty()) {
                error = "Select a table for this dine-in order."
            } else if (channel == OrderChannel.DELIVERY && (partner == null ||
                    partner == DeliveryPartner.OTHER && (otherPartner.isBlank() || otherPartner.trim().length > 80))) {
                error = "Choose a delivery platform and enter its name if needed."
            } else if (total == null) {
                error = if (kind == OrderKind.ITEMISED) "Select food and check the total." else "Enter a valid total, such as 17.00."
            } else {
                saving = true
                scope.launch {
                    try {
                        if (kind == OrderKind.ITEMISED) {
                            dao.createItemisedOrder(quantities.map { DraftLine(it.key, it.value) }, charges, tableId.ifEmpty { null }, channel, partner, otherPartner)
                        } else {
                            dao.createQuickOrder(total, description, tableId.ifEmpty { null }, channel, partner, otherPartner)
                        }
                        onClose()
                    } catch (e: CancellationException) {
                        throw e
                    } catch (e: IllegalArgumentException) {
                        error = e.message
                    } catch (e: Exception) {
                        error = "Could not save the order. Please try again."
                    } finally {
                        saving = false
                    }
                }
            }
        }) { Text(if (saving) "Saving…" else "Save unpaid order") }
    }
    if (showReview) {
        AlertDialog(onDismissRequest = { showReview = false }, title = { Text("Review order") },
            text = {
                Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedButton(onClick = { showReview = false; showCharge = true }) { Text("Add custom charge") }
                    quantities.forEach { (id, count) ->
                        val food = byId[id]
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Column(Modifier.weight(1f)) {
                                Text("${count} × ${food?.name ?: "Unavailable food"}")
                                if (food != null) Text(formatRinggit(food.priceSen * count), style = MaterialTheme.typography.bodySmall)
                            }
                            TextButton(onClick = { quantities = quantities - id; error = null }) { Text("Remove") }
                        }
                    }
                    charges.forEachIndexed { index, charge ->
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text("${charge.description} · ${formatRinggit(charge.amountSen)}", Modifier.weight(1f))
                            TextButton(onClick = { charges = charges.filterIndexed { i, _ -> i != index } }) { Text("Remove") }
                        }
                    }
                    Text("Total ${total?.let(::formatRinggit) ?: "—"}", style = MaterialTheme.typography.titleLarge)
                }
            }, confirmButton = { Button(onClick = { showReview = false }) { Text("Done") } })
    }
    if (showCharge) {
        ChargeDialog(onDismiss = { showCharge = false }, onAdd = {
            charges = charges + it
            showCharge = false
            error = null
        })
    }
    if (confirmDiscard) {
        AlertDialog(onDismissRequest = { confirmDiscard = false }, title = { Text("Discard order?") },
            text = { Text("Your unsaved changes will be lost.") },
            confirmButton = { TextButton(onClick = { confirmDiscard = false; onClose() }) { Text("Discard") } },
            dismissButton = { TextButton(onClick = { confirmDiscard = false }) { Text("Keep editing") } })
    }
}

@Composable
private fun ChargeDialog(onDismiss: () -> Unit, onAdd: (DraftCharge) -> Unit) {
    var name by rememberSaveable { mutableStateOf("") }
    var price by rememberSaveable { mutableStateOf("") }
    var error by rememberSaveable { mutableStateOf<String?>(null) }
    AlertDialog(onDismissRequest = onDismiss, title = { Text("Add custom charge") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedTextField(value = name, onValueChange = { name = it; error = null },
                    label = { Text("Charge name") }, singleLine = true)
                OutlinedTextField(value = price, onValueChange = { price = it; error = null },
                    label = { Text("Amount (RM)") }, singleLine = true,
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal))
                error?.let { Text(it, color = MaterialTheme.colorScheme.error) }
            }
        },
        confirmButton = {
            Button(onClick = {
                val amount = parseRinggit(price)
                if (name.trim().isEmpty() || name.trim().length > 80 || amount == null) {
                    error = "Enter a charge name and valid amount."
                } else onAdd(DraftCharge(name.trim(), amount))
            }) { Text("Add") }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Cancel") } })
}
