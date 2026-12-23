package com.nasipadang.pos.ui.theme

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color

private val RestaurantColors = lightColorScheme(
    primary = SpiceRed,
    onPrimary = Color.White,
    secondary = LeafGreen,
    secondaryContainer = Color(0xFFD8EFEC),
    primaryContainer = Color(0xFFFFE0CF),
    surfaceVariant = Color(0xFFF1E8DE),
    background = RiceCream,
    surface = RiceCream,
    onBackground = InkBrown,
    onSurface = InkBrown
)

@Composable
fun NasiPadangPOSTheme(content: @Composable () -> Unit) {
    MaterialTheme(colorScheme = RestaurantColors, typography = Typography, content = content)
}
