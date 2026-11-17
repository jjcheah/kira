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

/// The note under a type in the chosen month, and whether it is more than usual (shown in cili).
///
/// A month in progress is not compared with whole months (it would always look lower). With a
/// forecast ([likely] by day [lastDay]) it says what the type is likely to reach; without one it
/// shows the usual amount. Either way, a type already over its usual amount says so.
({String text, bool more})? typeNote(double amount, double? typeAverage,
    {required bool current, double? likely, int? lastDay}) {
  if (current && likely != null && lastDay != null) {
    final usual = typeAverage ?? 0;
    if (usual >= 0.005 && amount - usual > 0.005) {
      return (text: 'Already ${money(amount - usual)} over a usual month', more: true);
    }
    return (
      text: 'Likely about ${aboutMoney(likely)} by the ${ordinalDay(lastDay)}',
      more: usual > 0.005 && likely > usual + 0.005,
    );
  }
  if (typeAverage == null) return null;
  final d = amount - typeAverage;
  if (current) {
    if (typeAverage < 0.005) return null; // nothing usual to compare with yet
    if (d > 0.005) return (text: 'Already ${money(d)} over a usual month', more: true);
    return (text: 'Usually ${money(typeAverage)} a month', more: false);
  }
  if (d.abs() < 0.005) return (text: 'Same as usual', more: false);
  if (d > 0) return (text: '${money(d)} more than usual', more: true);
  return (text: '${money(-d)} less than usual', more: false);
}
