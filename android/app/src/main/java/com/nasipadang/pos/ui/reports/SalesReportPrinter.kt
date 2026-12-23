package com.nasipadang.pos.ui.reports

import android.content.Context
import android.graphics.Color
import android.graphics.Paint
import android.graphics.pdf.PdfDocument
import android.os.CancellationSignal
import android.os.ParcelFileDescriptor
import android.print.PageRange
import android.print.PrintAttributes
import android.print.PrintDocumentAdapter
import android.print.PrintDocumentInfo
import android.print.PrintManager
import android.print.pdf.PrintedPdfDocument
import android.text.TextPaint
import android.text.TextUtils
import com.nasipadang.pos.data.DateRange
import com.nasipadang.pos.data.SalesSummary
import com.nasipadang.pos.data.ReportBreakdown
import com.nasipadang.pos.data.formatRinggit

fun printSalesReport(context: Context, range: DateRange, summary: SalesSummary, breakdown: ReportBreakdown,
    includeExpenses: Boolean, showGraph: Boolean) {
    val manager = context.getSystemService(Context.PRINT_SERVICE) as PrintManager
    manager.print("J-POS sales ${range.start}",
        SalesReportPrinter(context, range, summary, breakdown, includeExpenses, showGraph), null)
}

private class SalesReportPrinter(
    private val context: Context,
    private val range: DateRange,
    private val summary: SalesSummary,
    private val breakdown: ReportBreakdown,
    private val includeExpenses: Boolean,
    private val showGraph: Boolean
) : PrintDocumentAdapter() {
    private val graphBars = mutableMapOf<Int, Float>()
    private val rows = buildList {
        add("Gross sales" to formatRinggit(summary.grossSen))
        add("Refunds" to formatRinggit(summary.refundSen))
        add("Net sales" to signedRinggit(summary.netSen))
        add("Payments" to summary.transactionCount.toString())
        add("Average payment" to formatRinggit(summary.averageSen))
        add("Net sales = gross sales less refunds" to "")
        add("" to "")
        add("Sales by order type (gross)" to "")
        breakdown.channels.forEach { add(it.label to formatRinggit(it.amountSen)) }
        add("" to "")
        add("Sales by payment method (gross)" to "")
        breakdown.paymentMethods.forEach { add(it.label to formatRinggit(it.amountSen)) }
        if (includeExpenses) {
            add("" to "")
            add("Money out" to formatRinggit(breakdown.expenseTotalSen))
            breakdown.expenses.forEach { add(it.label to formatRinggit(it.amountSen)) }
            add("Net sales less recorded expenses" to signedRinggit(summary.netSen - breakdown.expenseTotalSen))
        }
        if (showGraph) {
            add("" to "")
            add((if (range.endExclusive == range.start.plusDays(1)) "Gross sales by hour" else "Gross sales by day") to "")
            val max = breakdown.graph.maxOfOrNull { it.amountSen } ?: 0L
            if (max == 0L) add("No payments in this period" to "")
            else breakdown.graph.filter { it.amountSen > 0 }.forEach {
                graphBars[size] = it.amountSen.toFloat() / max
                add(it.label to formatRinggit(it.amountSen))
            }
        }
        add("" to "")
        add("Itemised sales before refunds" to "")
        summary.items.sortedByDescending { it.revenueSen }.forEach {
            add(it.name to "${it.quantity} portions · ${formatRinggit(it.revenueSen)}")
        }
        if (summary.items.isEmpty()) add("No itemised sales" to "")
    }
    private var attributes: PrintAttributes? = null
    private var rowsPerPage = 1
    private var pages = 1
    private val lineHeight = 22
    private val headerHeight = 78
    private val footerHeight = 24

    override fun onLayout(oldAttributes: PrintAttributes?, newAttributes: PrintAttributes,
        cancellationSignal: CancellationSignal, callback: LayoutResultCallback, extras: android.os.Bundle?) {
        if (cancellationSignal.isCanceled) { callback.onLayoutCancelled(); return }
        try {
            val document = PrintedPdfDocument(context, newAttributes)
            try {
                rowsPerPage = ((document.pageContentRect.height() - headerHeight - footerHeight) / lineHeight).coerceAtLeast(1)
                pages = (rows.size + rowsPerPage - 1) / rowsPerPage
            } finally { document.close() }
            attributes = newAttributes
            val info = PrintDocumentInfo.Builder("J-POS-sales.pdf")
                .setContentType(PrintDocumentInfo.CONTENT_TYPE_DOCUMENT).setPageCount(pages).build()
            callback.onLayoutFinished(info, oldAttributes != newAttributes)
        } catch (_: Exception) { callback.onLayoutFailed("Could not prepare the report.") }
    }

    override fun onWrite(pageRanges: Array<out PageRange>, destination: ParcelFileDescriptor,
        cancellationSignal: CancellationSignal, callback: WriteResultCallback) {
        val attrs = attributes ?: run { callback.onWriteFailed("Report is not ready."); return }
        var document: PrintedPdfDocument? = null
        try {
            document = PrintedPdfDocument(context, attrs)
            val paint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.rgb(23, 42, 58); textSize = 11f }
            val written = mutableListOf<PageRange>()
            for (index in 0 until pages) {
                if (cancellationSignal.isCanceled) { callback.onWriteCancelled(); return }
                if (pageRanges.none { index in it.start..it.end }) continue
                val page = document.startPage(index)
                val canvas = page.canvas
                val rect = page.info.contentRect
                val left = rect.left.toFloat()
                val top = rect.top.toFloat()
                val width = rect.width().toFloat()
                paint.isFakeBoldText = true
                paint.textSize = 17f
                canvas.drawText("J-POS · Nasi Padang Sungai Udang", left, top + 19, paint)
                paint.textSize = 13f
                canvas.drawText("Sales report", left, top + 39, paint)
                paint.isFakeBoldText = false
                paint.textSize = 10f
                canvas.drawText("${range.start} to ${range.endExclusive.minusDays(1)}", left, top + 55, paint)
                paint.color = Color.rgb(190, 205, 208)
                canvas.drawLine(left, top + 64, left + width, top + 64, paint)
                paint.color = Color.rgb(23, 42, 58)
                paint.textSize = 11f
                rows.drop(index * rowsPerPage).take(rowsPerPage).forEachIndexed { row, (label, value) ->
                    val y = top + headerHeight + row * lineHeight
                    val valueWidth = paint.measureText(value)
                    val available = (width - valueWidth - 12).coerceAtLeast(0f)
                    val shortLabel = TextUtils.ellipsize(label, paint, available, TextUtils.TruncateAt.END).toString()
                    canvas.drawText(shortLabel, left, y, paint)
                    canvas.drawText(value, left + width - valueWidth, y, paint)
                    graphBars[index * rowsPerPage + row]?.let { fraction ->
                        paint.color = Color.rgb(23, 106, 112)
                        canvas.drawRect(left, y + 3, left + width * fraction, y + 6, paint)
                        paint.color = Color.rgb(23, 42, 58)
                    }
                }
                paint.textSize = 9f
                canvas.drawText("Page ${index + 1} of $pages", left, rect.bottom - 4f, paint)
                document.finishPage(page)
                written.add(PageRange(index, index))
            }
            ParcelFileDescriptor.AutoCloseOutputStream(destination).use { document.writeTo(it) }
            callback.onWriteFinished(written.toTypedArray())
        } catch (_: Exception) { callback.onWriteFailed("Could not write the report.") }
        finally { document?.close(); runCatching { destination.close() } }
    }
}
