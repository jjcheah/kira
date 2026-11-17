import '../models.dart';
import '../util.dart';

/// A payment or money in expected this month, because it came at about the same time before.
class ExpectedItem {
  final String name;
  final String category;
  final Direction direction;
  final double amount;

  /// Day of the month it is expected on.
  final int day;

  const ExpectedItem({
    required this.name,
    required this.category,
    required this.direction,
    required this.amount,
    required this.day,
  });
}

/// Records with the same key are the same payment. Salary is one group whatever it is called.
String groupKey(Expense e) {
  if (e.direction == Direction.moneyIn && e.category == 'salary') return 'in:salary';
  return '${e.direction.key}:${e.item.trim().toLowerCase()}';
}

int _daysIn(int year, int month) => DateTime(year, month + 1, 0).day;

double _median(List<num> v) {
  final s = v.map((e) => e.toDouble()).toList()..sort();
  final m = s.length ~/ 2;
  return s.length.isOdd ? s[m] : (s[m - 1] + s[m]) / 2;
}

/// Groups that came in at least 2 of the 3 complete months before [month] (`YYYY-MM`), on days
/// at most 4 apart. Keyed by [groupKey].
Map<String, ExpectedItem> repeatingGroups(List<Expense> all, String month) {
  final p = month.split('-').map(int.parse).toList();
  final previous = {for (var i = 1; i <= 3; i++) monthKey(DateTime(p[0], p[1] - i))};

  // Group -> month -> (sum, earliest day); and the most recent record of each group.
  final byGroup = <String, Map<String, ({double sum, int day})>>{};
  final latest = <String, Expense>{};
  for (final e in all) {
    final m = e.date.substring(0, 7);
    if (!previous.contains(m)) continue;
    final k = groupKey(e);
    final months = byGroup.putIfAbsent(k, () => {});
    final day = int.parse(e.date.substring(8, 10));
    final had = months[m];
    months[m] = had == null ? (sum: e.amount, day: day) : (sum: had.sum + e.amount, day: day < had.day ? day : had.day);
    final l = latest[k];
    if (l == null || e.date.compareTo(l.date) > 0 || (e.date == l.date && e.createdAt > l.createdAt)) latest[k] = e;
  }

  final last = _daysIn(p[0], p[1]);
  final out = <String, ExpectedItem>{};
  byGroup.forEach((k, months) {
    if (months.length < 2) return;
    final days = months.values.map((v) => v.day).toList();
    final lo = days.reduce((a, b) => a < b ? a : b), hi = days.reduce((a, b) => a > b ? a : b);
    if (hi - lo > 4) return;
    final e = latest[k]!;
    out[k] = ExpectedItem(
      name: e.item.trim(),
      category: e.category,
      direction: e.direction,
      amount: _median(months.values.map((v) => v.sum).toList()),
      day: _median(days).round().clamp(1, last),
    );
  });
  return out;
}
