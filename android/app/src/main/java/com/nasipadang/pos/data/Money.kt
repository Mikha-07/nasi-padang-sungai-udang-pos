package com.nasipadang.pos.data

/** Converts a ringgit input to whole sen without floating-point rounding. */
fun parseRinggit(input: String): Long? {
    val value = input.trim()
    if (!Regex("""\d{1,6}(\.\d{1,2})?""").matches(value)) return null
    val parts = value.split('.')
    val ringgit = parts[0].toLong()
    val sen = parts.getOrNull(1)?.padEnd(2, '0')?.toLong() ?: 0L
    return (ringgit * 100 + sen).takeIf { it > 0 }
}

fun formatRinggit(sen: Long): String {
    require(sen >= 0)
    return "RM${sen / 100}.${(sen % 100).toString().padStart(2, '0')}"
}
