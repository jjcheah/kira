import '../models.dart';
import '../util.dart';

/// What to offer as "Again" on the Record tab: the spending bought most often in the last
/// [days] days, each as its latest record (so the amount and payment are what it cost last time).
///
/// Records are grouped by name, ignoring case. A name needs at least two records to count as a
/// habit. The most frequent come first; a tie goes to the one bought more recently.
List<Expense> againChoices(Iterable<Expense> all, DateTime now, {int count = 3, int days = 60}) {
  final since = isoDay(now.subtract(Duration(days: days)));
  final groups = <String, ({int n, Expense last})>{};
  bool newer(Expense a, Expense b) {
    final d = a.date.compareTo(b.date);
    return d != 0 ? d > 0 : a.createdAt > b.createdAt;
  }

  for (final e in all) {
    if (e.direction != Direction.moneyOut || e.date.compareTo(since) < 0) continue;
    final key = e.item.trim().toLowerCase();
    if (key.isEmpty) continue;
    final g = groups[key];
    groups[key] = (n: (g?.n ?? 0) + 1, last: g == null || newer(e, g.last) ? e : g.last);
  }
  final habits = groups.values.where((g) => g.n >= 2).toList()
    ..sort((a, b) {
      final byCount = b.n.compareTo(a.n);
      if (byCount != 0) return byCount;
      return newer(a.last, b.last) ? -1 : 1;
    });
  return [for (final g in habits.take(count)) g.last];
}
