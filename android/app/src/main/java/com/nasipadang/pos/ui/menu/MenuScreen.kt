package com.nasipadang.pos.ui.menu

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.layout.size
import androidx.compose.ui.platform.LocalContext
import com.nasipadang.pos.data.readMenuPhoto
import com.nasipadang.pos.ui.MenuPhoto
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.FilterChip
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Close
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import com.nasipadang.pos.data.CategoryEntity
import com.nasipadang.pos.data.FoodItemEntity
import com.nasipadang.pos.data.PosDao
import com.nasipadang.pos.data.formatRinggit
import com.nasipadang.pos.data.parseRinggit
import com.nasipadang.pos.data.foodSearchScore
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch

@Composable
fun MenuScreen(dao: PosDao, modifier: Modifier = Modifier) {
    val categories by remember(dao) { dao.observeCategories() }.collectAsState(initial = emptyList())
    val foods by remember(dao) { dao.observeFoodItems() }.collectAsState(initial = emptyList())
    var selectedCategory by rememberSaveable { mutableStateOf<String?>(null) }
    var search by rememberSaveable { mutableStateOf("") }
    var showCategoryEditor by remember { mutableStateOf(false) }
    var categoryToEdit by remember { mutableStateOf<CategoryEntity?>(null) }
    var showFoodEditor by remember { mutableStateOf(false) }
    var foodToEdit by remember { mutableStateOf<FoodItemEntity?>(null) }
    val scope = rememberCoroutineScope()
    val messages = remember { SnackbarHostState() }
    val categoryNames = categories.associate { it.id to it.name }
    val visibleFoods = foods.filter {
        (selectedCategory == null || it.categoryId == selectedCategory) &&
            foodSearchScore(it.name, categoryNames[it.categoryId].orEmpty(), search) != null
    }

    Box(modifier) {
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Button(onClick = {
                    categoryToEdit = null
                    showCategoryEditor = true
                }) { Text("Add category") }
                Button(enabled = categories.isNotEmpty(), onClick = {
                    foodToEdit = null
                    showFoodEditor = true
                }) { Text("Add food") }
            }
            OutlinedTextField(value = search, onValueChange = {
                search = it
                if (it.isNotBlank()) selectedCategory = null
            }, modifier = Modifier.fillMaxWidth(), singleLine = true, label = { Text("Find menu item") },
                leadingIcon = { Icon(Icons.Default.Search, contentDescription = null) },
                trailingIcon = { if (search.isNotEmpty()) IconButton(onClick = { search = "" }) {
                    Icon(Icons.Default.Close, contentDescription = "Clear search")
                } })
            if (categories.isEmpty()) {
                Text("Add a category first, then add food items to it.")
            } else {
                Row(
                    modifier = Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    FilterChip(selected = selectedCategory == null, onClick = { selectedCategory = null }, label = { Text("All") })
                    categories.forEach { category ->
                        FilterChip(
                            selected = selectedCategory == category.id,
                            onClick = { selectedCategory = category.id },
                            label = { Text(category.name) }
                        )
                    }
                }
                categories.find { it.id == selectedCategory }?.let { category ->
                    TextButton(onClick = {
                        categoryToEdit = category
                        showCategoryEditor = true
                    }) { Text("Edit category") }
                }
            }
            if (visibleFoods.isEmpty() && categories.isNotEmpty()) {
                Text(if (search.isNotBlank()) "No matching food. Try another name." else "No food items here yet.")
            }
            LazyColumn(
                modifier = Modifier.weight(1f),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                items(visibleFoods, key = { it.id }) { food ->
                    Card(modifier = Modifier.fillMaxWidth()) {
                        Row(
                            modifier = Modifier.fillMaxWidth().padding(12.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(12.dp)
                        ) {
                            MenuPhoto(food.photoBase64, Modifier.size(72.dp))
                            Column(modifier = Modifier.weight(1f)) {
                                Text(food.name, style = MaterialTheme.typography.titleMedium)
                                Text("${categoryNames[food.categoryId].orEmpty()} · ${formatRinggit(food.priceSen)}")
                                Text(if (food.enabled) "Enabled" else "Disabled", style = MaterialTheme.typography.bodySmall)
                            }
                            TextButton(onClick = {
                                foodToEdit = food
                                showFoodEditor = true
                            }) { Text("Edit") }
                            Switch(checked = food.enabled, onCheckedChange = { enabled ->
                                scope.launch {
                                    try {
                                        dao.saveFood(food.copy(enabled = enabled), false)
                                    } catch (e: CancellationException) {
                                        throw e
                                    } catch (e: Exception) {
                                        messages.showSnackbar("Could not update availability. Please try again.")
                                    }
                                }
                            })
                        }
                    }
                }
            }
        }
        SnackbarHost(hostState = messages, modifier = Modifier.align(Alignment.BottomCenter))
    }

    if (showCategoryEditor) {
        CategoryEditor(dao, categoryToEdit, onDismiss = { showCategoryEditor = false })
    }
    if (showFoodEditor) {
        FoodEditor(dao, foodToEdit, categories, selectedCategory, onDismiss = { showFoodEditor = false })
    }
}

@Composable
private fun CategoryEditor(dao: PosDao, existing: CategoryEntity?, onDismiss: () -> Unit) {
    var name by rememberSaveable { mutableStateOf(existing?.name.orEmpty()) }
    var error by rememberSaveable { mutableStateOf<String?>(null) }
    var saving by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    AlertDialog(
        onDismissRequest = { if (!saving) onDismiss() },
        title = { Text(if (existing == null) "Add category" else "Edit category") },
        text = {
            OutlinedTextField(
                value = name, onValueChange = { name = it; error = null },
                label = { Text("Category name") }, singleLine = true,
                isError = error != null, supportingText = { error?.let { Text(it) } }
            )
        },
        confirmButton = {
            Button(enabled = !saving, onClick = {
                saving = true
                scope.launch {
                    try {
                        dao.saveCategory(existing?.copy(name = name) ?: CategoryEntity(name = name), existing == null)
                        onDismiss()
                    } catch (e: CancellationException) {
                        throw e
                    } catch (e: IllegalArgumentException) {
                        error = e.message
                    } catch (e: Exception) {
                        error = "Could not save category. Please try again."
                    } finally {
                        saving = false
                    }
                }
            }) { Text("Save") }
        },
        dismissButton = { TextButton(enabled = !saving, onClick = onDismiss) { Text("Cancel") } }
    )
}

@Composable
private fun FoodEditor(
    dao: PosDao,
    existing: FoodItemEntity?,
    categories: List<CategoryEntity>,
    selectedCategory: String?,
    onDismiss: () -> Unit
) {
    var name by rememberSaveable { mutableStateOf(existing?.name.orEmpty()) }
    var price by rememberSaveable {
        mutableStateOf(existing?.let { formatRinggit(it.priceSen).removePrefix("RM") }.orEmpty())
    }
    var categoryId by rememberSaveable {
        mutableStateOf(existing?.categoryId ?: selectedCategory ?: categories.firstOrNull()?.id)
    }
    var enabled by rememberSaveable { mutableStateOf(existing?.enabled ?: true) }
    var photo by remember { mutableStateOf(existing?.photoBase64) }
    var loadingPhoto by remember { mutableStateOf(false) }
    var error by rememberSaveable { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    val photoPicker = rememberLauncherForActivityResult(ActivityResultContracts.GetContent()) { uri ->
        if (uri != null) {
            loadingPhoto = true
            scope.launch {
                try { photo = withContext(Dispatchers.IO) { readMenuPhoto(context, uri) }; error = null }
                catch (e: CancellationException) { throw e }
                catch (_: Exception) { error = "Could not open this photo. Try another image." }
                finally { loadingPhoto = false }
            }
        }
    }
    var expanded by remember { mutableStateOf(false) }
    var saving by remember { mutableStateOf(false) }
    AlertDialog(
        onDismissRequest = { if (!saving) onDismiss() },
        title = { Text(if (existing == null) "Add food" else "Edit food") },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    MenuPhoto(photo, Modifier.size(72.dp))
                    Column {
                        OutlinedButton(enabled = !loadingPhoto, onClick = { photoPicker.launch("image/*") }) {
                            Text(if (photo == null) "Add photo" else "Change photo")
                        }
                        if (photo != null) TextButton(onClick = { photo = null }) { Text("Remove photo") }
                    }
                }
                OutlinedTextField(value = name, onValueChange = { name = it; error = null },
                    label = { Text("Food name") }, singleLine = true)
                Box {
                    OutlinedButton(onClick = { expanded = true }) {
                        Text(categories.find { it.id == categoryId }?.name ?: "Select category")
                    }
                    DropdownMenu(expanded = expanded, onDismissRequest = { expanded = false }) {
                        categories.forEach { category ->
                            DropdownMenuItem(text = { Text(category.name) }, onClick = {
                                categoryId = category.id
                                expanded = false
                                error = null
                            })
                        }
                    }
                }
                OutlinedTextField(value = price, onValueChange = { price = it; error = null },
                    label = { Text("Price (RM)") }, singleLine = true,
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal))
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Switch(checked = enabled, onCheckedChange = { enabled = it })
                    Text("Available")
                }
                error?.let { Text(it, color = MaterialTheme.colorScheme.error) }
            }
        },
        confirmButton = {
            Button(enabled = !saving && !loadingPhoto, onClick = {
                val sen = parseRinggit(price)
                val category = categoryId
                if (sen == null || category == null) {
                    error = "Select a category and enter a valid price, such as 6.50."
                } else {
                    saving = true
                    scope.launch {
                        try {
                            val food = existing?.copy(categoryId = category, name = name, priceSen = sen, enabled = enabled, photoBase64 = photo)
                                ?: FoodItemEntity(categoryId = category, name = name, priceSen = sen, enabled = enabled, photoBase64 = photo)
                            dao.saveFood(food, existing == null)
                            onDismiss()
                        } catch (e: CancellationException) {
                            throw e
                        } catch (e: IllegalArgumentException) {
                            error = e.message
                        } catch (e: Exception) {
                            error = "Could not save food. Please try again."
                        } finally {
                            saving = false
                        }
                    }
                }
            }) { Text("Save") }
        },
        dismissButton = { TextButton(enabled = !saving, onClick = onDismiss) { Text("Cancel") } }
    )
}
