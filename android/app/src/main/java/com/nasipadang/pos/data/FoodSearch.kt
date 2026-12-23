package com.nasipadang.pos.data

import java.text.Normalizer
import java.util.Locale

fun normalizeFoodSearch(value: String): String = Normalizer.normalize(value, Normalizer.Form.NFD)
    .replace(Regex("\\p{M}+"), "")
    .lowercase(Locale.ROOT)
    .replace(Regex("[^\\p{L}\\p{N}]+"), " ")
    .trim()

/** Lower scores appear first. Every search word must occur in the food or category name. */
fun foodSearchScore(name: String, category: String, query: String): Int? {
    val q = normalizeFoodSearch(query)
    if (q.isEmpty()) return 0
    val n = normalizeFoodSearch(name)
    val c = normalizeFoodSearch(category)
    if (!q.split(" ").all { it in n || it in c }) return null
    return when {
        n == q -> 0
        n.startsWith(q) -> 1
        q in n -> 2
        else -> 3
    }
}
