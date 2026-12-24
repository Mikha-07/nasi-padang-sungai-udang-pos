import 'pos_store.dart';

class ReportRange {
  final DateTime start, end;
  ReportRange(this.start, this.end);
  String get caption =>
      '${dayString(start)} to ${dayString(end.subtract(const Duration(days: 1)))}';
  int get dayCount => end.difference(start).inDays;
  bool containsDate(String date) =>
      date.compareTo(dayString(start)) >= 0 &&
      date.compareTo(dayString(end)) < 0;
  bool containsTime(dynamic time) =>
      time is num && containsDate(dayString(restaurantTime(time.toInt())));
}

ReportRange reportRange(String period, int offset, [DateTime? anchor]) {
  final d = anchor ?? restaurantTime();
  final today = DateTime.utc(d.year, d.month, d.day);
  if (period == 'MONTH') {
    final start = DateTime.utc(d.year, d.month + offset, 1);
    return ReportRange(start, DateTime.utc(start.year, start.month + 1, 1));
  }
  if (period == 'WEEK') {
    final start = today
        .subtract(Duration(days: today.weekday - 1))
        .add(Duration(days: 7 * offset));
    return ReportRange(start, start.add(const Duration(days: 7)));
  }
  final start = today.add(Duration(days: offset));
  return ReportRange(start, start.add(const Duration(days: 1)));
}

/// Builds a range from two inclusive calendar days.
ReportRange customReportRange(DateTime startDay, DateTime endDay) {
  final s = DateTime.utc(startDay.year, startDay.month, startDay.day);
  final e = DateTime.utc(endDay.year, endDay.month, endDay.day);
  return ReportRange(s, e.add(const Duration(days: 1)));
}

/// The previous range of the same length, used for custom comparisons.
ReportRange previousRange(ReportRange range) => ReportRange(
  range.start.subtract(Duration(days: range.dayCount)),
  range.start,
);

class SalesReport {
  int gross = 0,
      refunds = 0,
      discounts = 0,
      payments = 0,
      expenses = 0,
      cashSales = 0,
      nonCashSales = 0;
  final Map<String, int> byChannel = {},
      byMethod = {},
      byExpense = {},
      foodRevenue = {},
      foodQuantity = {},
      graph = {};
  int get net => gross - refunds;
  int get average => payments == 0 ? 0 : (gross / payments).round();
  void _add(Map<String, int> map, String key, int value) =>
      map[key] = (map[key] ?? 0) + value;
  SalesReport(
    List<Json> orders,
    List<Json> out,
    ReportRange range, {
    int? sinceMillis,
  }) {
    final since = sinceMillis;
    bool inTime(dynamic time) {
      if (time is! num) return false;
      if (since != null && time.toInt() < since) return false;
      return range.containsTime(time);
    }

    bool inDay(String date) {
      if (!range.containsDate(date)) return false;
      if (since != null &&
          date.compareTo(dayString(restaurantTime(since))) < 0) {
        return false;
      }
      return true;
    }

    final hourly = range.dayCount == 1;
    if (hourly) {
      for (var h = 0; h < 24; h++) {
        graph['${h.toString().padLeft(2, '0')}:00'] = 0;
      }
    } else {
      for (
        var d = range.start;
        d.isBefore(range.end);
        d = d.add(const Duration(days: 1))
      ) {
        if (since != null &&
            d.isBefore(
              DateTime.utc(
                restaurantTime(since).year,
                restaurantTime(since).month,
                restaurantTime(since).day,
              ),
            )) {
          continue;
        }
        graph[dayString(d)] = 0;
      }
    }
    for (final order in orders) {
      final payment = order['payment'];
      if (payment is! Map || !['PAID', 'REFUNDED'].contains(order['status'])) {
        continue;
      }
      final amount = number(payment['amountSen']);
      if (inTime(payment['paidAtMillis'])) {
        gross += amount;
        payments++;
        discounts += number(order['discountSen']);
        if (payment['method'] == 'CASH') {
          cashSales += amount;
        } else {
          nonCashSales += amount;
        }
        _add(byChannel, saleLabel(order), amount);
        _add(byMethod, label(payment['method'] as String?), amount);
        final time = restaurantTime(number(payment['paidAtMillis']));
        final key = hourly
            ? '${time.hour.toString().padLeft(2, '0')}:00'
            : dayString(time);
        _add(graph, key, amount);
        for (final line in rows(order['lines'])) {
          final name = line['itemName'] as String? ?? 'Food';
          final qty = number(line['quantity']);
          _add(foodQuantity, name, qty);
          _add(foodRevenue, name, qty * number(line['unitPriceSen']));
        }
      }
      if (order['status'] == 'REFUNDED' &&
          inTime(order['statusChangedAtMillis'])) {
        refunds += amount;
      }
    }
    for (final e in out) {
      if (e['voided'] == true || !inDay(e['date'] as String? ?? '')) {
        continue;
      }
      final amount = number(e['amountSen']);
      expenses += amount;
      _add(byExpense, label(e['category'] as String?), amount);
    }
  }
}

class CashSummary {
  final String date;
  final int opening,
      cashSales,
      otherCashIn,
      totalCashIn,
      cashRefunds,
      cashOut,
      totalCashOut,
      expected;
  final int? counted, discrepancy;
  final bool closed;
  const CashSummary({
    required this.date,
    required this.opening,
    required this.cashSales,
    required this.otherCashIn,
    required this.totalCashIn,
    required this.cashRefunds,
    required this.cashOut,
    required this.totalCashOut,
    required this.expected,
    required this.counted,
    required this.discrepancy,
    required this.closed,
  });
}

String dayOfMillis(int ms) => dayString(restaurantTime(ms));

/// Cash position for one business date.
/// Cash sales come from paid cash orders and are never added again by hand.
CashSummary cashSummaryJson({
  required List<Json> orders,
  required List<Json> expenses,
  required List<Json> cashMovements,
  Json? session,
  required String date,
  int? sinceMillis,
}) {
  bool inDay(dynamic time) {
    if (time is! num) return false;
    final t = time.toInt();
    if (sinceMillis != null && t < sinceMillis) return false;
    return dayOfMillis(t) == date;
  }

  final sinceDate = sinceMillis == null
      ? null
      : dayString(restaurantTime(sinceMillis));
  var cashSales = 0, cashRefunds = 0;
  for (final o in orders) {
    final payment = o['payment'];
    if (payment is! Map ||
        !['PAID', 'REFUNDED'].contains(o['status']) ||
        payment['method'] != 'CASH') {
      continue;
    }
    final amount = number(payment['amountSen']);
    if (inDay(payment['paidAtMillis'])) cashSales += amount;
    if (o['status'] == 'REFUNDED' &&
        inDay(o['statusChangedAtMillis'])) {
      cashRefunds += amount;
    }
  }
  var otherCashIn = 0, cashOut = 0;
  for (final m in cashMovements) {
    if (m['voided'] == true || m['date'] != date) continue;
    if (sinceDate != null && date.compareTo(sinceDate) < 0) continue;
    if (m['direction'] == 'IN') {
      otherCashIn += number(m['amountSen']);
    } else if (m['direction'] == 'OUT') {
      cashOut += number(m['amountSen']);
    }
  }
  for (final e in expenses) {
    if (e['voided'] == true || e['date'] != date) continue;
    if (sinceDate != null && date.compareTo(sinceDate) < 0) continue;
    cashOut += number(e['amountSen']);
  }
  final opening = session == null ? 0 : number(session['openingCashSen']);
  final totalIn = cashSales + otherCashIn;
  final totalOut = cashOut + cashRefunds;
  final expected = opening + totalIn - totalOut;
  final rawCounted = session?['countedCashSen'];
  final counted = rawCounted is num ? rawCounted.toInt() : null;
  return CashSummary(
    date: date,
    opening: opening,
    cashSales: cashSales,
    otherCashIn: otherCashIn,
    totalCashIn: totalIn,
    cashRefunds: cashRefunds,
    cashOut: cashOut,
    totalCashOut: totalOut,
    expected: expected,
    counted: counted,
    discrepancy: counted == null ? null : counted - expected,
    closed: session?['closedAtMillis'] != null,
  );
}

class CashFlowPoint {
  final String label;
  final int cashIn, cashOut;
  const CashFlowPoint(this.label, this.cashIn, this.cashOut);
}

/// Cash In (positive) and Cash Out (positive amount, drawn below zero).
List<CashFlowPoint> cashFlowSeries({
  required List<Json> orders,
  required List<Json> expenses,
  required List<Json> cashMovements,
  required ReportRange range,
  int? sinceMillis,
}) {
  final hourly = range.dayCount == 1;
  final sinceDate = sinceMillis == null
      ? null
      : dayString(restaurantTime(sinceMillis));
  String bucketOf(int ms) {
    final t = restaurantTime(ms);
    if (hourly) return '${t.hour.toString().padLeft(2, '0')}:00';
    return dayString(t);
  }

  final labels = <String>[];
  if (hourly) {
    for (var h = 0; h < 24; h++) {
      labels.add('${h.toString().padLeft(2, '0')}:00');
    }
  } else {
    for (
      var d = range.start;
      d.isBefore(range.end);
      d = d.add(const Duration(days: 1))
    ) {
      final day = dayString(d);
      if (sinceDate != null && day.compareTo(sinceDate) < 0) continue;
      labels.add(day);
    }
  }
  final ins = {for (final l in labels) l: 0};
  final outs = {for (final l in labels) l: 0};
  bool allowed(int t) => sinceMillis == null || t >= sinceMillis;

  for (final o in orders) {
    final payment = o['payment'];
    if (payment is! Map ||
        !['PAID', 'REFUNDED'].contains(o['status']) ||
        payment['method'] != 'CASH') {
      continue;
    }
    final amount = number(payment['amountSen']);
    final paidAt = payment['paidAtMillis'];
    if (paidAt is num &&
        allowed(paidAt.toInt()) &&
        range.containsTime(paidAt)) {
      final key = bucketOf(paidAt.toInt());
      if (ins.containsKey(key)) ins[key] = ins[key]! + amount;
    }
    if (o['status'] == 'REFUNDED') {
      final refundedAt = o['statusChangedAtMillis'];
      if (refundedAt is num &&
          allowed(refundedAt.toInt()) &&
          range.containsTime(refundedAt)) {
        final key = bucketOf(refundedAt.toInt());
        if (outs.containsKey(key)) outs[key] = outs[key]! + amount;
      }
    }
  }
  for (final m in cashMovements) {
    if (m['voided'] == true) continue;
    final date = m['date']?.toString() ?? '';
    if (!range.containsDate(date)) continue;
    if (sinceDate != null && date.compareTo(sinceDate) < 0) continue;
    final amount = number(m['amountSen']);
    final created = number(m['createdAtMillis']);
    final createdDate = created > 0
        ? dayString(restaurantTime(created))
        : date;
    if (createdDate != date) continue;
    final key = hourly
        ? (created > 0
              ? bucketOf(created)
              : (m['direction'] == 'IN' ? '00:00' : '12:00'))
        : date;
    if (m['direction'] == 'IN' && ins.containsKey(key)) {
      ins[key] = ins[key]! + amount;
    } else if (m['direction'] == 'OUT' && outs.containsKey(key)) {
      outs[key] = outs[key]! + amount;
    }
  }
  for (final e in expenses) {
    if (e['voided'] == true) continue;
    final date = e['date']?.toString() ?? '';
    if (!range.containsDate(date)) continue;
    if (sinceDate != null && date.compareTo(sinceDate) < 0) continue;
    // Expenses only store a date, so they appear at midday in a one-day graph.
    final key = hourly ? '12:00' : date;
    if (outs.containsKey(key)) {
      outs[key] = outs[key]! + number(e['amountSen']);
    }
  }
  return [
    for (final l in labels) CashFlowPoint(l, ins[l] ?? 0, outs[l] ?? 0),
  ];
}

String describeChange(int current, int previous) {
  final diff = current - previous;
  if (diff == 0) return 'No change';
  final word = diff > 0 ? 'Increased' : 'Decreased';
  final percent = previous == 0
      ? null
      : (diff.abs() * 100 / previous.abs());
  return '$word by ${money(diff.abs())}${percent == null ? ' (no previous-period figure)' : ' (${percent.toStringAsFixed(1)}%)'}';
}

String _cashAnswer({
  required String date,
  required List<Json> orders,
  required List<Json> expenses,
  required List<Json> cashMovements,
  required List<Json> cashSessions,
  int? sinceMillis,
}) {
  final session = cashSessions
      .where((s) => s['id'] == date)
      .firstOrNull;
  final c = cashSummaryJson(
    orders: orders,
    expenses: expenses,
    cashMovements: cashMovements,
    session: session,
    date: date,
    sinceMillis: sinceMillis,
  );
  final counted = c.counted == null
      ? 'Counted cash has not been entered yet.'
      : 'Counted cash ${money(c.counted!)}, discrepancy ${money(c.discrepancy!)}.';
  return 'Cash position for $date: opening ${money(c.opening)}, cash sales ${money(c.cashSales)}, other Cash In ${money(c.otherCashIn)}, total Cash In ${money(c.totalCashIn)}, cash refunds ${money(c.cashRefunds)}, Cash Out ${money(c.cashOut)}, expected cash in drawer ${money(c.expected)}. $counted';
}

String answerQuestion(
  String question,
  List<Json> orders, {
  List<Json> expenses = const [],
  List<Json> cashMovements = const [],
  List<Json> cashSessions = const [],
  List<Json> foods = const [],
  DateTime? now,
  int? sinceMillis,
}) {
  final q = question.toLowerCase().trim();
  bool has(List<String> words) => words.any(q.contains);

  // Small conversational responses keep basic chat useful without internet.
  if (RegExp(r'^(hi|hello|hey|hai|good morning|good afternoon|good evening)[!.?, ]*
  final period = has(['month', 'bulan'])
      ? 'MONTH'
      : has(['week', 'minggu'])
      ? 'WEEK'
      : 'DAY';
  final offset =
      has(['yesterday', 'semalam', 'last week', 'last month', 'minggu lepas', 'bulan lepas'])
      ? -1
      : 0;
  final anchor = now == null
      ? null
      : DateTime.utc(now.year, now.month, now.day);
  final range = reportRange(period, offset, anchor);
  final report = SalesReport(
    orders,
    expenses,
    range,
    sinceMillis: sinceMillis,
  );
  final previous = SalesReport(
    orders,
    expenses,
    reportRange(period, offset - 1, anchor),
    sinceMillis: sinceMillis,
  );

  if (has(['cash in drawer', 'cash should', 'cash position', 'drawer', 'opening cash', 'closing cash', 'cash balance'])) {
    return _cashAnswer(
      date: today(),
      orders: orders,
      expenses: expenses,
      cashMovements: cashMovements,
      cashSessions: cashSessions,
      sinceMillis: sinceMillis,
    );
  }
  if (has(['compare', 'comparison', 'banding']) &&
      has(['today', 'hari ini']) &&
      has(['yesterday', 'semalam'])) {
    final a = SalesReport(
      orders,
      expenses,
      reportRange('DAY', 0, anchor),
      sinceMillis: sinceMillis,
    );
    final b = SalesReport(
      orders,
      expenses,
      reportRange('DAY', -1, anchor),
      sinceMillis: sinceMillis,
    );
    return 'Net sales today ${money(a.net)}. Yesterday ${money(b.net)}. ${describeChange(a.net, b.net)}. Orders: ${a.payments} today and ${b.payments} yesterday.';
  }
  if (has(['spend', 'spent', 'expense', 'expenses', 'belanja', 'cash out'])) {
    final moveOut = cashMovements
        .where(
          (m) =>
              m['voided'] != true &&
              m['direction'] == 'OUT' &&
              range.containsDate(m['date']?.toString() ?? '') &&
              (sinceMillis == null ||
                  (m['date']?.toString() ?? '').compareTo(
                        dayString(restaurantTime(sinceMillis)),
                      ) >=
                      0),
        )
        .fold<int>(0, (s, m) => s + number(m['amountSen']));
    final total = report.expenses + moveOut;
    final parts = <String>[];
    for (final e in report.byExpense.entries) {
      parts.add('${e.key} ${money(e.value)}');
    }
    return 'Cash Out for ${range.caption}: ${money(total)}. ${parts.isEmpty ? 'No recorded expenses in this period.' : parts.join(', ')}. This comes from recorded Cash Out entries only.';
  }
  if (has(['why']) && has(['decrease', 'decreased', 'drop', 'fell', 'down', 'turun'])) {
    final diff = report.net - previous.net;
    if (diff >= 0) {
      return 'Net sales for ${range.caption} did not decrease. Net sales were ${money(report.net)} compared with ${money(previous.net)} in the previous period (${describeChange(report.net, previous.net)}).';
    }
    final declines = <String>[];
    for (final name in report.foodRevenue.keys) {
      final before = previous.foodRevenue[name] ?? 0;
      final after = report.foodRevenue[name] ?? 0;
      if (before > after) {
        declines.add('$name ${money(before - after)} lower');
      }
    }
    declines.sort();
    return 'Fact: net sales for ${range.caption} were ${money(report.net)}, compared with ${money(previous.net)} in the previous period. ${describeChange(report.net, previous.net)}. Orders: ${report.payments} versus ${previous.payments}. ${declines.isEmpty ? 'Itemised food revenue did not fall for any recorded food.' : 'Food revenue fell most for: ${declines.take(3).join('; ')}.'} Possible reasons such as fewer customers, weather or competition are not recorded in the POS, so check them before acting.';
  }
  if (has(['lowest', 'worst', 'poorly', 'poor', 'slow', 'kurang laku'])) {
    final sold = report.foodQuantity.entries.where((e) => e.value > 0).toList()
      ..sort((a, b) => a.value.compareTo(b.value));
    final soldNames = report.foodQuantity.keys.toSet();
    final unsold = foods
        .where(
          (f) =>
              f['enabled'] != false &&
              !soldNames.contains(f['name'].toString()),
        )
        .map((f) => f['name'].toString())
        .toList();
    final low = sold.take(3).map((e) => '${e.key} (${e.value} portions)').toList();
    return 'For ${range.caption}: ${low.isEmpty ? 'no itemised sales were recorded.' : 'lowest sellers by quantity were ${low.join(', ')}.'}${unsold.isEmpty ? '' : ' No itemised sales were recorded for: ${unsold.take(5).join(', ')}.'} Quick-total orders do not identify foods.';
  }
  if (has(['top', 'best', 'terlaris'])) {
    if (report.foodQuantity.isEmpty) {
      return 'No itemised sales for ${range.caption}. Quick-total orders do not identify foods.';
    }
    final bestQty = report.foodQuantity.entries.reduce(
      (a, b) => a.value >= b.value ? a : b,
    );
    final bestRev = report.foodRevenue.entries.reduce(
      (a, b) => a.value >= b.value ? a : b,
    );
    return 'For ${range.caption}, ${bestQty.key} sold the most: ${bestQty.value} portions. Highest food revenue: ${bestRev.key} with ${money(bestRev.value)} before refunds.';
  }
  if (has(['average', 'purata', 'avg'])) {
    return 'Average order value for ${range.caption}: ${money(report.average)} across ${report.payments} orders.';
  }
  if (has(['refund'])) {
    return 'Refunds issued for ${range.caption}: ${money(report.refunds)}.';
  }
  if (has(['payment', 'payments', 'method', 'bayaran'])) {
    if (report.byMethod.isEmpty) {
      return 'No payments recorded for ${range.caption}.';
    }
    return 'Payment breakdown for ${range.caption}: ${report.byMethod.entries.map((e) => '${e.key} ${money(e.value)}').join(', ')}. Cash ${money(report.cashSales)}, non-cash ${money(report.nonCashSales)}.';
  }
  if (has(['improve', 'recommend', 'advice', 'next week', 'action', 'cadangan'])) {
    final best = report.foodQuantity.isEmpty
        ? null
        : report.foodQuantity.entries.reduce(
            (a, b) => a.value >= b.value ? a : b,
          );
    final peak = report.graph.entries
        .where((e) => e.value > 0)
        .fold<MapEntry<String, int>?>(
          null,
          (m, e) => m == null || e.value > m.value ? e : m,
        );
    final notes = <String>[];
    if (report.payments == 0) {
      notes.add('Record paid orders to get useful actions.');
    } else {
      if (report.net < previous.net) {
        notes.add('net sales decreased by ${money(previous.net - report.net)} from the previous period; check the foods with lower revenue and the number of orders');
      }
      if (best != null) {
        notes.add('${best.key} is the top seller with ${best.value} portions; prepare more during busy hours');
      }
      if (peak != null) {
        notes.add('the busiest recorded ${period == 'DAY' ? 'hour' : 'day'} was ${peak.key} with ${money(peak.value)}');
      }
      if (report.refunds > 0) {
        notes.add('refunds were ${money(report.refunds)}; review their reasons');
      }
      final unsold = foods.where((f) => f['enabled'] != false && !report.foodQuantity.containsKey(f['name'].toString())).length;
      if (unsold > 0) notes.add('$unsold enabled menu items had no itemised sales');
    }
    return 'Observation for ${range.caption}: ${notes.isEmpty ? 'no clear issue in the recorded totals.' : notes.join('; ')}. Recommended action: ${notes.isEmpty ? 'keep recording all orders and cash counts daily' : 'start with the first point above and compare results next period'}. This is a suggestion based only on recorded POS totals.';
  }
  if (has(['sales', 'jualan', 'earn', 'revenue', 'net', 'summary', 'ringkasan'])) {
    final top = report.foodQuantity.entries.isEmpty
        ? 'No itemised foods sold'
        : report.foodQuantity.entries
              .reduce((a, b) => a.value >= b.value ? a : b)
              .let((e) => '${e.key} (${e.value} portions)');
    final methods = report.byMethod.isEmpty
        ? 'no payments'
        : report.byMethod.entries.map((e) => '${e.key} ${money(e.value)}').join(', ');
    return 'Summary for ${range.caption}: total sales ${money(report.gross)}, orders ${report.payments}, average order ${money(report.average)}, discounts ${money(report.discounts)}, refunds ${money(report.refunds)}, net sales ${money(report.net)}. Cash sales ${money(report.cashSales)}, non-cash sales ${money(report.nonCashSales)}. Payments: $methods. Top food: $top. Compared with the previous period: ${describeChange(report.net, previous.net)}.';
  }
  return 'Ask about totals, today versus yesterday, top or poorly selling foods, payment breakdown, refunds, cash in the drawer, spending, or what to improve.';
}

extension _Let<T> on T {
  R let<R>(R Function(T) block) => block(this);
}
)
      .hasMatch(q)) {
    return 'Hello! I’m Johan. How can I help you today?';
  }
  if (has(['thank you', 'thanks', 'terima kasih'])) {
    return 'You’re welcome! Let me know if you need help with the POS or the restaurant.';
  }
  if (has(['who are you', 'what are you'])) {
    return 'I’m Johan, your restaurant assistant in Johan POS. I can help with recorded sales, orders, cash figures and everyday questions.';
  }
  if (has(['how are you'])) {
    return 'I’m doing well and ready to help. What would you like to check?';
  }
  final period = has(['month', 'bulan'])
      ? 'MONTH'
      : has(['week', 'minggu'])
      ? 'WEEK'
      : 'DAY';
  final offset =
      has(['yesterday', 'semalam', 'last week', 'last month', 'minggu lepas', 'bulan lepas'])
      ? -1
      : 0;
  final anchor = now == null
      ? null
      : DateTime.utc(now.year, now.month, now.day);
  final range = reportRange(period, offset, anchor);
  final report = SalesReport(
    orders,
    expenses,
    range,
    sinceMillis: sinceMillis,
  );
  final previous = SalesReport(
    orders,
    expenses,
    reportRange(period, offset - 1, anchor),
    sinceMillis: sinceMillis,
  );

  if (has(['cash in drawer', 'cash should', 'cash position', 'drawer', 'opening cash', 'closing cash', 'cash balance'])) {
    return _cashAnswer(
      date: today(),
      orders: orders,
      expenses: expenses,
      cashMovements: cashMovements,
      cashSessions: cashSessions,
      sinceMillis: sinceMillis,
    );
  }
  if (has(['compare', 'comparison', 'banding']) &&
      has(['today', 'hari ini']) &&
      has(['yesterday', 'semalam'])) {
    final a = SalesReport(
      orders,
      expenses,
      reportRange('DAY', 0, anchor),
      sinceMillis: sinceMillis,
    );
    final b = SalesReport(
      orders,
      expenses,
      reportRange('DAY', -1, anchor),
      sinceMillis: sinceMillis,
    );
    return 'Net sales today ${money(a.net)}. Yesterday ${money(b.net)}. ${describeChange(a.net, b.net)}. Orders: ${a.payments} today and ${b.payments} yesterday.';
  }
  if (has(['spend', 'spent', 'expense', 'expenses', 'belanja', 'cash out'])) {
    final moveOut = cashMovements
        .where(
          (m) =>
              m['voided'] != true &&
              m['direction'] == 'OUT' &&
              range.containsDate(m['date']?.toString() ?? '') &&
              (sinceMillis == null ||
                  (m['date']?.toString() ?? '').compareTo(
                        dayString(restaurantTime(sinceMillis)),
                      ) >=
                      0),
        )
        .fold<int>(0, (s, m) => s + number(m['amountSen']));
    final total = report.expenses + moveOut;
    final parts = <String>[];
    for (final e in report.byExpense.entries) {
      parts.add('${e.key} ${money(e.value)}');
    }
    return 'Cash Out for ${range.caption}: ${money(total)}. ${parts.isEmpty ? 'No recorded expenses in this period.' : parts.join(', ')}. This comes from recorded Cash Out entries only.';
  }
  if (has(['why']) && has(['decrease', 'decreased', 'drop', 'fell', 'down', 'turun'])) {
    final diff = report.net - previous.net;
    if (diff >= 0) {
      return 'Net sales for ${range.caption} did not decrease. Net sales were ${money(report.net)} compared with ${money(previous.net)} in the previous period (${describeChange(report.net, previous.net)}).';
    }
    final declines = <String>[];
    for (final name in report.foodRevenue.keys) {
      final before = previous.foodRevenue[name] ?? 0;
      final after = report.foodRevenue[name] ?? 0;
      if (before > after) {
        declines.add('$name ${money(before - after)} lower');
      }
    }
    declines.sort();
    return 'Fact: net sales for ${range.caption} were ${money(report.net)}, compared with ${money(previous.net)} in the previous period. ${describeChange(report.net, previous.net)}. Orders: ${report.payments} versus ${previous.payments}. ${declines.isEmpty ? 'Itemised food revenue did not fall for any recorded food.' : 'Food revenue fell most for: ${declines.take(3).join('; ')}.'} Possible reasons such as fewer customers, weather or competition are not recorded in the POS, so check them before acting.';
  }
  if (has(['lowest', 'worst', 'poorly', 'poor', 'slow', 'kurang laku'])) {
    final sold = report.foodQuantity.entries.where((e) => e.value > 0).toList()
      ..sort((a, b) => a.value.compareTo(b.value));
    final soldNames = report.foodQuantity.keys.toSet();
    final unsold = foods
        .where(
          (f) =>
              f['enabled'] != false &&
              !soldNames.contains(f['name'].toString()),
        )
        .map((f) => f['name'].toString())
        .toList();
    final low = sold.take(3).map((e) => '${e.key} (${e.value} portions)').toList();
    return 'For ${range.caption}: ${low.isEmpty ? 'no itemised sales were recorded.' : 'lowest sellers by quantity were ${low.join(', ')}.'}${unsold.isEmpty ? '' : ' No itemised sales were recorded for: ${unsold.take(5).join(', ')}.'} Quick-total orders do not identify foods.';
  }
  if (has(['top', 'best', 'terlaris'])) {
    if (report.foodQuantity.isEmpty) {
      return 'No itemised sales for ${range.caption}. Quick-total orders do not identify foods.';
    }
    final bestQty = report.foodQuantity.entries.reduce(
      (a, b) => a.value >= b.value ? a : b,
    );
    final bestRev = report.foodRevenue.entries.reduce(
      (a, b) => a.value >= b.value ? a : b,
    );
    return 'For ${range.caption}, ${bestQty.key} sold the most: ${bestQty.value} portions. Highest food revenue: ${bestRev.key} with ${money(bestRev.value)} before refunds.';
  }
  if (has(['average', 'purata', 'avg'])) {
    return 'Average order value for ${range.caption}: ${money(report.average)} across ${report.payments} orders.';
  }
  if (has(['refund'])) {
    return 'Refunds issued for ${range.caption}: ${money(report.refunds)}.';
  }
  if (has(['payment', 'payments', 'method', 'bayaran'])) {
    if (report.byMethod.isEmpty) {
      return 'No payments recorded for ${range.caption}.';
    }
    return 'Payment breakdown for ${range.caption}: ${report.byMethod.entries.map((e) => '${e.key} ${money(e.value)}').join(', ')}. Cash ${money(report.cashSales)}, non-cash ${money(report.nonCashSales)}.';
  }
  if (has(['improve', 'recommend', 'advice', 'next week', 'action', 'cadangan'])) {
    final best = report.foodQuantity.isEmpty
        ? null
        : report.foodQuantity.entries.reduce(
            (a, b) => a.value >= b.value ? a : b,
          );
    final peak = report.graph.entries
        .where((e) => e.value > 0)
        .fold<MapEntry<String, int>?>(
          null,
          (m, e) => m == null || e.value > m.value ? e : m,
        );
    final notes = <String>[];
    if (report.payments == 0) {
      notes.add('Record paid orders to get useful actions.');
    } else {
      if (report.net < previous.net) {
        notes.add('net sales decreased by ${money(previous.net - report.net)} from the previous period; check the foods with lower revenue and the number of orders');
      }
      if (best != null) {
        notes.add('${best.key} is the top seller with ${best.value} portions; prepare more during busy hours');
      }
      if (peak != null) {
        notes.add('the busiest recorded ${period == 'DAY' ? 'hour' : 'day'} was ${peak.key} with ${money(peak.value)}');
      }
      if (report.refunds > 0) {
        notes.add('refunds were ${money(report.refunds)}; review their reasons');
      }
      final unsold = foods.where((f) => f['enabled'] != false && !report.foodQuantity.containsKey(f['name'].toString())).length;
      if (unsold > 0) notes.add('$unsold enabled menu items had no itemised sales');
    }
    return 'Observation for ${range.caption}: ${notes.isEmpty ? 'no clear issue in the recorded totals.' : notes.join('; ')}. Recommended action: ${notes.isEmpty ? 'keep recording all orders and cash counts daily' : 'start with the first point above and compare results next period'}. This is a suggestion based only on recorded POS totals.';
  }
  if (has(['sales', 'jualan', 'earn', 'revenue', 'net', 'summary', 'ringkasan'])) {
    final top = report.foodQuantity.entries.isEmpty
        ? 'No itemised foods sold'
        : report.foodQuantity.entries
              .reduce((a, b) => a.value >= b.value ? a : b)
              .let((e) => '${e.key} (${e.value} portions)');
    final methods = report.byMethod.isEmpty
        ? 'no payments'
        : report.byMethod.entries.map((e) => '${e.key} ${money(e.value)}').join(', ');
    return 'Summary for ${range.caption}: total sales ${money(report.gross)}, orders ${report.payments}, average order ${money(report.average)}, discounts ${money(report.discounts)}, refunds ${money(report.refunds)}, net sales ${money(report.net)}. Cash sales ${money(report.cashSales)}, non-cash sales ${money(report.nonCashSales)}. Payments: $methods. Top food: $top. Compared with the previous period: ${describeChange(report.net, previous.net)}.';
  }
  return 'Ask about totals, today versus yesterday, top or poorly selling foods, payment breakdown, refunds, cash in the drawer, spending, or what to improve.';
}

extension _Let<T> on T {
  R let<R>(R Function(T) block) => block(this);
}
