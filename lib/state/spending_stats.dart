import '../models.dart';
import '../util.dart';
import 'month_totals.dart';

/// Spending (money out only) for a run of months ending with this month, for the Stats tab.
class SpendingStats {
  /// Month keys, oldest first, ending with this month. Empty when nothing has been spent.
  final List<String> months;

  /// Spending records older than [months.first] exist.
  final bool hasEarlier;

  /// Money-out totals for each month in [months]; money in is left out.
  final Map<String, MonthTotals> byMonth;

  /// Average spent per complete month shown (this month is left out); null with none.
  final double? average;

  /// Type key -> average per complete month shown, counting months it was zero.
  final Map<String, double> typeAverage;

  const SpendingStats({
    required this.months,
    required this.hasEarlier,
    required this.byMonth,
    required this.average,
    required this.typeAverage,
  });
}

SpendingStats spendingStats(List<Expense> all, String currentMonth, {int months = 6}) {
  final out = all.where((e) => e.direction == Direction.moneyOut).toList();
  if (out.isEmpty) {
    return const SpendingStats(months: [], hasEarlier: false, byMonth: {}, average: null, typeAverage: {});
  }
  final first = out.map((e) => e.date.substring(0, 7)).reduce((a, b) => a.compareTo(b) <= 0 ? a : b);
  final p = currentMonth.split('-').map(int.parse).toList();
  final keys = <String>[];
  for (var i = months - 1; i >= 0; i--) {
    final k = monthKey(DateTime(p[0], p[1] - i));
    if (k.compareTo(first) >= 0) keys.add(k);
  }
  if (keys.isEmpty) keys.add(currentMonth);

  final byMonth = {for (final k in keys) k: monthTotals(out.where((e) => e.date.startsWith(k)))};
  final complete = keys.where((k) => k != currentMonth).toList();
  double? average;
  final typeAverage = <String, double>{};
  if (complete.isNotEmpty) {
    average = complete.fold<double>(0, (a, k) => a + byMonth[k]!.moneyOut) / complete.length;
    for (final k in complete) {
      byMonth[k]!.outByType.forEach((type, v) => typeAverage[type] = (typeAverage[type] ?? 0) + v);
    }
    typeAverage.updateAll((_, v) => v / complete.length);
  }
  return SpendingStats(
    months: keys,
    hasEarlier: first.compareTo(keys.first) < 0,
    byMonth: byMonth,
    average: average,
    typeAverage: typeAverage,
  );
}

/// "▲ RM 60.00 vs avg", "▼ RM 20.00 vs avg", "same as avg", or null with no average.
String? vsAverage(double amount, double? average) {
  if (average == null) return null;
  final d = amount - average;
  if (d.abs() < 0.005) return 'same as avg';
  return '${d > 0 ? '▲' : '▼'} ${money(d.abs())} vs avg';
}

/// The note under a type in the chosen month. A month in progress is not compared with whole
/// months (it would always look lower); it shows the type's usual amount instead.
String? typeNote(double amount, double? typeAverage, {required bool current}) {
  if (typeAverage == null) return null;
  if (current) return typeAverage < 0.005 ? null : 'avg ${money(typeAverage)} a month';
  return vsAverage(amount, typeAverage);
}
