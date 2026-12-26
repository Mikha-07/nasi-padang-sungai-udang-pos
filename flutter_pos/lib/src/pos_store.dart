import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

typedef Json = Map<String, dynamic>;
const kinds = [
  'categories',
  'foods',
  'tables',
  'orders',
  'expenses',
  'cashMovements',
  'cashSessions',
  'reportingPeriods',
  'auditLog',
];
const channels = ['DINE_IN', 'TAKEAWAY', 'DELIVERY', 'EVENT'];
const partners = ['GRABFOOD', 'SHOPEEFOOD', 'OTHER'];
const expenseTypes = ['STOCK', 'RENT', 'WAGES', 'UTILITIES', 'OTHER'];
const cashInTypes = ['DEPOSIT', 'OTHER_CASH_IN'];
const cashOutTypes = [
  'STOCK',
  'RENT',
  'WAGES',
  'UTILITIES',
  'PURCHASE',
  'WITHDRAWAL',
  'OTHER',
];
const paymentTypes = ['CASH', 'CARD', 'DUITNOW_QR', 'OTHER'];
const labels = {
  'DINE_IN': 'Dine-in',
  'TAKEAWAY': 'Takeaway',
  'DELIVERY': 'Delivery',
  'EVENT': 'Event',
  'GRABFOOD': 'GrabFood',
  'SHOPEEFOOD': 'ShopeeFood',
  'OTHER': 'Other',
  'STOCK': 'Stock / ingredients',
  'RENT': 'Rent',
  'WAGES': 'Staff wages',
  'UTILITIES': 'Utilities',
  'PURCHASE': 'Purchases',
  'WITHDRAWAL': 'Cash withdrawal',
  'DEPOSIT': 'Additional cash deposited',
  'OTHER_CASH_IN': 'Other cash received',
  'CASH': 'Cash',
  'CARD': 'Card',
  'DUITNOW_QR': 'DuitNow QR',
  'UNPAID': 'Unpaid',
  'PAID': 'Paid',
  'CANCELLED': 'Cancelled',
  'REFUNDED': 'Refunded',
  'CASH_IN': 'Cash In',
  'CASH_OUT': 'Cash Out',
};
String label(String? key) => labels[key] ?? key ?? '';
String money(num amount) =>
    '${amount < 0 ? '-' : ''}RM${(amount.abs() / 100).toStringAsFixed(2)}';
int? parseMoney(String text) {
  final s = text.trim();
  if (!RegExp(r'^\d{1,6}(\.\d{1,2})?$').hasMatch(s)) return null;
  final parts = s.split('.');
  final value =
      int.parse(parts[0]) * 100 +
      (parts.length == 2 ? int.parse(parts[1].padRight(2, '0')) : 0);
  return value > 0 ? value : null;
}

String newId() => const Uuid().v4();
int nowMs() => DateTime.now().millisecondsSinceEpoch;
DateTime restaurantTime([int? ms]) => DateTime.fromMillisecondsSinceEpoch(
  ms ?? nowMs(),
  isUtc: true,
).add(const Duration(hours: 8));
String dayString(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
String today() => dayString(restaurantTime());
String ref(Json order) => (order['id'] as String)
    .substring(0, min(8, (order['id'] as String).length))
    .toUpperCase();
String orderPrefix(Json order) {
  if (order['channel'] == 'EVENT') return 'EVT';
  if (order['kind'] == 'QUICK_TOTAL') return 'QCK';
  if (order['channel'] == 'DINE_IN') return 'DIN';
  return 'TAK';
}
String orderNo(Json order) =>
    (order['orderNo'] as String?)?.isNotEmpty == true
        ? order['orderNo'] as String
        : ref(order);

/// Plain cash calculation shown on payment dialogs, slips and details.
String cashCalculation(Json order) {
  final payment = order['payment'];
  if (payment is! Map || payment['method'] != 'CASH') return '';
  final total = number(payment['amountSen'] ?? order['totalSen']);
  final received = number(payment['amountReceivedSen'] ?? total);
  final change = payment['changeSen'] != null
      ? number(payment['changeSen'])
      : received - total;
  return 'Cash received ${money(received)} − Total ${money(total)} = Change ${money(change)}';
}
bool isTableOccupied(Json table, List<Json> orders) {
  final flag = table['occupied'];
  if (flag is bool) return flag;
  return orders.any(
    (o) => o['tableId'] == table['id'] && o['status'] == 'UNPAID',
  );
}
String saleLabel(Json order) {
  if (order['channel'] != 'DELIVERY') {
    return label(
      order['channel'] as String? ??
          (order['tableId'] == null ? 'TAKEAWAY' : 'DINE_IN'),
    );
  }
  final partner = order['deliveryPartner'] == 'OTHER'
      ? order['deliveryOtherName']
      : label(order['deliveryPartner'] as String?);
  return partner == null || partner.toString().isEmpty
      ? 'Delivery'
      : 'Delivery · $partner';
}

List<Json> rows(dynamic value) => value is List
    ? value.map((e) => Map<String, dynamic>.from(e as Map)).toList()
    : <Json>[];
int number(dynamic value, [int fallback = 0]) =>
    value is num ? value.toInt() : fallback;

Future<Json?> _readRecord(DatabaseExecutor txn, String kind, String id) async {
  final found = await txn.query(
    'records',
    where: 'kind = ? AND id = ?',
    whereArgs: [kind, id],
    limit: 1,
  );
  return found.isEmpty
      ? null
      : Map<String, dynamic>.from(
          jsonDecode(found.single['payload'] as String) as Map,
        );
}

Future<void> _writeRecord(DatabaseExecutor txn, String kind, Json item) =>
    txn.insert('records', {
      'kind': kind,
      'id': item['id'],
      'payload': jsonEncode(item),
    }, conflictAlgorithm: ConflictAlgorithm.replace);

bool _validDate(String date) =>
    RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(date) &&
    dayString(DateTime.tryParse(date) ?? DateTime(0)) == date;

class PosStore extends ChangeNotifier {
  late Database _db;
  final Map<String, List<Json>> _data = {for (final k in kinds) k: []};
  final Map<String, String> _settings = {};
  List<Json> get(String kind) => List.unmodifiable(_data[kind] ?? []);
  String? setting(String key) => _settings[key];
  Future<void> open() async {
    // On web, sqflite_common_ffi_web treats the database path as a
    // browser-storage name; getDatabasesPath() is for native platforms.
    final databasePath = kIsWeb
        ? 'jpos_flutter.db'
        : p.join(await getDatabasesPath(), 'jpos_flutter.db');
    _db = await openDatabase(
      databasePath,
      version: 1,
      onCreate: (db, _) async {
        await db.execute(
          'CREATE TABLE records (kind TEXT NOT NULL, id TEXT NOT NULL, payload TEXT NOT NULL, PRIMARY KEY (kind,id))',
        );
        await db.execute(
          'CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
        );
      },
    );
    await _reload();
  }

  Future<void> _reload() async {
    final all = await _db.query('records');
    for (final k in kinds) {
      _data[k] = [];
    }
    for (final row in all) {
      final kind = row['kind'] as String;
      if (_data.containsKey(kind)) {
        _data[kind]!.add(
          Map<String, dynamic>.from(
            jsonDecode(row['payload'] as String) as Map,
          ),
        );
      }
    }
    _settings.clear();
    for (final row in await _db.query('settings')) {
      _settings[row['key'] as String] = row['value'] as String;
    }
    if (kIsWeb) {
      // On web, SQLite keeps an in-memory copy and saves it to the browser
      // storage in the background. Read the database bytes so the pending
      // browser save finishes before the screen shows success. This stops a
      // page refresh from losing the sale that was just recorded.
      try {
        await databaseFactory.readDatabaseBytes('jpos_flutter.db');
      } catch (_) {
        // Storage sync is best effort and must never block sales.
      }
    }
    notifyListeners();
  }

  Future<void> save(String kind, Json item) async {
    if (!kinds.contains(kind) || item['id'] is! String) {
      throw ArgumentError('Invalid record.');
    }
    await _db.insert('records', {
      'kind': kind,
      'id': item['id'],
      'payload': jsonEncode(item),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    await _reload();
  }

  Future<void> _audit(
    DatabaseExecutor txn,
    String action,
    String detail, {
    String actor = 'Staff',
  }) async {
    final id = newId();
    await _writeRecord(txn, 'auditLog', {
      'id': id,
      'action': action,
      'detail': detail,
      'actor': actor,
      'atMillis': nowMs(),
    });
  }

  Future<void> audit(String action, String detail, {String actor = 'Staff'}) async {
    await _audit(_db, action, detail, actor: actor);
    await _reload();
  }

  Future<void> _writeSetting(
    DatabaseExecutor txn,
    String key,
    String value,
  ) =>
      txn.insert('settings', {
        'key': key,
        'value': value,
      }, conflictAlgorithm: ConflictAlgorithm.replace);

  Future<void> _setTableOccupied(
    DatabaseExecutor txn,
    String tableId,
    bool occupied,
  ) async {
    final table = await _readRecord(txn, 'tables', tableId);
    if (table == null || table['archived'] == true) return;
    await _writeRecord(txn, 'tables', {
      ...table,
      'occupied': occupied,
      'updatedAtMillis': nowMs(),
    });
  }

  Future<void> patchOrder(
    String id,
    String expectedStatus,
    Json changes, {
    String actor = 'Staff',
  }) async {
    await _db.transaction((txn) async {
      final current = await _readRecord(txn, 'orders', id);
      if (current == null) throw StateError('Order no longer exists.');
      if (current['status'] != expectedStatus) {
        throw StateError('This order is no longer $expectedStatus.');
      }
      final updated = {
        ...current,
        ...changes,
        'id': id,
        'updatedAtMillis': nowMs(),
      };
      await _writeRecord(txn, 'orders', updated);
      if (changes['status'] != null && changes['status'] != current['status']) {
        await _audit(
          txn,
          'ORDER_${changes['status']}',
          'Order ${orderNo(current)} changed from ${label(current['status'] as String?)} to ${label(changes['status'] as String?)}.${changes['statusReason'] == null ? '' : ' Reason: ${changes['statusReason']}'}',
          actor: actor,
        );
      }
      if (changes.containsKey('tableId') || changes.containsKey('channel')) {
        final oldTable = current['tableId'] as String?;
        final newTable = updated['tableId'] as String?;
        if (updated['channel'] == 'DINE_IN' && newTable != null) {
          await _setTableOccupied(txn, newTable, true);
        }
        if (oldTable != null && oldTable != newTable) {
          final candidates = await txn.query(
            'records',
            where: 'kind = ? AND payload LIKE ?',
            whereArgs: ['orders', '%"tableId":"$oldTable"%'],
          );
          final hasUnpaid = candidates.any((row) {
            final o = jsonDecode(row['payload'] as String) as Map;
            return o['id'] != id &&
                o['tableId'] == oldTable &&
                o['status'] == 'UNPAID';
          });
          if (!hasUnpaid) await _setTableOccupied(txn, oldTable, false);
        }
      }
    });
    await _reload();
  }

  Future<void> recordPayment(
    String id,
    String method, {
    int? amountReceivedSen,
    String actor = 'Staff',
  }) async {
    if (!paymentTypes.contains(method)) {
      throw ArgumentError('Choose a payment method.');
    }
    await _db.transaction((txn) async {
      final order = await _readRecord(txn, 'orders', id);
      if (order == null) throw StateError('Order no longer exists.');
      if (order['status'] != 'UNPAID') {
        throw StateError('This order is no longer unpaid.');
      }
      final total = number(order['totalSen']);
      if (total < 1) throw StateError('The order total is not valid.');
      final int received;
      final int change;
      if (method == 'CASH') {
        if (amountReceivedSen == null || amountReceivedSen < total) {
          throw StateError(
            'Cash received must be at least ${money(total)}.',
          );
        }
        if (amountReceivedSen > 99999999) {
          throw StateError('The cash amount is too large.');
        }
        received = amountReceivedSen;
        change = received - total;
      } else {
        received = total;
        change = 0;
      }
      final now = nowMs();
      final updated = {
        ...order,
        'status': 'PAID',
        'statusChangedAtMillis': now,
        'updatedAtMillis': now,
        'payment': {
          'amountSen': total,
          'method': method,
          'paidAtMillis': now,
          'amountReceivedSen': received,
          'changeSen': change,
        },
      };
      await _writeRecord(txn, 'orders', updated);
      // Older tables had no occupancy flag. Paying must not free the table.
      if (order['tableId'] is String) {
        await _setTableOccupied(txn, order['tableId'] as String, true);
      }
      await _audit(
        txn,
        'PAYMENT',
        'Order ${orderNo(order)} paid by ${label(method)}: ${money(total)}${method == 'CASH' ? ', received ${money(received)}, change ${money(change)}' : ''}.',
        actor: actor,
      );
    });
    await _reload();
  }

  Future<void> createOrder(Json order, {String actor = 'Staff'}) async {
    await _db.transaction((txn) async {
      final kind = order['kind'];
      if (!['ITEMISED', 'QUICK_TOTAL'].contains(kind)) {
        throw ArgumentError('Check the order type.');
      }
      if (!channels.contains(order['channel'])) {
        throw ArgumentError('Check the order type.');
      }
      final total = number(order['totalSen']);
      if (total < 1 || total > 99999999) {
        throw ArgumentError('Check the order type and total.');
      }
      if (order['channel'] == 'DINE_IN') {
        final table = await _readRecord(
          txn,
          'tables',
          order['tableId'] as String? ?? '',
        );
        if (table == null || table['archived'] == true) {
          throw StateError('Select an active table.');
        }
      }
      if (order['channel'] == 'DINE_IN' && order['tableId'] == null) {
        throw ArgumentError('Select a table for a dine-in order.');
      }
      if (order['channel'] == 'DELIVERY' &&
          (!partners.contains(order['deliveryPartner']) ||
              (order['deliveryPartner'] == 'OTHER' &&
                  (order['deliveryOtherName'] as String? ?? '')
                      .trim()
                      .isEmpty))) {
        throw ArgumentError('Choose a delivery platform.');
      }
      final discount = number(order['discountSen']);
      if (discount < 0 || discount > 99999999) {
        throw ArgumentError('Check the discount.');
      }
      if (kind == 'QUICK_TOTAL' && discount != 0) {
        throw ArgumentError('Enter the final amount for a quick-total order.');
      }
      var linesTotal = 0;
      for (final line in rows(order['lines'])) {
        final food = await _readRecord(
          txn,
          'foods',
          line['foodItemId'] as String? ?? '',
        );
        if (food == null ||
            food['enabled'] == false ||
            food['priceSen'] != line['unitPriceSen']) {
          throw StateError(
            'A selected food changed. Review the order and try again.',
          );
        }
        final qty = number(line['quantity']);
        if (qty < 1 || qty > 999) throw ArgumentError('Check the quantity.');
        linesTotal += number(line['unitPriceSen']) * qty;
      }
      if (kind == 'ITEMISED') {
        if (rows(order['lines']).isEmpty) {
          throw ArgumentError('Select at least one food.');
        }
        var chargesTotal = 0;
        for (final charge in rows(order['charges'])) {
          final amount = number(charge['amountSen']);
          if (amount < 1 || amount > 99999999) {
            throw ArgumentError('Check the extra charge.');
          }
          chargesTotal += amount;
        }
        if (linesTotal + chargesTotal - discount != total) {
          throw ArgumentError('The order total does not match its items.');
        }
      }
      final now = nowMs();
      final day = dayString(restaurantTime(now)).replaceAll('-', '');
      final prefix = orderPrefix(order);
      final seqKey = 'orderSeq:$day:$prefix';
      final seqRow = await txn.query(
        'settings',
        where: 'key = ?',
        whereArgs: [seqKey],
        limit: 1,
      );
      var next =
          (seqRow.isEmpty
              ? 0
              : int.tryParse(seqRow.single['value'] as String) ?? 0) +
          1;
      final existing = await txn.query(
        'records',
        where: 'kind = ? AND payload LIKE ?',
        whereArgs: ['orders', '%"orderNo":"$prefix-$day-%'],
      );
      for (final row in existing) {
        final payload = jsonDecode(row['payload'] as String) as Map;
        final tail = (payload['orderNo']?.toString() ?? '').split('-').last;
        final n = int.tryParse(tail) ?? 0;
        if (n >= next) next = n + 1;
      }
      final orderNumber = '$prefix-$day-${next.toString().padLeft(3, '0')}';
      await _writeSetting(txn, seqKey, '$next');
      final saved = {
        ...order,
        'orderNo': orderNumber,
        'discountSen': discount,
        'createdAtMillis': number(order['createdAtMillis'], now),
        'updatedAtMillis': now,
      };
      await _writeRecord(txn, 'orders', saved);
      if (saved['channel'] == 'DINE_IN' && saved['tableId'] is String) {
        await _setTableOccupied(txn, saved['tableId'] as String, true);
      }
      await _audit(
        txn,
        'ORDER_CREATED',
        'Order $orderNumber created: ${saleLabel(saved)}, ${money(total)}.',
        actor: actor,
      );
    });
    await _reload();
  }

  Future<void> freeTable(String id, {String actor = 'Staff'}) async {
    await _db.transaction((txn) async {
      final table = await _readRecord(txn, 'tables', id);
      if (table == null || table['archived'] == true) {
        throw StateError('Table no longer exists.');
      }
      final orders = await txn.query(
        'records',
        where: 'kind = ? AND payload LIKE ?',
        whereArgs: ['orders', '%"tableId":"$id"%'],
      );
      final hasUnpaid = orders.any((row) {
        final o = jsonDecode(row['payload'] as String) as Map;
        return o['tableId'] == id && o['status'] == 'UNPAID';
      });
      if (hasUnpaid) {
        throw StateError(
          'This table has unpaid orders. Move or pay them first.',
        );
      }
      await _setTableOccupied(txn, id, false);
      await _audit(
        txn,
        'TABLE_FREED',
        'Table ${table['number']} marked as customer left.',
        actor: actor,
      );
    });
    await _reload();
  }

  Future<void> archiveTable(String id) async {
    await _db.transaction((txn) async {
      final orders = await txn.query(
        'records',
        where: 'kind = ?',
        whereArgs: ['orders'],
      );
      for (final row in orders) {
        final order = jsonDecode(row['payload'] as String) as Map;
        if (order['tableId'] == id && order['status'] == 'UNPAID') {
          throw StateError(
            'This table has unpaid orders. Move or pay them first.',
          );
        }
      }
      final table = await _readRecord(txn, 'tables', id);
      if (table == null) throw StateError('Table no longer exists.');
      await _writeRecord(txn, 'tables', {
        ...table,
        'archived': true,
        'updatedAtMillis': nowMs(),
      });
    });
    await _reload();
  }

  Future<void> setSetting(String key, String value) async {
    await _db.insert('settings', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    await _reload();
  }

  Future<void> setAdminPin(String pin, {String actor = 'Admin'}) async {
    if (!RegExp(r'^\d{4,8}$').hasMatch(pin)) {
      throw ArgumentError('Use a 4 to 8 digit PIN.');
    }
    final random = Random.secure();
    final salt = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    final hash = sha256.convert(utf8.encode('$salt:$pin')).toString();
    await _db.transaction((txn) async {
      await _writeSetting(txn, 'adminPinSalt', salt);
      await _writeSetting(txn, 'adminPinHash', hash);
      await _audit(txn, 'PIN_SET', 'Admin PIN was set.', actor: actor);
    });
    await _reload();
  }

  bool get hasAdminPin =>
      (_settings['adminPinHash'] ?? '').isNotEmpty &&
      (_settings['adminPinSalt'] ?? '').isNotEmpty;
  Future<bool> verifyAdminPin(String pin) async {
    if (!hasAdminPin) return true;
    final salt = _settings['adminPinSalt']!;
    final hash = _settings['adminPinHash']!;
    return sha256.convert(utf8.encode('$salt:$pin')).toString() == hash;
  }

  Future<void> clearAdminPin(String pin, {String actor = 'Admin'}) async {
    if (!await verifyAdminPin(pin)) throw StateError('The PIN is wrong.');
    await _db.transaction((txn) async {
      await txn.delete(
        'settings',
        where: 'key IN (?, ?)',
        whereArgs: ['adminPinSalt', 'adminPinHash'],
      );
      await _audit(
        txn,
        'PIN_REMOVED',
        'Admin PIN was removed.',
        actor: actor,
      );
    });
    await _reload();
  }

  Future<void> setOpeningCash(
    String date,
    int openingCashSen, {
    String actor = 'Staff',
  }) async {
    if (!_validDate(date)) throw ArgumentError('Use a valid date.');
    if (openingCashSen < 0 || openingCashSen > 99999999) {
      throw ArgumentError('Enter a valid opening cash amount.');
    }
    await _db.transaction((txn) async {
      final existing = await _readRecord(txn, 'cashSessions', date);
      final now = nowMs();
      final session = {
        ...?existing,
        'id': date,
        'date': date,
        'openingCashSen': openingCashSen,
        'openedAtMillis': existing?['openedAtMillis'] ?? now,
        'updatedAtMillis': now,
      };
      await _writeRecord(txn, 'cashSessions', session);
      await _audit(
        txn,
        'CASH_OPENING',
        'Opening cash for $date set to ${money(openingCashSen)}.',
        actor: actor,
      );
    });
    await _reload();
  }

  Future<void> saveCashCount(
    String date,
    int countedCashSen, {
    bool closeDay = false,
    String note = '',
    String actor = 'Staff',
  }) async {
    if (!_validDate(date)) throw ArgumentError('Use a valid date.');
    if (countedCashSen < 0 || countedCashSen > 99999999) {
      throw ArgumentError('Enter the counted cash amount.');
    }
    if (note.trim().length > 200) throw ArgumentError('Keep the note shorter.');
    await _db.transaction((txn) async {
      final existing = await _readRecord(txn, 'cashSessions', date);
      final now = nowMs();
      final session = {
        ...?existing,
        'id': date,
        'date': date,
        'openingCashSen': number(existing?['openingCashSen']),
        'countedCashSen': countedCashSen,
        'countedAtMillis': now,
        'countedNote': note.trim(),
        'closedAtMillis': closeDay
            ? (existing?['closedAtMillis'] ?? now)
            : existing?['closedAtMillis'],
        'openedAtMillis': existing?['openedAtMillis'] ?? now,
        'updatedAtMillis': now,
      };
      await _writeRecord(txn, 'cashSessions', session);
      await _audit(
        txn,
        closeDay ? 'CASH_CLOSED' : 'CASH_COUNT',
        'Counted cash for $date: ${money(countedCashSen)}${closeDay ? ' (day closed)' : ''}.',
        actor: actor,
      );
    });
    await _reload();
  }

  Future<void> saveCashMovement(Json movement, {String actor = 'Staff'}) async {
    final id = movement['id'] is String && (movement['id'] as String).isNotEmpty
        ? movement['id'] as String
        : newId();
    final direction = movement['direction'];
    final category = movement['category'];
    final amount = number(movement['amountSen']);
    final date = movement['date']?.toString() ?? '';
    final note = movement['note']?.toString().trim() ?? '';
    if (!['IN', 'OUT'].contains(direction)) {
      throw ArgumentError('Choose Cash In or Cash Out.');
    }
    final allowed = direction == 'IN' ? cashInTypes : cashOutTypes;
    if (!allowed.contains(category)) {
      throw ArgumentError('Choose a valid category.');
    }
    if (amount < 1 || amount > 99999999) {
      throw ArgumentError('Enter a valid amount.');
    }
    if (!_validDate(date)) throw ArgumentError('Use a valid date.');
    if (note.length > 200) throw ArgumentError('Keep the note under 201 characters.');
    await _db.transaction((txn) async {
      final existing = await _readRecord(txn, 'cashMovements', id);
      final now = nowMs();
      final saved = {
        ...?existing,
        'id': id,
        'direction': direction,
        'category': category,
        'amountSen': amount,
        'date': date,
        'note': note,
        'voided': existing?['voided'] ?? false,
        'createdAtMillis': existing?['createdAtMillis'] ?? now,
        'createdBy': existing?['createdBy'] ?? actor,
        'updatedAtMillis': now,
      };
      await _writeRecord(txn, 'cashMovements', saved);
      await _audit(
        txn,
        direction == 'IN' ? 'CASH_IN' : 'CASH_OUT',
        '${label(direction == 'IN' ? 'CASH_IN' : 'CASH_OUT')} ${money(amount)} recorded for $date (${label(category as String?)}).',
        actor: actor,
      );
    });
    await _reload();
  }

  Future<void> voidCashMovement(
    String id, {
    String actor = 'Staff',
  }) async {
    await _db.transaction((txn) async {
      final existing = await _readRecord(txn, 'cashMovements', id);
      if (existing == null) throw StateError('Entry no longer exists.');
      if (existing['voided'] == true) {
        throw StateError('This entry is already voided.');
      }
      await _writeRecord(txn, 'cashMovements', {
        ...existing,
        'voided': true,
        'updatedAtMillis': nowMs(),
      });
      await _audit(
        txn,
        'CASH_MOVEMENT_VOIDED',
        'Cash movement ${money(number(existing['amountSen']))} on ${existing['date']} was voided.',
        actor: actor,
      );
    });
    await _reload();
  }

  Future<void> resetSalesPeriod({
    required String operator,
    required int fromMillis,
  }) async {
    final name = operator.trim();
    if (name.isEmpty || name.length > 80) {
      throw ArgumentError('Enter who is performing the reset.');
    }
    await _db.transaction((txn) async {
      final now = nowMs();
      final orderRows = await txn.query(
        'records',
        where: 'kind = ?',
        whereArgs: ['orders'],
      );
      var total = 0, refunds = 0, orders = 0;
      for (final row in orderRows) {
        final o = jsonDecode(row['payload'] as String) as Map;
        final payment = o['payment'];
        if (payment is! Map) continue;
        if (!['PAID', 'REFUNDED'].contains(o['status'])) continue;
        final paidAt = number(payment['paidAtMillis']);
        if (paidAt >= fromMillis && paidAt < now) {
          total += number(payment['amountSen']);
          orders++;
        }
        if (o['status'] == 'REFUNDED') {
          final refundedAt = number(o['statusChangedAtMillis']);
          if (refundedAt >= fromMillis && refundedAt < now) {
            refunds += number(payment['amountSen']);
          }
        }
      }
      final id = newId();
      final record = {
        'id': id,
        'startedAtMillis': fromMillis,
        'endedAtMillis': now,
        'closedAtMillis': now,
        'closedBy': name,
        'orders': orders,
        'totalSen': total,
        'refundsSen': refunds,
        'netSen': total - refunds,
        'label':
            '${dayString(restaurantTime(fromMillis))} to ${dayString(restaurantTime(now))}',
      };
      await _writeRecord(txn, 'reportingPeriods', record);
      await _writeSetting(txn, 'periodStartMillis', '$now');
      await _audit(
        txn,
        'PERIOD_RESET',
        'Sales period archived ($orders orders, sales ${money(total)}, net ${money(total - refunds)}). New period started by $name. No records were deleted.',
        actor: name,
      );
    });
    await _reload();
  }

  Future<void> resetHistory({
    String? operator,
    String? name,
    String? actor,
    String? reason,
  }) async {
    final who = (operator ?? name ?? actor ?? 'Staff').trim();
    if (who.isEmpty || who.length > 80) {
      throw ArgumentError('Enter who is performing the reset.');
    }
    await _db.transaction((txn) async {
      for (final k in [
        'orders',
        'expenses',
        'cashMovements',
        'cashSessions',
        'reportingPeriods',
        'auditLog',
      ]) {
        await txn.delete('records', where: 'kind = ?', whereArgs: [k]);
      }
      final tables = await txn.query(
        'records',
        where: 'kind = ?',
        whereArgs: ['tables'],
      );
      for (final row in tables) {
        final table = Map<String, dynamic>.from(
          jsonDecode(row['payload'] as String) as Map,
        );
        table['occupied'] = false;
        table['updatedAtMillis'] = nowMs();
        await _writeRecord(txn, 'tables', table);
      }
      await txn.delete(
        'settings',
        where: "key LIKE 'orderSeq:%' OR key = 'periodStartMillis'",
      );
    });
    await _reload();
  }

  Future<void> resetSystemHistory({
    String? operator,
    String? name,
    String? actor,
    String? reason,
  }) =>
      resetHistory(
        operator: operator,
        name: name,
        actor: actor,
        reason: reason,
      );
  Future<void> clearHistory({
    String? operator,
    String? name,
    String? actor,
    String? reason,
  }) =>
      resetHistory(
        operator: operator,
        name: name,
        actor: actor,
        reason: reason,
      );
  Future<void> clearAllHistory({
    String? operator,
    String? name,
    String? actor,
    String? reason,
  }) =>
      resetHistory(
        operator: operator,
        name: name,
        actor: actor,
        reason: reason,
      );
  Future<void> resetAll({
    String? operator,
    String? name,
    String? actor,
    String? reason,
  }) =>
      resetHistory(
        operator: operator,
        name: name,
        actor: actor,
        reason: reason,
      );
  Future<void> resetAllHistory({
    String? operator,
    String? name,
    String? actor,
    String? reason,
  }) =>
      resetHistory(
        operator: operator,
        name: name,
        actor: actor,
        reason: reason,
      );
  Future<void> wipeHistory({
    String? operator,
    String? name,
    String? actor,
    String? reason,
  }) =>
      resetHistory(
        operator: operator,
        name: name,
        actor: actor,
        reason: reason,
      );
  Future<void> clearAll({
    String? operator,
    String? name,
    String? actor,
    String? reason,
  }) =>
      resetHistory(
        operator: operator,
        name: name,
        actor: actor,
        reason: reason,
      );
  Future<void> factoryReset({
    String? operator,
    String? name,
    String? actor,
    String? reason,
  }) =>
      resetHistory(
        operator: operator,
        name: name,
        actor: actor,
        reason: reason,
      );

  Json snapshot() => {
    'format': 'nasipadang-snapshot',
    'version': 1,
    'exportedAtMillis': nowMs(),
    for (final k in kinds) k: get(k),
  };
  Json catalog() => {
    'format': 'nasipadang-catalog',
    'version': 1,
    'categories': get('categories'),
    'foods': get('foods'),
  };
  String catalogHash([Json? source]) {
    final c = source ?? catalog();
    List<Json> sorted(String key) {
      final values = rows(c[key])
        ..sort((a, b) => (a['id'] as String).compareTo(b['id'] as String));
      return values
          .map(
            (e) => {
              for (final field
                  in (key == 'categories'
                      ? ['id', 'name']
                      : [
                          'id',
                          'categoryId',
                          'name',
                          'priceSen',
                          'enabled',
                          'photoBase64',
                        ]))
                field: e[field],
            },
          )
          .toList();
    }

    return jsonEncode([sorted('categories'), sorted('foods')]);
  }

  static void validateImport(Json data) {
    if (![
          'nasipadang-snapshot',
          'nasipadang-catalog',
        ].contains(data['format']) ||
        data['version'] != 1) {
      throw const FormatException('Choose a J-POS snapshot or catalog.');
    }
    final keys = data['format'] == 'nasipadang-catalog'
        ? ['categories', 'foods']
        : ['categories', 'foods', 'tables', 'orders'];
    for (final k in keys) {
      if (data[k] is! List) throw FormatException('Missing $k.');
    }
    for (final k in kinds) {
      if (data[k] == null && !keys.contains(k)) continue;
      if (data[k] != null && data[k] is! List) {
        throw FormatException('Invalid $k.');
      }
      final list = rows(data[k]);
      if (list.any((e) => e['id'] is! String || (e['id'] as String).isEmpty) ||
          list.map((e) => e['id']).toSet().length != list.length) {
        throw FormatException('Invalid $k IDs.');
      }
    }
    final cats = rows(data['categories']).map((c) => c['id']).toSet();
    for (final f in rows(data['foods'])) {
      if (!cats.contains(f['categoryId']) ||
          number(f['priceSen']) < 1 ||
          number(f['priceSen']) > 99999999) {
        throw const FormatException('Invalid food or category.');
      }
    }
    for (final o in rows(data['orders'])) {
      if (!['UNPAID', 'PAID', 'CANCELLED', 'REFUNDED'].contains(o['status']) ||
          number(o['totalSen']) <= 0 ||
          number(o['discountSen']) < 0) {
        throw const FormatException('Invalid order.');
      }
      final payment = o['payment'];
      if (payment is Map && payment['method'] == 'CASH') {
        final received = payment['amountReceivedSen'];
        if (received != null && number(received) < number(payment['amountSen'])) {
          throw const FormatException('Invalid cash payment.');
        }
      }
    }
    for (final e in rows(data['expenses'])) {
      if (!expenseTypes.contains(e['category']) ||
          number(e['amountSen']) <= 0 ||
          !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(e['date'].toString())) {
        throw const FormatException('Invalid expense.');
      }
    }
    for (final m in rows(data['cashMovements'])) {
      final inOk = m['direction'] == 'IN' && cashInTypes.contains(m['category']);
      final outOk =
          m['direction'] == 'OUT' && cashOutTypes.contains(m['category']);
      if ((!inOk && !outOk) ||
          number(m['amountSen']) <= 0 ||
          number(m['amountSen']) > 99999999 ||
          !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(m['date'].toString())) {
        throw const FormatException('Invalid cash movement.');
      }
    }
    for (final s in rows(data['cashSessions'])) {
      if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s['id'].toString()) ||
          number(s['openingCashSen']) < 0 ||
          number(s['openingCashSen']) > 99999999) {
        throw const FormatException('Invalid cash session.');
      }
    }
  }

  Future<void> mergeImport(Json incoming, {bool replaceCatalog = false}) async {
    validateImport(incoming);
    final keys = incoming['format'] == 'nasipadang-catalog'
        ? ['categories', 'foods']
        : kinds;
    const rank = {'UNPAID': 0, 'PAID': 1, 'CANCELLED': 1, 'REFUNDED': 2};
    await _db.transaction((txn) async {
      for (final k in keys) {
        if (replaceCatalog && (k == 'categories' || k == 'foods')) {
          await txn.delete('records', where: 'kind = ?', whereArgs: [k]);
        }
        final existing = {for (final e in get(k)) e['id']: e};
        for (final item in rows(incoming[k])) {
          final old = existing[item['id']];
          if (old != null &&
              k == 'orders' &&
              (rank[item['status']] ?? -1) < (rank[old['status']] ?? -1)) {
            continue;
          }
          if (old != null &&
              k == 'orders' &&
              item['status'] == old['status'] &&
              number(old['updatedAtMillis']) >
                  number(item['updatedAtMillis'])) {
            continue;
          }
          if (old != null &&
              k == 'tables' &&
              number(old['updatedAtMillis']) >
                  number(item['updatedAtMillis'])) {
            continue;
          }
          if (old != null &&
              k == 'expenses' &&
              number(item['updatedAtMillis']) <=
                  number(old['updatedAtMillis'])) {
            continue;
          }
          if (old != null &&
              (k == 'cashMovements' || k == 'cashSessions') &&
              number(item['updatedAtMillis']) <=
                  number(old['updatedAtMillis'])) {
            continue;
          }
          if (old != null &&
              (k == 'reportingPeriods' || k == 'auditLog')) {
            continue;
          }
          await txn.insert('records', {
            'kind': k,
            'id': item['id'],
            'payload': jsonEncode(item),
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        }
      }
    });
    await _reload();
  }

  Future<void> close() async {
    await _db.close();
  }
}
