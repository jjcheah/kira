import '../models.dart';
import '../util.dart';

/// Money in, money out and what is left, for one set of records (usually a month).
class MonthTotals {
  final double moneyIn;
  final double moneyOut;
  final int inCount;
  final int outCount;

  /// Type key -> total, largest first.
  final Map<String, double> outByType;
  final Map<String, double> inByType;

  const MonthTotals({
    required this.moneyIn,
    required this.moneyOut,
    required this.inCount,
    required this.outCount,
    required this.outByType,
    required this.inByType,
  });

  double get left => moneyIn - moneyOut;
  bool get isEmpty => inCount == 0 && outCount == 0;
}

/// What is left, written like the Out line when negative: "− RM 100.00".
String leftText(double left) => left <= -0.005 ? '− ${money(-left)}' : money(left.abs() < 0.005 ? 0 : left);

MonthTotals monthTotals(Iterable<Expense> list) {
  var moneyIn = 0.0, moneyOut = 0.0;
  var inCount = 0, outCount = 0;
  final outBy = <String, double>{}, inBy = <String, double>{};
  for (final e in list) {
    if (e.direction == Direction.moneyIn) {
      moneyIn += e.amount;
      inCount++;
      inBy[e.category] = (inBy[e.category] ?? 0) + e.amount;
    } else {
      moneyOut += e.amount;
      outCount++;
      outBy[e.category] = (outBy[e.category] ?? 0) + e.amount;
    }
  }
  Map<String, double> sorted(Map<String, double> m) =>
      Map.fromEntries(m.entries.toList()..sort((a, b) => b.value.compareTo(a.value)));
  return MonthTotals(
    moneyIn: moneyIn,
    moneyOut: moneyOut,
    inCount: inCount,
    outCount: outCount,
    outByType: sorted(outBy),
    inByType: sorted(inBy),
  );
}

/// "Spent RM 210.00 less than October", or null when the month before has no spending.
String? spendingComparison(MonthTotals now, MonthTotals previous, String prevName) {
  if (previous.outCount == 0) return null;
  final d = now.moneyOut - previous.moneyOut;
  if (d.abs() < 0.005) return 'Spent the same as $prevName';
  return 'Spent ${money(d.abs())} ${d < 0 ? 'less' : 'more'} than $prevName';
}
