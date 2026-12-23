package com.nasipadang.pos.ui.exchange

import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import com.nasipadang.pos.data.CatalogBundle
import com.nasipadang.pos.data.PosDao
import com.nasipadang.pos.data.decodeCatalog
import com.nasipadang.pos.data.encodeSnapshot
import com.nasipadang.pos.sync.SyncSettings
import androidx.compose.runtime.LaunchedEffect
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext

@Composable
fun DataExchangeScreen(dao: PosDao, onClose: () -> Unit, modifier: Modifier = Modifier) {
    val context = LocalContext.current
    val resolver = context.contentResolver
    val prefs = remember(context) { SyncSettings.prefs(context) }
    var endpoint by rememberSaveable { mutableStateOf(prefs.getString("endpoint", "") ?: "") }
    var syncStatus by remember { mutableStateOf("") }
    var hasConflict by remember { mutableStateOf(false) }
    var resolution by remember { mutableStateOf<Boolean?>(null) }
    LaunchedEffect(prefs) {
        while (true) {
            syncStatus = prefs.getString("status", "Sync has not run yet.") ?: ""
            hasConflict = prefs.contains("conflictCatalog")
            delay(2000)
        }
    }
    val scope = rememberCoroutineScope()
    var message by rememberSaveable { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    var pending by remember { mutableStateOf<CatalogBundle?>(null) }
    val export = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/json")) { uri ->
        if (uri != null) {
            busy = true
            scope.launch {
                try {
                    val snapshot = dao.readSnapshot()
                    withContext(Dispatchers.IO) {
                        resolver.openOutputStream(uri)?.bufferedWriter()?.use { it.write(encodeSnapshot(snapshot)) }
                            ?: error("Could not open file.")
                    }
                    message = "Sales and menu snapshot exported."
                } catch (e: CancellationException) { throw e }
                catch (_: Exception) { message = "Could not export the snapshot." }
                finally { busy = false }
            }
        }
    }
    val import = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) {
            busy = true
            scope.launch {
                try {
                    pending = withContext(Dispatchers.IO) {
                        val text = resolver.openInputStream(uri)?.bufferedReader()?.use { it.readText() }
                            ?: error("Could not open file.")
                        decodeCatalog(text)
                    }
                    message = ""
                } catch (e: CancellationException) { throw e }
                catch (_: Exception) { message = "Could not read this catalog file." }
                finally { busy = false }
            }
        }
    }
    BackHandler(enabled = !busy, onBack = onClose)
    Column(modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Text("Exchange data with the computer", style = MaterialTheme.typography.titleLarge)
        Text("Export a snapshot to open in the dashboard. Import a catalog file to apply menu changes to this tablet.")
        Button(enabled = !busy, onClick = { export.launch("nasipadang-snapshot.json") }, modifier = Modifier.fillMaxWidth()) {
            Text("Export snapshot")
        }
        Button(enabled = !busy, onClick = { import.launch(arrayOf("application/json", "text/plain")) }, modifier = Modifier.fillMaxWidth()) {
            Text("Import catalog")
        }
        Text("Automatic sync", style = MaterialTheme.typography.titleLarge)
        Text("Enter the address of your running service to exchange sales and menu changes.")
        OutlinedTextField(value = endpoint, onValueChange = { endpoint = it }, label = { Text("Service address") },
            singleLine = true, modifier = Modifier.fillMaxWidth())
        Button(enabled = !busy && endpoint.isNotBlank(), onClick = {
            busy = true
            scope.launch {
                try { SyncSettings.configure(context, endpoint); message = "Sync scheduled." }
                catch (e: CancellationException) { throw e }
                catch (_: Exception) { message = "Enter a full HTTPS service address." }
                finally { busy = false }
            }
        }, modifier = Modifier.fillMaxWidth()) { Text("Save sync settings") }
        Button(enabled = !busy && !prefs.getString("endpoint", "").isNullOrBlank(), onClick = {
            SyncSettings.runNow(context); message = "Sync scheduled."
        }, modifier = Modifier.fillMaxWidth()) { Text("Sync now") }
        Text(syncStatus)
        if (hasConflict) {
            Text("Both menus changed. Choose which version to keep.")
            TextButton(enabled = !busy, onClick = { resolution = true }) { Text("Use service menu") }
            TextButton(enabled = !busy, onClick = { resolution = false }) { Text("Keep tablet menu") }
        }
        if (message.isNotEmpty()) Text(message)
        TextButton(enabled = !busy, onClick = onClose) { Text("Back to reports") }
    }
    resolution?.let { useService ->
        AlertDialog(onDismissRequest = { resolution = null }, title = { Text("Resolve menu conflict?") },
            text = { Text(if (useService) "This replaces the tablet menu with the service menu. Export a copy first if needed."
                else "The tablet menu will be sent on the next sync. Keep a copy of the service menu first if needed.") },
            confirmButton = { Button(onClick = {
                resolution = null
                busy = true
                scope.launch {
                    try { SyncSettings.resolve(context, useService); message = "Menu choice saved." }
                    catch (e: CancellationException) { throw e }
                    catch (_: Exception) { message = "Could not resolve the menu conflict." }
                    finally { busy = false }
                }
            }) { Text("Confirm") } },
            dismissButton = { TextButton(onClick = { resolution = null }) { Text("Cancel") } })
    }
    pending?.let { catalog ->
        AlertDialog(onDismissRequest = { if (!busy) pending = null }, title = { Text("Apply catalog?") },
            text = { Text("This updates ${catalog.categories.size} categories and ${catalog.foods.size} foods by ID. Existing sales remain unchanged.") },
            confirmButton = {
                Button(enabled = !busy, onClick = {
                    busy = true
                    scope.launch {
                        try {
                            dao.importCatalog(catalog)
                            message = "Catalog imported."
                            pending = null
                        } catch (e: CancellationException) { throw e }
                        catch (e: IllegalArgumentException) { message = e.message ?: "Invalid catalog."; pending = null }
                        catch (e: Exception) { message = "Could not apply the catalog."; pending = null }
                        finally { busy = false }
                    }
                }) { Text("Apply") }
            },
            dismissButton = { TextButton(enabled = !busy, onClick = { pending = null }) { Text("Cancel") } })
    }
}
