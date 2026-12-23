package com.nasipadang.pos.data

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.media.ExifInterface
import android.net.Uri
import android.util.Base64
import java.io.ByteArrayOutputStream

/** Stores a small, portable JPEG so menu photos remain available offline and in exports. */
fun readMenuPhoto(context: Context, uri: Uri): String {
    val resolver = context.contentResolver
    val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
    resolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, bounds) }
    require(bounds.outWidth > 0 && bounds.outHeight > 0) { "Choose a supported image." }
    var sample = 1
    while (maxOf(bounds.outWidth, bounds.outHeight) / sample > 1024) sample *= 2
    val bitmap = resolver.openInputStream(uri)?.use {
        BitmapFactory.decodeStream(it, null, BitmapFactory.Options().apply { inSampleSize = sample })
    } ?: error("Could not open image.")
    val orientation = try {
        resolver.openInputStream(uri)?.use { ExifInterface(it).getAttributeInt(ExifInterface.TAG_ORIENTATION, 1) } ?: 1
    } catch (_: Exception) { 1 }
    val matrix = Matrix()
    when (orientation) {
        2 -> matrix.setScale(-1f, 1f)
        3 -> matrix.setRotate(180f)
        4 -> matrix.setScale(1f, -1f)
        5 -> { matrix.setRotate(90f); matrix.postScale(-1f, 1f) }
        6 -> matrix.setRotate(90f)
        7 -> { matrix.setRotate(270f); matrix.postScale(-1f, 1f) }
        8 -> matrix.setRotate(270f)
    }
    val rotated = Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, matrix, true)
    val scale = minOf(1f, 512f / maxOf(rotated.width, rotated.height))
    val small = Bitmap.createScaledBitmap(rotated, maxOf(1, (rotated.width * scale).toInt()),
        maxOf(1, (rotated.height * scale).toInt()), true)
    val bytes = ByteArrayOutputStream()
    small.compress(Bitmap.CompressFormat.JPEG, 75, bytes)
    if (small !== rotated) small.recycle()
    if (rotated !== bitmap) rotated.recycle()
    bitmap.recycle()
    return Base64.encodeToString(bytes.toByteArray(), Base64.NO_WRAP).also {
        require(it.length <= 250000) { "Photo is too large." }
    }
}

fun decodeMenuPhoto(photo: String?): Bitmap? = try {
    if (photo == null || photo.length > 250000) null else {
        val bytes = Base64.decode(photo, Base64.DEFAULT)
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
    }
} catch (_: Exception) { null }
