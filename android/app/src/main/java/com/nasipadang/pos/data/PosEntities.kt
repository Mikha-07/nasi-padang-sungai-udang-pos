package com.nasipadang.pos.data

import androidx.room.ColumnInfo
import androidx.room.Entity
import androidx.room.ForeignKey
import androidx.room.Index
import androidx.room.PrimaryKey
import java.util.UUID

private fun newId(): String = UUID.randomUUID().toString()

enum class OrderKind { ITEMISED, QUICK_TOTAL }
enum class OrderStatus { UNPAID, PAID, CANCELLED, REFUNDED }
enum class OrderChannel(val label: String) {
    DINE_IN("Dine-in"), TAKEAWAY("Takeaway"), DELIVERY("Delivery")
}
enum class DeliveryPartner(val label: String) {
    GRABFOOD("GrabFood"), SHOPEEFOOD("ShopeeFood"), OTHER("Other")
}
enum class ExpenseCategory(val label: String) {
    STOCK("Stock / ingredients"), RENT("Rent"), WAGES("Staff wages"), UTILITIES("Utilities"), OTHER("Other")
}

@Entity(tableName = "categories")
data class CategoryEntity(
    @PrimaryKey val id: String = newId(),
    val name: String
)

@Entity(
    tableName = "food_items",
    foreignKeys = [ForeignKey(entity = CategoryEntity::class, parentColumns = ["id"], childColumns = ["categoryId"], onDelete = ForeignKey.RESTRICT)],
    indices = [Index("categoryId")]
)
data class FoodItemEntity(
    @PrimaryKey val id: String = newId(),
    val categoryId: String,
    val name: String,
    val priceSen: Long,
    val enabled: Boolean = true,
    val photoBase64: String? = null
)

@Entity(tableName = "pos_tables")
data class PosTableEntity(
    @PrimaryKey val id: String = newId(),
    val number: String,
    val name: String,
    val occupied: Boolean = false,
    val positionX: Float = 0f,
    val positionY: Float = 0f,
    @ColumnInfo(defaultValue = "0") val archived: Boolean = false
)

@Entity(
    tableName = "orders",
    foreignKeys = [ForeignKey(entity = PosTableEntity::class, parentColumns = ["id"], childColumns = ["tableId"], onDelete = ForeignKey.RESTRICT)],
    indices = [Index("tableId")]
)
data class OrderEntity(
    @PrimaryKey val id: String = newId(),
    val tableId: String?,
    val kind: OrderKind,
    val status: OrderStatus = OrderStatus.UNPAID,
    val description: String? = null,
    val totalSen: Long,
    val createdAtMillis: Long = System.currentTimeMillis(),
    val paperX: Float = 0f,
    val paperY: Float = 0f,
    val statusReason: String? = null,
    val statusChangedAtMillis: Long? = null,
    @ColumnInfo(defaultValue = "'TAKEAWAY'") val channel: OrderChannel = OrderChannel.TAKEAWAY,
    val deliveryPartner: DeliveryPartner? = null,
    val deliveryOtherName: String? = null
)

fun OrderEntity.saleLabel(): String = if (channel != OrderChannel.DELIVERY) channel.label else {
    val platform = if (deliveryPartner == DeliveryPartner.OTHER) deliveryOtherName else deliveryPartner?.label
    if (platform.isNullOrBlank()) "Delivery" else "Delivery · $platform"
}

@Entity(tableName = "expenses", indices = [Index("date")])
data class ExpenseEntity(
    @PrimaryKey val id: String = newId(),
    val category: ExpenseCategory,
    val amountSen: Long,
    val date: String,
    val note: String = "",
    val voided: Boolean = false,
    val updatedAtMillis: Long = System.currentTimeMillis()
)

// Keep the name and price as sold so later menu edits do not change history.
@Entity(
    tableName = "order_lines",
    foreignKeys = [ForeignKey(entity = OrderEntity::class, parentColumns = ["id"], childColumns = ["orderId"], onDelete = ForeignKey.RESTRICT)],
    indices = [Index("orderId")]
)
data class OrderLineEntity(
    @PrimaryKey val id: String = newId(),
    val orderId: String,
    val foodItemId: String,
    val itemName: String,
    val quantity: Int,
    val unitPriceSen: Long
)

@Entity(
    tableName = "order_charges",
    foreignKeys = [ForeignKey(entity = OrderEntity::class, parentColumns = ["id"], childColumns = ["orderId"], onDelete = ForeignKey.RESTRICT)],
    indices = [Index("orderId")]
)
data class OrderChargeEntity(
    @PrimaryKey val id: String = newId(),
    val orderId: String,
    val description: String,
    val amountSen: Long
)

@Entity(
    tableName = "payments",
    foreignKeys = [ForeignKey(entity = OrderEntity::class, parentColumns = ["id"], childColumns = ["orderId"], onDelete = ForeignKey.RESTRICT)],
    indices = [Index(value = ["orderId"], unique = true)]
)
data class PaymentEntity(
    @PrimaryKey val id: String = newId(),
    val orderId: String,
    val amountSen: Long,
    val method: String,
    val paidAtMillis: Long = System.currentTimeMillis()
)
