import 'pos_store.dart';

class ReportRange {
  final DateTime start, end;
  ReportRange(this.start, this.end);
  String get caption =>
      '${dayString(start)} to ${dayString(end.subtract(const Duration(days: 1)))}';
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

class SalesReport {
  int gross = 0, refunds = 0, payments = 0, expenses = 0;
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
  SalesReport(List<Json> orders, List<Json> out, ReportRange range) {
    final hourly = range.end.difference(range.start).inDays == 1;
    for (final order in orders) {
      final payment = order['payment'];
      if (payment is! Map || !['PAID', 'REFUNDED'].contains(order['status'])) {
        continue;
      }
      final amount = number(payment['amountSen']);
      if (range.containsTime(payment['paidAtMillis'])) {
        gross += amount;
        payments++;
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
          range.containsTime(order['statusChangedAtMillis'])) {
        refunds += amount;
      }
    }
    for (final e in out) {
      if (e['voided'] == true ||
          !range.containsDate(e['date'] as String? ?? '')) {
        continue;
      }
      final amount = number(e['amountSen']);
      expenses += amount;
      _add(byExpense, label(e['category'] as String?), amount);
    }
  }
}

String answerQuestion(String question, List<Json> orders) {
  final q = question.toLowerCase();
  final period = q.contains('month') || q.contains('bulan')
      ? 'MONTH'
      : q.contains('week') || q.contains('minggu')
      ? 'WEEK'
      : 'DAY';
  final offset =
      q.contains('yesterday') ||
          q.contains('semalam') ||
          q.contains('last week') ||
          q.contains('last month')
      ? -1
      : 0;
  final range = reportRange(period, offset);
  final report = SalesReport(orders, [], range);
  if (q.contains('top') || q.contains('best') || q.contains('terlaris')) {
    if (report.foodQuantity.isEmpty) {
      return 'No itemised sales for ${range.caption}.';
    }
    final best = report.foodQuantity.entries.reduce(
      (a, b) => a.value >= b.value ? a : b,
    );
    return '${best.key} led with ${best.value} portions before refunds.';
  }
  if (q.contains('average') || q.contains('purata')) {
    return 'Average payment: ${money(report.average)}.';
  }
  if (q.contains('refund')) {
    return 'Refunds for ${range.caption}: ${money(report.refunds)}.';
  }
  if (q.contains('sales') ||
      q.contains('jualan') ||
      q.contains('earn') ||
      q.contains('revenue') ||
      q.contains('net')) {
    return 'For ${range.caption}, gross sales were ${money(report.gross)}, refunds ${money(report.refunds)}, and net sales ${money(report.net)} across ${report.payments} payments.';
  }
  return 'Ask about sales, refunds, average payments or top foods.';
}
