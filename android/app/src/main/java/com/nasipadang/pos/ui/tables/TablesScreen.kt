package com.nasipadang.pos.ui.tables

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.absoluteOffset
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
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
import androidx.compose.material.icons.filled.Place
import androidx.compose.material3.Icon
import com.nasipadang.pos.ui.EmptyPanel
import com.nasipadang.pos.ui.SectionHeading
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.zIndex
import com.nasipadang.pos.data.BoardPosition
import com.nasipadang.pos.data.BoardOrder
import com.nasipadang.pos.data.formatRinggit
import com.nasipadang.pos.ui.orders.orderReference
import com.nasipadang.pos.data.PosDao
import com.nasipadang.pos.data.PosTableEntity
import com.nasipadang.pos.data.TABLE_GAP_DP
import com.nasipadang.pos.data.TABLE_HEIGHT_DP
import com.nasipadang.pos.data.TABLE_MARGIN_DP
import com.nasipadang.pos.data.TABLE_WIDTH_DP
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import kotlin.math.roundToInt

@Composable
fun TablesScreen(dao: PosDao, modifier: Modifier = Modifier) {
    val tables by remember(dao) { dao.observeTables() }.collectAsState(initial = emptyList())
    val orders by remember(dao) { dao.observeBoardOrders() }.collectAsState(initial = emptyList())
    var adding by rememberSaveable { mutableStateOf(false) }
    var editingId by rememberSaveable { mutableStateOf<String?>(null) }
    val messages = remember { SnackbarHostState() }
    val scope = rememberCoroutineScope()
    Box(modifier) {
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            SectionHeading("Edit floor plan", "${tables.size} tables") {
                Button(onClick = { adding = true }) {
                    Icon(Icons.Default.Add, contentDescription = null)
                    Text("Add table")
                }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                StatusLegend(Color(0xFFF5C5BF), "Occupied")
                StatusLegend(Color(0xFFC6E5C7), "Vacant")
            }
            Text("Drag tables to arrange the floor plan. Tap a table to manage it.",
                style = MaterialTheme.typography.bodySmall)
            if (tables.isEmpty()) {
                Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.Center) {
                    EmptyPanel(Icons.Default.Place, "No tables yet", "Add a table to start your floor plan.",
                        "Add table", { adding = true })
                }
            } else {
                TableFloorPlan(dao, tables, onOpen = { editingId = it }, onError = {
                    scope.launch { messages.showSnackbar(it) }
                }, modifier = Modifier.weight(1f).fillMaxWidth(), orders = orders)
            }
        }
        SnackbarHost(hostState = messages, modifier = Modifier.align(Alignment.BottomCenter))
    }
    if (adding) TableEditor(dao, null, onDismiss = { adding = false })
    tables.find { it.id == editingId }?.let { table ->
        TableEditor(dao, table, onDismiss = { editingId = null })
    }
}

@Composable
private fun StatusLegend(color: Color, label: String) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
        Box(Modifier.size(14.dp).background(color, RoundedCornerShape(3.dp)))
        Text(label, style = MaterialTheme.typography.labelLarge)
    }
}

@Composable
internal fun TableFloorPlan(
    dao: PosDao,
    tables: List<PosTableEntity>,
    onOpen: (String) -> Unit,
    onError: (String) -> Unit,
    modifier: Modifier = Modifier,
    orders: List<BoardOrder> = emptyList(),
    editable: Boolean = true
) {
    val horizontal = rememberScrollState()
    val vertical = rememberScrollState()
    var frontId by rememberSaveable { mutableStateOf<String?>(null) }
    var attempt by remember { mutableStateOf(0) }
    var failed by remember { mutableStateOf(false) }
    var zoom by rememberSaveable { mutableStateOf(1f) }
    BoxWithConstraints(modifier) {
        val columns = ((maxWidth.value - TABLE_MARGIN_DP) / (TABLE_WIDTH_DP + TABLE_GAP_DP)).toInt().coerceIn(1, 8)
        LaunchedEffect(tables.map { it.id }, columns, attempt) {
            if (tables.any { it.positionX == 0f && it.positionY == 0f }) {
                try {
                    dao.placeNewTables(columns)
                    failed = false
                } catch (e: CancellationException) {
                    throw e
                } catch (e: Exception) {
                    failed = true
                }
            }
        }
        val placed = tables.filter { it.positionX != 0f || it.positionY != 0f }
        val width = maxOf(maxWidth.value + 160f,
            (placed.maxOfOrNull { it.positionX } ?: 0f) + TABLE_WIDTH_DP + TABLE_MARGIN_DP + 160f)
        val height = maxOf(maxHeight.value + 160f,
            (placed.maxOfOrNull { it.positionY } ?: 0f) + TABLE_HEIGHT_DP + TABLE_MARGIN_DP + 160f)
        Column(Modifier.fillMaxSize()) {
            if (!editable) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text("Table view", style = MaterialTheme.typography.labelLarge)
                    TextButton(enabled = zoom > 0.5f, onClick = { zoom = (zoom - 0.25f).coerceAtLeast(0.5f) }) { Text("−") }
                    Text("${(zoom * 100).toInt()}%")
                    TextButton(enabled = zoom < 1.25f, onClick = { zoom = (zoom + 0.25f).coerceAtMost(1.25f) }) { Text("+") }
                    TextButton(enabled = zoom != 1f, onClick = { zoom = 1f }) { Text("Reset") }
                }
            }
            Box(Modifier.fillMaxSize().background(Color(0xFFE8DDC8), RoundedCornerShape(12.dp))) {
                val scale = if (editable) 1f else zoom
                Box(Modifier.fillMaxSize().horizontalScroll(horizontal).verticalScroll(vertical)) {
                    Box(Modifier.size((width * scale).dp, (height * scale).dp)) {
                    Box(Modifier.wrapContentSize(Alignment.TopStart, unbounded = true)
                        .requiredSize(width.dp, height.dp).graphicsLayer {
                            scaleX = scale; scaleY = scale
                            transformOrigin = TransformOrigin(0f, 0f)
                        }) {
                    placed.forEach { table ->
                        key(table.id) {
                            TableTile(table, dao, width - TABLE_WIDTH_DP - TABLE_MARGIN_DP,
                                height - TABLE_HEIGHT_DP - TABLE_MARGIN_DP, frontId == table.id,
                                onFront = { frontId = table.id }, onOpen = { onOpen(table.id) }, onError = onError,
                                orders = orders.filter { it.order.tableId == table.id }, editable = editable)
                        }
                    }
                    }
                    }
                }
                if (tables.isEmpty()) Text("No tables yet", Modifier.align(Alignment.Center), color = Color(0xFF493722))
                if (failed) TextButton(onClick = { attempt++ }, modifier = Modifier.align(Alignment.Center)) {
                    Text("Retry placing tables")
                }
            }
        }
    }
}

@Composable
private fun TableTile(
    table: PosTableEntity, dao: PosDao, maxX: Float, maxY: Float, front: Boolean,
    onFront: () -> Unit, onOpen: () -> Unit, onError: (String) -> Unit,
    orders: List<BoardOrder>, editable: Boolean
) {
    val density = LocalDensity.current.density
    val scope = rememberCoroutineScope()
    var position by remember(table.id) { mutableStateOf(BoardPosition(table.positionX, table.positionY)) }
    var dragging by remember { mutableStateOf(false) }
    var saving by remember { mutableStateOf(false) }
    LaunchedEffect(table.positionX, table.positionY) {
        if (!dragging && !saving) position = BoardPosition(table.positionX, table.positionY)
    }
    Box(
        Modifier.absoluteOffset { IntOffset((position.x * density).roundToInt(), (position.y * density).roundToInt()) }
            .size(TABLE_WIDTH_DP.dp, TABLE_HEIGHT_DP.dp)
            .zIndex(if (dragging) 3f else if (front) 2f else 1f)
            .background(if (orders.isNotEmpty()) Color(0xFFF5C5BF) else Color(0xFFC6E5C7), RoundedCornerShape(12.dp))
            .clickable(enabled = !saving) { onFront(); onOpen() }
            .pointerInput(table.id, density, maxX, maxY, saving, editable) {
                if (!saving && editable) detectDragGestures(
                    onDragStart = { dragging = true; onFront() },
                    onDragCancel = { dragging = false; position = BoardPosition(table.positionX, table.positionY) },
                    onDragEnd = {
                        dragging = false
                        val dropped = position
                        saving = true
                        scope.launch {
                            try {
                                dao.saveTablePosition(table.id, dropped)
                            } catch (e: CancellationException) {
                                throw e
                            } catch (e: Exception) {
                                position = BoardPosition(table.positionX, table.positionY)
                                onError("Could not save the table position. Please try again.")
                            } finally {
                                saving = false
                            }
                        }
                    },
                    onDrag = { change, amount ->
                        change.consume()
                        position = BoardPosition(
                            (position.x + amount.x / density).coerceIn(TABLE_MARGIN_DP, maxX),
                            (position.y + amount.y / density).coerceIn(TABLE_MARGIN_DP, maxY)
                        )
                    }
                )
            }.padding(12.dp)
    ) {
        Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Text("Table ${table.number}", style = MaterialTheme.typography.titleMedium, maxLines = 1,
                overflow = TextOverflow.Ellipsis, color = Color(0xFF30251F))
            if (orders.isNotEmpty()) {
                Text(if (orders.size == 1) "Occupied · ${orderReference(orders.first().order.id)}" else "Occupied · ${orders.size} orders",
                    style = MaterialTheme.typography.labelMedium, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text(formatRinggit(orders.sumOf { it.order.totalSen }), style = MaterialTheme.typography.titleSmall)
            } else {
                Text(table.name, style = MaterialTheme.typography.bodySmall, maxLines = 1,
                    overflow = TextOverflow.Ellipsis, color = Color(0xFF30251F))
                Text("Available", style = MaterialTheme.typography.titleSmall, color = Color(0xFF205C2B))
            }
            Text(if (editable) "Drag to arrange" else orders.firstOrNull()?.lines?.firstOrNull()?.itemName ?: "Tap to open",
                style = MaterialTheme.typography.labelSmall, maxLines = 1, overflow = TextOverflow.Ellipsis, color = Color(0xFF493B32))
        }
    }
}

@Composable
internal fun TableEditor(dao: PosDao, table: PosTableEntity?, onDismiss: () -> Unit) {
    var number by rememberSaveable(table?.id) { mutableStateOf(table?.number.orEmpty()) }
    var name by rememberSaveable(table?.id) { mutableStateOf(table?.name.orEmpty()) }
    var error by rememberSaveable { mutableStateOf<String?>(null) }
    var saving by remember { mutableStateOf(false) }
    var confirmRemove by rememberSaveable { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    fun perform(action: suspend () -> Unit) {
        saving = true
        error = null
        scope.launch {
            try {
                action()
            } catch (e: CancellationException) {
                throw e
            } catch (e: IllegalArgumentException) {
                error = e.message
            } catch (e: IllegalStateException) {
                error = e.message ?: "Could not update the table."
            } catch (e: Exception) {
                error = "Could not update the table. Please try again."
            } finally {
                saving = false
            }
        }
    }
    AlertDialog(
        onDismissRequest = { if (!saving) onDismiss() },
        title = { Text(if (table == null) "Add table" else "Manage table") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedTextField(value = number, onValueChange = { number = it; error = null },
                    label = { Text("Table number") }, singleLine = true)
                OutlinedTextField(value = name, onValueChange = { name = it },
                    label = { Text("Name (optional)") }, singleLine = true)
                if (table != null) {
                    Text("A table is occupied while it has an unpaid order.", style = MaterialTheme.typography.bodySmall)
                    TextButton(enabled = !saving, onClick = { confirmRemove = true; error = null }) { Text("Remove table") }
                }
                error?.let { Text(it, color = MaterialTheme.colorScheme.error) }
            }
        },
        confirmButton = {
            Button(enabled = !saving, onClick = {
                perform {
                    if (table == null) dao.createTable(number, name) else dao.updateTable(table.id, number, name)
                    onDismiss()
                }
            }) { Text("Save") }
        },
        dismissButton = { TextButton(enabled = !saving, onClick = onDismiss) { Text("Close") } }
    )
    if (confirmRemove && table != null) {
        AlertDialog(onDismissRequest = { confirmRemove = false }, title = { Text("Remove table?") },
            text = { Text("Past orders will be kept. The table must have no unpaid orders.") },
            confirmButton = {
                TextButton(enabled = !saving, onClick = {
                    confirmRemove = false
                    perform { dao.archiveTable(table.id); onDismiss() }
                }) { Text("Remove") }
            },
            dismissButton = { TextButton(onClick = { confirmRemove = false }) { Text("Cancel") } })
    }
}
