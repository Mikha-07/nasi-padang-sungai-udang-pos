package com.nasipadang.pos.ui.assistant

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.nasipadang.pos.data.PosDao
import com.nasipadang.pos.data.answerSalesQuestion

@Composable
fun AssistantScreen(dao: PosDao, modifier: Modifier = Modifier) {
    val records by remember(dao) { dao.observeHistory() }.collectAsState(initial = emptyList())
    val menu by remember(dao) { dao.observeFoodItems() }.collectAsState(initial = emptyList())
    var question by rememberSaveable { mutableStateOf("") }
    var submitted by rememberSaveable { mutableStateOf("") }
    val answer = remember(submitted, records, menu) {
        if (submitted.isBlank()) "" else answerSalesQuestion(submitted, records, menu)
    }
    Column(modifier, verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Text("Ask about recorded sales", style = MaterialTheme.typography.titleLarge)
        OutlinedTextField(value = question, onValueChange = { question = it }, modifier = Modifier.fillMaxWidth(),
            label = { Text("Your question") })
        Button(enabled = question.isNotBlank(), onClick = { submitted = question.trim() }) { Text("Ask") }
        if (answer.isNotEmpty()) {
            Card(Modifier.fillMaxWidth()) {
                Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(submitted, style = MaterialTheme.typography.titleMedium)
                    Text(answer)
                }
            }
        }
        Text("Try a question", style = MaterialTheme.typography.titleMedium)
        listOf("What is our top-selling lauk today?", "How much did we earn this week?",
            "Compare today with yesterday", "What is the average payment this month?").forEach { example ->
            TextButton(onClick = { question = example; submitted = example }) { Text(example) }
        }
    }
}
