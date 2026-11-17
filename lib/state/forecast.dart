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

  /// Records it usually comes as each month (2 for a payment split over the month).
  final int times;

  /// Day of its last record in a month; the same as [day] when it comes once.
  final int laterDay;

  const ExpectedItem({
    required this.name,
    required this.category,
    required this.direction,
    required this.amount,
    required this.day,
    this.times = 1,
    int? laterDay,
  }) : laterDay = laterDay ?? day;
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

  // Group -> month -> (sum, earliest and latest day, records); and the most recent record of each group.
  final byGroup = <String, Map<String, ({double sum, int day, int late, int count})>>{};
  final latest = <String, Expense>{};
  for (final e in all) {
    final m = e.date.substring(0, 7);
    if (!previous.contains(m)) continue;
    final k = groupKey(e);
    final months = byGroup.putIfAbsent(k, () => {});
    final day = int.parse(e.date.substring(8, 10));
    final had = months[m];
    months[m] = had == null
        ? (sum: e.amount, day: day, late: day, count: 1)
        : (
            sum: had.sum + e.amount,
            day: day < had.day ? day : had.day,
            late: day > had.late ? day : had.late,
            count: had.count + 1,
          );
    final l = latest[k];
    if (l == null || e.date.compareTo(l.date) > 0 || (e.date == l.date && e.createdAt > l.createdAt)) latest[k] = e;
  }

  final last = _daysIn(p[0], p[1]);
  final out = <String, ExpectedItem>{};
  byGroup.forEach((k, months) {
    if (months.length < 2) return;
    // More than twice in a month is everyday spending (a regular coffee shop), not a monthly payment.
    if (months.values.any((v) => v.count > maxTimesAMonth)) return;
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
      times: _median(months.values.map((v) => v.count).toList()).round(),
      laterDay: _median(months.values.map((v) => v.late).toList()).round().clamp(1, last),
    );
  });
  return out;
}

/// Where this month is heading: money in and out so far, what is still expected, and the
/// everyday pace of spending for the days left.
class Forecast {
  /// Fewer than 14 days of records: no forecast is shown. Every amount is then 0.
  final bool learning;

  /// ISO date the forecast first appears; null when not learning or with no records.
  final String? learningUntil;

  /// `YYYY-MM`.
  final String month;

  /// Days in the month.
  final int lastDay;

  /// Days in the month after today.
  final int daysLeft;

  /// Any money in was ever recorded. Without it, there is nothing to compare spending with.
  final bool hasMoneyIn;

  /// All records dated in this month.
  final double inSoFar, outSoFar;
  final Map<String, double> outSoFarByType;

  /// Repeating payments and money in with no record yet this month, by day, then name. One that
  /// usually comes twice and has come once is still to come for the rest, on its later day.
  final List<ExpectedItem> toCome;

  /// Spending type -> RM per day, only above zero, largest first.
  final Map<String, double> dailyPace;

  const Forecast({
    required this.learning,
    required this.learningUntil,
    required this.month,
    required this.lastDay,
    required this.daysLeft,
    required this.hasMoneyIn,
    required this.inSoFar,
    required this.outSoFar,
    required this.outSoFarByType,
    required this.toCome,
    required this.dailyPace,
  });

  double _toCome(Direction d, [String? type]) => toCome
      .where((e) => e.direction == d && (type == null || e.category == type))
      .fold(0.0, (a, e) => a + e.amount);

  double get expectedIn => inSoFar + _toCome(Direction.moneyIn);
  double get expectedOut =>
      outSoFar + _toCome(Direction.moneyOut) + dailyPace.values.fold(0.0, (a, v) => a + v) * daysLeft;
  double get left => expectedIn - expectedOut;

  /// Short by enough to show: "about RM 10 short" or more. Closer to zero reads "about RM 0 left".
  bool get short => left <= -5;

  /// What a spending type is likely to reach by the end of the month.
  double likelyFor(String type) =>
      (outSoFarByType[type] ?? 0) + (dailyPace[type] ?? 0) * daysLeft + _toCome(Direction.moneyOut, type);
}

/// Records needed before a forecast is shown.
const learningDays = 14;

/// Days the everyday pace looks back over, ending yesterday.
const paceWindowDays = 56;

/// A single record over this, not repeating, is a one-off and is left out of the pace.
const oneOffOver = 300.0;

/// A name seen more often than this in a month is everyday spending, never a repeating payment.
const maxTimesAMonth = 2;

DateTime _utc(String iso) {
  final d = parseIso(iso);
  return DateTime.utc(d.year, d.month, d.day);
}

String _iso(DateTime utc) => isoDay(DateTime(utc.year, utc.month, utc.day));

Forecast forecast(List<Expense> all, DateTime today) {
  final day = DateTime.utc(today.year, today.month, today.day);
  final month = monthKey(today);
  final lastDay = _daysIn(today.year, today.month);
  final first = all.isEmpty ? null : all.map((e) => e.date).reduce((a, b) => a.compareTo(b) <= 0 ? a : b);
  final learning = first == null || day.difference(_utc(first)).inDays < learningDays;
  if (learning) {
    return Forecast(
      learning: true,
      learningUntil: first == null ? null : _iso(_utc(first).add(const Duration(days: learningDays))),
      month: month,
      lastDay: lastDay,
      daysLeft: lastDay - today.day,
      hasMoneyIn: all.any((e) => e.direction == Direction.moneyIn),
      inSoFar: 0,
      outSoFar: 0,
      outSoFarByType: const {},
      toCome: const [],
      dailyPace: const {},
    );
  }

  var inSoFar = 0.0, outSoFar = 0.0;
  final byType = <String, double>{};
  final seen = <String, ({double sum, int count})>{};
  for (final e in all.where((e) => e.date.startsWith(month))) {
    final had = seen[groupKey(e)];
    seen[groupKey(e)] = (sum: (had?.sum ?? 0) + e.amount, count: (had?.count ?? 0) + 1);
    if (e.direction == Direction.moneyIn) {
      inSoFar += e.amount;
    } else {
      outSoFar += e.amount;
      byType[e.category] = (byType[e.category] ?? 0) + e.amount;
    }
  }

  final groups = repeatingGroups(all, month);
  final toCome = <ExpectedItem>[];
  groups.forEach((k, g) {
    final had = seen[k];
    if (had == null) {
      toCome.add(g);
    } else if (had.count < g.times && g.amount - had.sum > 0.005) {
      // Came once of its usual twice: the rest is still to come, on its later day.
      toCome.add(ExpectedItem(
        name: g.name,
        category: g.category,
        direction: g.direction,
        amount: g.amount - had.sum,
        day: g.laterDay,
        times: g.times,
        laterDay: g.laterDay,
      ));
    }
  });
  toCome.sort((a, b) => a.day != b.day ? a.day.compareTo(b.day) : a.name.compareTo(b.name));

  // Everyday pace: the window ends yesterday and starts no earlier than the first record.
  final end = day.subtract(const Duration(days: 1));
  var start = day.subtract(const Duration(days: paceWindowDays));
  if (_utc(first).isAfter(start)) start = _utc(first);
  final from = _iso(start), to = _iso(end);
  final windowDays = end.difference(start).inDays + 1;
  final pace = <String, double>{};
  for (final e in all) {
    if (e.direction != Direction.moneyOut || e.amount > oneOffOver) continue;
    if (e.date.compareTo(from) < 0 || e.date.compareTo(to) > 0) continue;
    if (groups.containsKey(groupKey(e))) continue;
    pace[e.category] = (pace[e.category] ?? 0) + e.amount;
  }
  pace.updateAll((_, v) => v / windowDays);
  pace.removeWhere((_, v) => v <= 0);

  return Forecast(
    learning: false,
    learningUntil: null,
    month: month,
    lastDay: lastDay,
    daysLeft: lastDay - today.day,
    hasMoneyIn: all.any((e) => e.direction == Direction.moneyIn),
    inSoFar: inSoFar,
    outSoFar: outSoFar,
    outSoFarByType: byType,
    toCome: toCome,
    dailyPace: Map.fromEntries(pace.entries.toList()..sort((a, b) => b.value.compareTo(a.value))),
  );
}
