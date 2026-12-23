package com.nasipadang.pos.ui

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.unit.dp
import com.nasipadang.pos.data.decodeMenuPhoto
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

@Composable
fun MenuPhoto(photo: String?, modifier: Modifier = Modifier.size(64.dp)) {
    val image by produceState<ImageBitmap?>(null, photo) {
        value = withContext(Dispatchers.Default) { decodeMenuPhoto(photo)?.asImageBitmap() }
    }
    Box(modifier.clip(RoundedCornerShape(12.dp)).background(MaterialTheme.colorScheme.secondaryContainer),
        contentAlignment = Alignment.Center) {
        if (image != null) Image(image!!, contentDescription = null, modifier = Modifier.matchParentSize(), contentScale = ContentScale.Crop)
        else Text("🍽", style = MaterialTheme.typography.titleLarge)
    }
}
