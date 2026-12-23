import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

typedef Json = Map<String, dynamic>;
const kinds = ['categories', 'foods', 'tables', 'orders', 'expenses'];
const channels = ['DINE_IN', 'TAKEAWAY', 'DELIVERY'];
const partners = ['GRABFOOD', 'SHOPEEFOOD', 'OTHER'];
const expenseTypes = ['STOCK', 'RENT', 'WAGES', 'UTILITIES', 'OTHER'];
const paymentTypes = ['CASH', 'CARD', 'DUITNOW_QR', 'OTHER'];
const labels = {
  'DINE_IN': 'Dine-in',
  'TAKEAWAY': 'Takeaway',
  'DELIVERY': 'Delivery',
  'GRABFOOD': 'GrabFood',
  'SHOPEEFOOD': 'ShopeeFood',
  'OTHER': 'Other',
  'STOCK': 'Stock / ingredients',
  'RENT': 'Rent',
  'WAGES': 'Staff wages',
  'UTILITIES': 'Utilities',
  'CASH': 'Cash',
  'CARD': 'Card',
  'DUITNOW_QR': 'DuitNow QR',
  'UNPAID': 'Unpaid',
  'PAID': 'Paid',
  'CANCELLED': 'Cancelled',
  'REFUNDED': 'Refunded',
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

class PosStore extends ChangeNotifier {
  late Database _db;
  final Map<String, List<Json>> _data = {for (final k in kinds) k: []};
  final Map<String, String> _settings = {};
  List<Json> get(String kind) => List.unmodifiable(_data[kind] ?? []);
  String? setting(String key) => _settings[key];
  Future<void> open() async {
    _db = await openDatabase(
      p.join(await getDatabasesPath(), 'jpos_flutter.db'),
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

  Future<void> patchOrder(
    String id,
    String expectedStatus,
    Json changes,
  ) async {
    await _db.transaction((txn) async {
      final found = await txn.query(
        'records',
        where: 'kind = ? AND id = ?',
        whereArgs: ['orders', id],
        limit: 1,
      );
      if (found.isEmpty) throw StateError('Order no longer exists.');
      final current = Map<String, dynamic>.from(
        jsonDecode(found.single['payload'] as String) as Map,
      );
      if (current['status'] != expectedStatus) {
        throw StateError('This order is no longer $expectedStatus.');
      }
      final updated = {
        ...current,
        ...changes,
        'id': id,
        'updatedAtMillis': nowMs(),
      };
      await txn.update(
        'records',
        {'payload': jsonEncode(updated)},
        where: 'kind = ? AND id = ?',
        whereArgs: ['orders', id],
      );
    });
    await _reload();
  }

  Future<void> createOrder(Json order) async {
    await _db.transaction((txn) async {
      if (!channels.contains(order['channel']) ||
          number(order['totalSen']) < 1 ||
          number(order['totalSen']) > 99999999) {
        throw ArgumentError('Check the order type and total.');
      }
      Future<Json?> record(String kind, dynamic id) async {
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

      if (order['channel'] == 'DINE_IN') {
        final table = await record('tables', order['tableId']);
        if (table == null || table['archived'] == true) {
          throw StateError('Select an active table.');
        }
      }
      if (order['channel'] == 'DELIVERY' &&
          (!partners.contains(order['deliveryPartner']) ||
              (order['deliveryPartner'] == 'OTHER' &&
                  (order['deliveryOtherName'] as String? ?? '')
                      .trim()
                      .isEmpty))) {
        throw ArgumentError('Choose a delivery platform.');
      }
      for (final line in rows(order['lines'])) {
        final food = await record('foods', line['foodItemId']);
        if (food == null ||
            food['enabled'] == false ||
            food['priceSen'] != line['unitPriceSen']) {
          throw StateError(
            'A selected food changed. Review the order and try again.',
          );
        }
      }
      await txn.insert('records', {
        'kind': 'orders',
        'id': order['id'],
        'payload': jsonEncode(order),
      });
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
      final found = await txn.query(
        'records',
        where: 'kind = ? AND id = ?',
        whereArgs: ['tables', id],
        limit: 1,
      );
      if (found.isEmpty) throw StateError('Table no longer exists.');
      final table = Map<String, dynamic>.from(
        jsonDecode(found.single['payload'] as String) as Map,
      );
      await txn.update(
        'records',
        {
          'payload': jsonEncode({
            ...table,
            'archived': true,
            'updatedAtMillis': nowMs(),
          }),
        },
        where: 'kind = ? AND id = ?',
        whereArgs: ['tables', id],
      );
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
          number(o['totalSen']) <= 0) {
        throw const FormatException('Invalid order.');
      }
    }
    for (final e in rows(data['expenses'])) {
      if (!expenseTypes.contains(e['category']) ||
          number(e['amountSen']) <= 0 ||
          !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(e['date'].toString())) {
        throw const FormatException('Invalid expense.');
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
