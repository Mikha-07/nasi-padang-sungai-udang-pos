package com.nasipadang.pos.data

import androidx.room.Embedded
import androidx.room.Relation

data class FoodPopularity(val foodItemId: String, val quantity: Long)

data class BoardOrder(
    @Embedded val order: OrderEntity,
    @Relation(parentColumn = "id", entityColumn = "orderId") val lines: List<OrderLineEntity>,
    @Relation(parentColumn = "id", entityColumn = "orderId") val charges: List<OrderChargeEntity>
)

data class TransactionRecord(
    @Embedded val order: OrderEntity,
    @Relation(parentColumn = "id", entityColumn = "orderId") val lines: List<OrderLineEntity>,
    @Relation(parentColumn = "id", entityColumn = "orderId") val charges: List<OrderChargeEntity>,
    @Relation(parentColumn = "id", entityColumn = "orderId") val payment: PaymentEntity?
)
