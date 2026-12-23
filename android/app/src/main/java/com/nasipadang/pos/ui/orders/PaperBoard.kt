package com.nasipadang.pos.ui.orders

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.absoluteOffset
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.zIndex
import com.nasipadang.pos.data.BOARD_MARGIN_DP
import com.nasipadang.pos.data.BoardOrder
import com.nasipadang.pos.data.BoardPosition
import com.nasipadang.pos.data.PAPER_GAP_DP
import com.nasipadang.pos.data.PAPER_HEIGHT_DP
import com.nasipadang.pos.data.PAPER_WIDTH_DP
import com.nasipadang.pos.data.PosDao
import com.nasipadang.pos.data.PosTableEntity
import com.nasipadang.pos.data.formatRinggit
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import kotlin.math.roundToInt

@Composable
fun PaperBoard(
    orders: List<BoardOrder>,
    tables: List<PosTableEntity>,
    dao: PosDao,
    onOpen: (String) -> Unit,
    onError: (String) -> Unit,
    modifier: Modifier = Modifier
) {
    val horizontal = rememberScrollState()
    val vertical = rememberScrollState()
    var frontId by rememberSaveable { mutableStateOf<String?>(null) }
    var placementFailed by remember { mutableStateOf(false) }
    var attempt by remember { mutableStateOf(0) }
    BoxWithConstraints(modifier) {
        val columns = ((maxWidth.value - BOARD_MARGIN_DP) / (PAPER_WIDTH_DP + PAPER_GAP_DP)).toInt().coerceIn(1, 8)
        val ids = orders.map { it.order.id }
        LaunchedEffect(ids, columns, attempt) {
            if (orders.any { it.order.paperX == 0f && it.order.paperY == 0f }) {
                try {
                    dao.placeNewBoardOrders(columns)
                    placementFailed = false
                } catch (e: CancellationException) {
                    throw e
                } catch (e: Exception) {
                    placementFailed = true
                }
            }
        }
        val placed = orders.filter { it.order.paperX != 0f || it.order.paperY != 0f }
        val boardWidth = maxOf(maxWidth.value + 160f,
            (placed.maxOfOrNull { it.order.paperX } ?: 0f) + PAPER_WIDTH_DP + BOARD_MARGIN_DP + 160f)
        val boardHeight = maxOf(maxHeight.value + 160f,
            (placed.maxOfOrNull { it.order.paperY } ?: 0f) + PAPER_HEIGHT_DP + BOARD_MARGIN_DP + 160f)
        val shape = RoundedCornerShape(12.dp)
        Box(modifier = Modifier.fillMaxSize().background(
            Brush.verticalGradient(listOf(Color(0xFFDFC79E), Color(0xFFC8A878))), shape
        )) {
            Box(modifier = Modifier.fillMaxSize().horizontalScroll(horizontal).verticalScroll(vertical)) {
                Box(modifier = Modifier.size(boardWidth.dp, boardHeight.dp)) {
                    placed.forEach { entry ->
                        key(entry.order.id) {
                            PaperSlip(
                                entry = entry,
                                table = tables.find { it.id == entry.order.tableId },
                                maxX = boardWidth - PAPER_WIDTH_DP - BOARD_MARGIN_DP,
                                maxY = boardHeight - PAPER_HEIGHT_DP - BOARD_MARGIN_DP,
                                front = frontId == entry.order.id,
                                onFront = { frontId = entry.order.id },
                                onOpen = { frontId = entry.order.id; onOpen(entry.order.id) },
                                onSave = { position -> dao.saveBoardPosition(entry.order.id, position) },
                                onError = onError
                            )
                        }
                    }
                }
            }
            if (orders.isEmpty()) {
                Text("No unpaid orders", modifier = Modifier.align(Alignment.Center),
                    color = Color(0xFF493722), style = MaterialTheme.typography.titleMedium)
            }
            if (placementFailed) {
                TextButton(onClick = { attempt++ }, modifier = Modifier.align(Alignment.Center)) {
                    Text("Retry placing orders")
                }
            }
        }
    }
}

@Composable
private fun PaperSlip(
    entry: BoardOrder,
    table: PosTableEntity?,
    maxX: Float,
    maxY: Float,
    front: Boolean,
    onFront: () -> Unit,
    onOpen: () -> Unit,
    onSave: suspend (BoardPosition) -> Unit,
    onError: (String) -> Unit
) {
    val order = entry.order
    val density = LocalDensity.current.density
    val scope = rememberCoroutineScope()
    var position by remember(order.id) { mutableStateOf(BoardPosition(order.paperX, order.paperY)) }
    var dragging by remember { mutableStateOf(false) }
    var saving by remember { mutableStateOf(false) }
    LaunchedEffect(order.paperX, order.paperY) {
        if (!dragging && !saving) position = BoardPosition(order.paperX, order.paperY)
    }
    val angle = if (dragging) 0f else when ((order.id.hashCode() and Int.MAX_VALUE) % 3) {
        0 -> -0.9f
        1 -> 0.9f
        else -> 0f
    }
    val paperShape = RoundedCornerShape(3.dp)
    Box(
        modifier = Modifier
            .absoluteOffset { IntOffset((position.x * density).roundToInt(), (position.y * density).roundToInt()) }
            .size(PAPER_WIDTH_DP.dp, PAPER_HEIGHT_DP.dp)
            .zIndex(if (dragging) 3f else if (front) 2f else 1f)
            .graphicsLayer { rotationZ = angle; shadowElevation = 5.dp.toPx(); shape = paperShape }
            .background(Color(0xFFFFF8E8), paperShape)
            .semantics { contentDescription = "Order ${orderReference(order.id)}. Drag to move, tap for details." }
            .clickable(enabled = !saving, onClick = onOpen)
            .pointerInput(order.id, density, maxX, maxY, saving) {
                if (!saving) {
                    detectDragGestures(
                        onDragStart = { dragging = true; onFront() },
                        onDragCancel = {
                            dragging = false
                            position = BoardPosition(order.paperX, order.paperY)
                        },
                        onDragEnd = {
                            dragging = false
                            val dropped = position
                            saving = true
                            scope.launch {
                                try {
                                    onSave(dropped)
                                } catch (e: CancellationException) {
                                    throw e
                                } catch (e: Exception) {
                                    position = BoardPosition(order.paperX, order.paperY)
                                    onError("Could not save the slip position. Please try again.")
                                } finally {
                                    saving = false
                                }
                            }
                        },
                        onDrag = { change, amount ->
                            change.consume()
                            position = BoardPosition(
                                (position.x + amount.x / density).coerceIn(BOARD_MARGIN_DP, maxX),
                                (position.y + amount.y / density).coerceIn(BOARD_MARGIN_DP, maxY)
                            )
                        }
                    )
                }
            }
            .padding(14.dp)
    ) {
        Column(modifier = Modifier.fillMaxSize(), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text("Order ${orderReference(order.id)}", style = MaterialTheme.typography.titleMedium,
                maxLines = 1, color = Color(0xFF392D21))
            Text(table?.let { "Table ${it.number} · ${it.name}" } ?: order.channel.label,
                style = MaterialTheme.typography.bodyMedium, maxLines = 1, overflow = TextOverflow.Ellipsis,
                color = Color(0xFF584532))
            HorizontalDivider(color = Color(0xFFD8C5A1))
            if (entry.lines.isNotEmpty()) {
                entry.lines.take(5).forEach { line ->
                    Text("${line.quantity} × ${line.itemName}", style = MaterialTheme.typography.bodyMedium,
                        maxLines = 1, overflow = TextOverflow.Ellipsis, color = Color(0xFF392D21))
                }
                if (entry.lines.size > 5) {
                    Text("+ ${entry.lines.size - 5} more items", style = MaterialTheme.typography.bodySmall)
                }
            } else {
                Text(order.description ?: "Quick total", maxLines = 3, overflow = TextOverflow.Ellipsis,
                    style = MaterialTheme.typography.bodyMedium, color = Color(0xFF392D21))
            }
            if (entry.charges.isNotEmpty()) {
                Text("+ ${entry.charges.first().description}" +
                    if (entry.charges.size > 1) " (+${entry.charges.size - 1} more)" else "",
                    style = MaterialTheme.typography.bodySmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
            Spacer(modifier = Modifier.weight(1f))
            HorizontalDivider(color = Color(0xFFD8C5A1))
            Text(formatRinggit(order.totalSen), style = MaterialTheme.typography.titleLarge, color = Color(0xFF392D21))
        }
    }
}
