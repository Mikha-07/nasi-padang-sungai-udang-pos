package com.nasipadang.pos.data

import android.content.Context
import androidx.room.Dao
import androidx.room.Database
import androidx.room.Insert
import androidx.room.OnConflictStrategy
import androidx.room.Query
import androidx.room.Room
import androidx.room.RoomDatabase
import androidx.room.Transaction
import androidx.room.Update
import kotlinx.coroutines.flow.Flow
import java.time.LocalDate

@Dao
abstract class PosDao {
    @Query("SELECT * FROM categories ORDER BY name COLLATE NOCASE")
    abstract fun observeCategories(): Flow<List<CategoryEntity>>

    @Query("SELECT * FROM food_items ORDER BY name COLLATE NOCASE")
    abstract fun observeFoodItems(): Flow<List<FoodItemEntity>>

    @Query("SELECT * FROM pos_tables WHERE archived = 0 ORDER BY number COLLATE NOCASE")
    abstract fun observeTables(): Flow<List<PosTableEntity>>

    @Query("SELECT * FROM orders WHERE status = 'UNPAID' ORDER BY createdAtMillis")
    abstract fun observeUnpaidOrders(): Flow<List<OrderEntity>>

    @Transaction
    @Query("SELECT * FROM orders WHERE status != 'UNPAID' ORDER BY createdAtMillis DESC")
    abstract fun observeHistory(): Flow<List<TransactionRecord>>

    @Query("SELECT * FROM expenses ORDER BY date DESC, updatedAtMillis DESC")
    abstract fun observeExpenses(): Flow<List<ExpenseEntity>>

    @Query("SELECT * FROM expenses")
    protected abstract suspend fun allExpenses(): List<ExpenseEntity>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    protected abstract suspend fun putExpense(expense: ExpenseEntity)

    @Transaction
    open suspend fun saveExpense(category: ExpenseCategory, amountSen: Long, date: String, note: String) {
        require(amountSen in 1..MAX_ORDER_SEN) { "Enter a valid amount." }
        require(runCatching { LocalDate.parse(date) }.isSuccess) { "Use a valid date (YYYY-MM-DD)." }
        require(note.trim().length <= 200) { "Keep the note under 201 characters." }
        putExpense(ExpenseEntity(category = category, amountSen = amountSen, date = date, note = note.trim()))
    }

    @Query("UPDATE expenses SET voided = 1, updatedAtMillis = :time WHERE id = :id AND voided = 0")
    protected abstract suspend fun markExpenseVoided(id: String, time: Long): Int

    open suspend fun voidExpense(id: String) {
        check(markExpenseVoided(id, System.currentTimeMillis()) == 1) { "Expense is no longer active." }
    }

    @Transaction
    open suspend fun mergeExpenses(incoming: List<ExpenseEntity>) {
        val existing = allExpenses().associateBy { it.id }
        incoming.filter { it.updatedAtMillis > (existing[it.id]?.updatedAtMillis ?: Long.MIN_VALUE) }.forEach { putExpense(it) }
    }

    @Query("UPDATE orders SET status = :status, statusReason = :reason, statusChangedAtMillis = :time WHERE id = :id AND status = :previous")
    protected abstract suspend fun changeOrderStatus(id: String, previous: OrderStatus, status: OrderStatus, reason: String, time: Long): Int

    open suspend fun cancelOrder(id: String, reason: String) {
        val cleaned = reason.trim()
        require(cleaned.isNotEmpty() && cleaned.length <= 200) { "Enter a reason of up to 200 characters." }
        check(changeOrderStatus(id, OrderStatus.UNPAID, OrderStatus.CANCELLED, cleaned, System.currentTimeMillis()) == 1) {
            "Only unpaid orders can be cancelled."
        }
    }

    open suspend fun refundOrder(id: String, reason: String) {
        val cleaned = reason.trim()
        require(cleaned.isNotEmpty() && cleaned.length <= 200) { "Enter a reason of up to 200 characters." }
        check(changeOrderStatus(id, OrderStatus.PAID, OrderStatus.REFUNDED, cleaned, System.currentTimeMillis()) == 1) {
            "Only paid orders can be refunded."
        }
    }

    @Query("SELECT * FROM categories ORDER BY name")
    protected abstract suspend fun allCategories(): List<CategoryEntity>

    @Query("SELECT * FROM food_items ORDER BY name")
    protected abstract suspend fun allFoods(): List<FoodItemEntity>

    @Query("SELECT * FROM categories WHERE id = :id")
    protected abstract suspend fun findCategory(id: String): CategoryEntity?

    @Transaction
    @Query("SELECT * FROM orders ORDER BY createdAtMillis")
    protected abstract suspend fun allOrderRecords(): List<TransactionRecord>

    @Transaction
    open suspend fun readSnapshot(): PosSnapshot {
        val orders = allOrderRecords()
        val occupied = orders.filter { it.order.status == OrderStatus.UNPAID }.mapNotNull { it.order.tableId }.toSet()
        return PosSnapshot(allCategories(), allFoods(), activeTables().map { it.copy(occupied = it.id in occupied) }, orders, allExpenses())
    }

    @Query("DELETE FROM food_items")
    protected abstract suspend fun clearFoods()

    @Query("DELETE FROM categories")
    protected abstract suspend fun clearCategories()

    @Transaction
    open suspend fun replaceCatalog(catalog: CatalogBundle) {
        clearFoods()
        clearCategories()
        importCatalog(catalog)
    }

    @Transaction
    open suspend fun importCatalog(catalog: CatalogBundle) {
        for (category in catalog.categories) saveCategory(category, findCategory(category.id) == null)
        for (food in catalog.foods) saveFood(food, findFood(food.id) == null)
    }

    @Transaction
    @Query("SELECT * FROM orders WHERE status = 'UNPAID' ORDER BY createdAtMillis, id")
    abstract fun observeBoardOrders(): Flow<List<BoardOrder>>

    @Query("""
        SELECT l.foodItemId AS foodItemId, SUM(l.quantity) AS quantity
        FROM order_lines l INNER JOIN orders o ON o.id = l.orderId
        WHERE o.status IN ('PAID', 'UNPAID')
        GROUP BY l.foodItemId ORDER BY quantity DESC LIMIT 12
    """)
    abstract fun observeFoodPopularity(): Flow<List<FoodPopularity>>

    @Query("SELECT * FROM orders WHERE status = 'UNPAID' ORDER BY createdAtMillis, id")
    protected abstract suspend fun unpaidOrders(): List<OrderEntity>

    @Query("UPDATE orders SET paperX = :x, paperY = :y WHERE id = :id AND status = 'UNPAID'")
    protected abstract suspend fun updatePosition(id: String, x: Float, y: Float): Int

    @Query("UPDATE orders SET tableId = :tableId, channel = :channel, deliveryPartner = :partner, deliveryOtherName = :other WHERE id = :id AND status = 'UNPAID'")
    protected abstract suspend fun updateOrderTable(id: String, tableId: String?, channel: OrderChannel, partner: DeliveryPartner?, other: String?): Int

    @Query("SELECT COUNT(*) FROM pos_tables WHERE number = :number COLLATE NOCASE AND archived = 0 AND id != :excludedId")
    protected abstract suspend fun tableNumberCount(number: String, excludedId: String): Int

    @Insert
    protected abstract suspend fun insertTable(table: PosTableEntity)

    @Transaction
    open suspend fun placeNewBoardOrders(columns: Int) {
        require(columns > 0)
        val orders = unpaidOrders()
        val occupied = orders.filter { it.paperX != 0f || it.paperY != 0f }
            .map { BoardPosition(it.paperX, it.paperY) }.toMutableList()
        for (order in orders.filter { it.paperX == 0f && it.paperY == 0f }) {
            val position = findInitialPosition(occupied, columns)
            check(updatePosition(order.id, position.x, position.y) == 1)
            occupied.add(position)
        }
    }

    open suspend fun saveBoardPosition(id: String, position: BoardPosition) {
        require(position.x.isFinite() && position.y.isFinite() &&
            position.x >= BOARD_MARGIN_DP && position.y >= BOARD_MARGIN_DP)
        check(updatePosition(id, position.x, position.y) == 1) { "This order is no longer on the board." }
    }

    @Transaction
    open suspend fun moveOrderToTable(id: String, tableId: String?,
        channel: OrderChannel = if (tableId == null) OrderChannel.TAKEAWAY else OrderChannel.DINE_IN,
        partner: DeliveryPartner? = null, other: String? = null) {
        checkTable(tableId)
        checkChannel(tableId, channel)
        val name = checkPartner(channel, partner, other)
        check(updateOrderTable(id, tableId, channel, if (channel == OrderChannel.DELIVERY) partner else null, name) == 1) { "This order is no longer open." }
    }

    @Transaction
    open suspend fun createTable(number: String, name: String): String {
        val cleanNumber = number.trim()
        val cleanName = name.trim().ifEmpty { "Table $cleanNumber" }
        require(cleanNumber.isNotEmpty() && cleanNumber.length <= 20) { "Enter a table number of up to 20 characters." }
        require(cleanName.length <= 80) { "Enter a table name of up to 80 characters." }
        require(tableNumberCount(cleanNumber, "") == 0) { "This table number already exists." }
        val table = PosTableEntity(number = cleanNumber, name = cleanName)
        insertTable(table)
        return table.id
    }

    @Query("SELECT * FROM pos_tables WHERE archived = 0 ORDER BY number COLLATE NOCASE")
    protected abstract suspend fun activeTables(): List<PosTableEntity>

    @Query("SELECT * FROM pos_tables WHERE id = :id AND archived = 0")
    protected abstract suspend fun findActiveTable(id: String): PosTableEntity?

    @Query("UPDATE pos_tables SET number = :number, name = :name WHERE id = :id AND archived = 0")
    protected abstract suspend fun updateTableInfo(id: String, number: String, name: String): Int

    @Query("UPDATE pos_tables SET positionX = :x, positionY = :y WHERE id = :id AND archived = 0")
    protected abstract suspend fun updateTablePosition(id: String, x: Float, y: Float): Int

    @Query("SELECT COUNT(*) FROM orders WHERE tableId = :id AND status = 'UNPAID'")
    protected abstract suspend fun activeOrdersForTable(id: String): Int

    @Query("UPDATE pos_tables SET archived = 1 WHERE id = :id AND archived = 0")
    protected abstract suspend fun archiveTableRecord(id: String): Int

    @Transaction
    open suspend fun updateTable(id: String, number: String, name: String) {
        val cleanNumber = number.trim()
        val cleanName = name.trim().ifEmpty { "Table $cleanNumber" }
        require(cleanNumber.isNotEmpty() && cleanNumber.length <= 20) { "Enter a table number of up to 20 characters." }
        require(cleanName.length <= 80) { "Enter a table name of up to 80 characters." }
        require(tableNumberCount(cleanNumber, id) == 0) { "This table number already exists." }
        check(updateTableInfo(id, cleanNumber, cleanName) == 1) { "Table no longer exists." }
    }

    open suspend fun saveTablePosition(id: String, position: BoardPosition) {
        require(position.x.isFinite() && position.y.isFinite() &&
            position.x >= TABLE_MARGIN_DP && position.y >= TABLE_MARGIN_DP)
        check(updateTablePosition(id, position.x, position.y) == 1) { "Table no longer exists." }
    }

    @Transaction
    open suspend fun placeNewTables(columns: Int) {
        require(columns > 0)
        val tables = activeTables()
        val occupied = tables.filter { it.positionX != 0f || it.positionY != 0f }
            .map { BoardPosition(it.positionX, it.positionY) }.toMutableList()
        for (table in tables.filter { it.positionX == 0f && it.positionY == 0f }) {
            val position = findTablePosition(occupied, columns)
            check(updateTablePosition(table.id, position.x, position.y) == 1)
            occupied.add(position)
        }
    }

    @Transaction
    open suspend fun archiveTable(id: String) {
        val table = findActiveTable(id) ?: throw IllegalStateException("Table no longer exists.")
        require(activeOrdersForTable(id) == 0) { "This table has unpaid orders. Move or pay them first." }
        check(archiveTableRecord(id) == 1) { "Table no longer exists." }
    }

    @Query("SELECT * FROM order_lines WHERE orderId = :orderId ORDER BY rowid")
    abstract fun observeOrderLines(orderId: String): Flow<List<OrderLineEntity>>

    @Query("SELECT * FROM order_charges WHERE orderId = :orderId ORDER BY rowid")
    abstract fun observeOrderCharges(orderId: String): Flow<List<OrderChargeEntity>>

    @Query("SELECT * FROM orders WHERE id = :id")
    abstract fun observeOrder(id: String): Flow<OrderEntity?>

    @Query("SELECT * FROM payments WHERE orderId = :orderId")
    abstract suspend fun paymentForOrder(orderId: String): PaymentEntity?

    @Query("SELECT * FROM food_items WHERE id = :id")
    protected abstract suspend fun findFood(id: String): FoodItemEntity?

    @Query("SELECT * FROM orders WHERE id = :id")
    protected abstract suspend fun findOrder(id: String): OrderEntity?

    @Query("SELECT COUNT(*) FROM pos_tables WHERE id = :id AND archived = 0")
    protected abstract suspend fun tableExists(id: String): Int

    @Insert
    protected abstract suspend fun insertOrder(order: OrderEntity)

    @Insert
    protected abstract suspend fun insertLines(lines: List<OrderLineEntity>)

    @Insert
    protected abstract suspend fun insertCharges(charges: List<OrderChargeEntity>)

    @Insert
    protected abstract suspend fun insertPayment(payment: PaymentEntity)

    @Query("UPDATE orders SET status = 'PAID' WHERE id = :id AND status = 'UNPAID'")
    protected abstract suspend fun markPaid(id: String): Int

    private suspend fun checkTable(tableId: String?) {
        require(tableId == null || tableExists(tableId) == 1) { "Select an existing table." }
    }

    private fun checkChannel(tableId: String?, channel: OrderChannel) {
        require((channel == OrderChannel.DINE_IN) == (tableId != null)) { "Select a table for dine-in orders." }
    }

    private fun checkPartner(channel: OrderChannel, partner: DeliveryPartner?, other: String?): String? {
        if (channel != OrderChannel.DELIVERY) return null
        require(partner != null) { "Choose a delivery platform." }
        val name = other?.trim()?.takeIf { it.isNotEmpty() }
        require(partner != DeliveryPartner.OTHER || name != null && name.length <= 80) { "Enter the delivery platform name." }
        return if (partner == DeliveryPartner.OTHER) name else null
    }

    @Transaction
    open suspend fun createItemisedOrder(lines: List<DraftLine>, charges: List<DraftCharge>, tableId: String? = null,
        channel: OrderChannel = if (tableId == null) OrderChannel.TAKEAWAY else OrderChannel.DINE_IN,
        partner: DeliveryPartner? = null, other: String? = null): String {
        checkTable(tableId)
        checkChannel(tableId, channel)
        val partnerName = checkPartner(channel, partner, other)
        require(lines.isNotEmpty() && lines.map { it.foodItemId }.distinct().size == lines.size) {
            "Select at least one food item."
        }
        val foods = lines.map { line ->
            val food = findFood(line.foodItemId)
            require(food != null && food.enabled) { "A selected food is no longer available." }
            food to line.quantity
        }
        val cleanedCharges = charges.map {
            val description = it.description.trim()
            require(description.isNotEmpty() && description.length <= 80) { "Enter a charge name of up to 80 characters." }
            it.copy(description = description)
        }
        val total = calculateTotal(foods.map { PricedQuantity(it.first.priceSen, it.second) }, cleanedCharges.map { it.amountSen })
            ?: throw IllegalArgumentException("Check quantities, charges and the order total.")
        val order = OrderEntity(tableId = tableId, kind = OrderKind.ITEMISED, totalSen = total, channel = channel,
            deliveryPartner = partner.takeIf { channel == OrderChannel.DELIVERY }, deliveryOtherName = partnerName)
        insertOrder(order)
        insertLines(foods.map { (food, quantity) ->
            OrderLineEntity(orderId = order.id, foodItemId = food.id, itemName = food.name,
                quantity = quantity, unitPriceSen = food.priceSen)
        })
        if (cleanedCharges.isNotEmpty()) insertCharges(cleanedCharges.map {
            OrderChargeEntity(orderId = order.id, description = it.description, amountSen = it.amountSen)
        })
        return order.id
    }

    @Transaction
    open suspend fun createQuickOrder(totalSen: Long, description: String?, tableId: String? = null,
        channel: OrderChannel = if (tableId == null) OrderChannel.TAKEAWAY else OrderChannel.DINE_IN,
        partner: DeliveryPartner? = null, other: String? = null): String {
        checkTable(tableId)
        checkChannel(tableId, channel)
        val partnerName = checkPartner(channel, partner, other)
        require(totalSen in 1..MAX_ORDER_SEN) { "Enter a valid total." }
        val cleaned = description?.trim()?.takeIf { it.isNotEmpty() }
        require(cleaned == null || cleaned.length <= 200) { "Keep the description under 201 characters." }
        val order = OrderEntity(tableId = tableId, kind = OrderKind.QUICK_TOTAL, description = cleaned, totalSen = totalSen, channel = channel,
            deliveryPartner = partner.takeIf { channel == OrderChannel.DELIVERY }, deliveryOtherName = partnerName)
        insertOrder(order)
        return order.id
    }

    @Transaction
    open suspend fun recordPayment(orderId: String, method: PaymentMethod) {
        val order = findOrder(orderId) ?: throw IllegalStateException("Order no longer exists.")
        check(order.status == OrderStatus.UNPAID) { "This order is no longer unpaid." }
        check(markPaid(orderId) == 1) { "This order is no longer unpaid." }
        insertPayment(PaymentEntity(orderId = orderId, amountSen = order.totalSen, method = method.name))
    }

    @Query("SELECT COUNT(*) FROM categories WHERE name = :name COLLATE NOCASE AND id != :id")
    protected abstract suspend fun categoryNameCount(name: String, id: String): Int

    @Query("SELECT COUNT(*) FROM categories WHERE id = :id")
    protected abstract suspend fun categoryExists(id: String): Int

    @Query("SELECT COUNT(*) FROM food_items WHERE categoryId = :categoryId AND name = :name COLLATE NOCASE AND id != :id")
    protected abstract suspend fun foodNameCount(categoryId: String, name: String, id: String): Int

    @Insert
    protected abstract suspend fun insertCategory(category: CategoryEntity)

    @Update
    protected abstract suspend fun updateCategory(category: CategoryEntity): Int

    @Insert
    protected abstract suspend fun insertFood(item: FoodItemEntity)

    @Update
    protected abstract suspend fun updateFood(item: FoodItemEntity): Int

    @Transaction
    open suspend fun saveCategory(category: CategoryEntity, isNew: Boolean) {
        val cleaned = category.copy(name = category.name.trim())
        require(cleaned.name.isNotEmpty() && cleaned.name.length <= 80) { "Enter a category name of up to 80 characters." }
        require(categoryNameCount(cleaned.name, cleaned.id) == 0) { "This category already exists." }
        if (isNew) insertCategory(cleaned)
        else check(updateCategory(cleaned) == 1) { "Category no longer exists." }
    }

    @Transaction
    open suspend fun saveFood(item: FoodItemEntity, isNew: Boolean) {
        val cleaned = item.copy(name = item.name.trim())
        require(cleaned.photoBase64 == null || cleaned.photoBase64.length <= 250000) { "Photo is too large." }
        require(cleaned.name.isNotEmpty() && cleaned.name.length <= 80) { "Enter a food name of up to 80 characters." }
        require(cleaned.priceSen in 1..99_999_999L) { "Enter a price between RM0.01 and RM999999.99." }
        require(categoryExists(cleaned.categoryId) == 1) { "Select an existing category." }
        require(foodNameCount(cleaned.categoryId, cleaned.name, cleaned.id) == 0) { "This food already exists in the category." }
        if (isNew) insertFood(cleaned)
        else check(updateFood(cleaned) == 1) { "Food item no longer exists." }
    }
}

@Database(
    entities = [CategoryEntity::class, FoodItemEntity::class, PosTableEntity::class,
        OrderEntity::class, OrderLineEntity::class, OrderChargeEntity::class, PaymentEntity::class, ExpenseEntity::class],
    version = 6,
    exportSchema = true
)
abstract class PosDatabase : RoomDatabase() {
    abstract fun posDao(): PosDao

    companion object {
        @Volatile private var instance: PosDatabase? = null

        fun get(context: Context): PosDatabase = instance ?: synchronized(this) {
            instance ?: Room.databaseBuilder(context.applicationContext, PosDatabase::class.java, "nasipadang.db")
                .addMigrations(MIGRATION_1_2, MIGRATION_2_3, MIGRATION_3_4, MIGRATION_4_5, MIGRATION_5_6).build().also { instance = it }
        }
    }
}
