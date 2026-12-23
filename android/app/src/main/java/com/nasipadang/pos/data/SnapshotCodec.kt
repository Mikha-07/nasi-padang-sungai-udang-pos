package com.nasipadang.pos.data

import org.json.JSONArray
import org.json.JSONObject

data class PosSnapshot(
    val categories: List<CategoryEntity>,
    val foods: List<FoodItemEntity>,
    val tables: List<PosTableEntity>,
    val orders: List<TransactionRecord>,
    val expenses: List<ExpenseEntity> = emptyList()
)

data class CatalogBundle(val categories: List<CategoryEntity>, val foods: List<FoodItemEntity>)

private fun <T> jsonArray(values: List<T>, encode: (T) -> JSONObject): JSONArray =
    JSONArray().also { array -> values.forEach { array.put(encode(it)) } }

private fun categoryJson(c: CategoryEntity) = JSONObject().put("id", c.id).put("name", c.name)
private fun foodJson(f: FoodItemEntity) = JSONObject().put("id", f.id).put("categoryId", f.categoryId)
    .put("name", f.name).put("priceSen", f.priceSen).put("enabled", f.enabled).put("photoBase64", f.photoBase64)

fun encodeSnapshot(snapshot: PosSnapshot): String = JSONObject()
    .put("format", "nasipadang-snapshot").put("version", 1).put("exportedAtMillis", System.currentTimeMillis())
    .put("categories", jsonArray(snapshot.categories, ::categoryJson))
    .put("foods", jsonArray(snapshot.foods, ::foodJson))
    .put("tables", jsonArray(snapshot.tables) { t ->
        JSONObject().put("id", t.id).put("number", t.number).put("name", t.name).put("occupied", t.occupied)
    })
    .put("orders", jsonArray(snapshot.orders) { r ->
        val o = r.order
        JSONObject().put("id", o.id).put("tableId", o.tableId ?: JSONObject.NULL)
            .put("kind", o.kind.name).put("status", o.status.name).put("channel", o.channel.name)
            .put("deliveryPartner", o.deliveryPartner?.name).put("deliveryOtherName", o.deliveryOtherName)
            .put("description", o.description ?: JSONObject.NULL).put("totalSen", o.totalSen)
            .put("createdAtMillis", o.createdAtMillis).put("statusReason", o.statusReason ?: JSONObject.NULL)
            .put("statusChangedAtMillis", o.statusChangedAtMillis ?: JSONObject.NULL)
            .put("payment", r.payment?.let { p ->
                JSONObject().put("amountSen", p.amountSen).put("method", p.method).put("paidAtMillis", p.paidAtMillis)
            } ?: JSONObject.NULL)
            .put("lines", jsonArray(r.lines) { l ->
                JSONObject().put("foodItemId", l.foodItemId).put("itemName", l.itemName)
                    .put("quantity", l.quantity).put("unitPriceSen", l.unitPriceSen)
            })
            .put("charges", jsonArray(r.charges) { c ->
                JSONObject().put("description", c.description).put("amountSen", c.amountSen)
            })
    }).put("expenses", jsonArray(snapshot.expenses) { e ->
        JSONObject().put("id", e.id).put("category", e.category.name).put("amountSen", e.amountSen)
            .put("date", e.date).put("note", e.note).put("voided", e.voided).put("updatedAtMillis", e.updatedAtMillis)
    }).toString()

fun decodeCatalog(text: String): CatalogBundle {
    val root = JSONObject(text)
    require(root.getString("format") == "nasipadang-catalog" && root.getInt("version") == 1) {
        "Choose a supported Nasi Padang catalog file."
    }
    val categories = root.getJSONArray("categories")
    val foods = root.getJSONArray("foods")
    require(categories.length() <= 10000 && foods.length() <= 100000) { "Catalog is too large." }
    fun id(value: String): String = value.also { require(it.isNotBlank() && it.length <= 80) { "Invalid catalog ID." } }
    val result = CatalogBundle(
        (0 until categories.length()).map { i ->
            val c = categories.getJSONObject(i)
            CategoryEntity(id(c.getString("id")), c.getString("name"))
        },
        (0 until foods.length()).map { i ->
            val f = foods.getJSONObject(i)
            FoodItemEntity(id(f.getString("id")), id(f.getString("categoryId")), f.getString("name"),
                f.getLong("priceSen"), f.getBoolean("enabled"),
                if (f.isNull("photoBase64")) null else f.getString("photoBase64").also {
                    require(it.length <= 250000) { "Photo is too large." }
                })
        }
    )
    require(result.categories.map { it.id }.distinct().size == result.categories.size &&
        result.foods.map { it.id }.distinct().size == result.foods.size) { "Duplicate catalog IDs." }
    return result
}

fun encodeCatalog(catalog: CatalogBundle): String = JSONObject()
    .put("format", "nasipadang-catalog").put("version", 1)
    .put("categories", jsonArray(catalog.categories.sortedBy { it.id }, ::categoryJson))
    .put("foods", jsonArray(catalog.foods.sortedBy { it.id }, ::foodJson)).toString()

fun PosSnapshot.catalog(): CatalogBundle = CatalogBundle(categories, foods)

fun decodeExpenses(array: JSONArray): List<ExpenseEntity> = (0 until array.length()).map { i ->
    val e = array.getJSONObject(i)
    val id = e.getString("id")
    val amount = e.getLong("amountSen")
    val date = e.getString("date")
    val note = e.optString("note", "")
    require(id.isNotBlank() && id.length <= 80 && amount in 1..MAX_ORDER_SEN && note.length <= 200)
    java.time.LocalDate.parse(date)
    ExpenseEntity(id, ExpenseCategory.valueOf(e.getString("category")), amount, date, note,
        e.optBoolean("voided", false), e.getLong("updatedAtMillis"))
}
