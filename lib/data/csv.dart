import '../models.dart';

/// Records as CSV, oldest first. Amounts stay positive; the Type column says In or Out.
String expensesCsv(List<Expense> list) {
  final sorted = list.toList()..sort((a, b) => a.date.compareTo(b.date));
  String q(String s) => '"${s.replaceAll('"', '""')}"';
  return [
    'Date,Type,Item,Category,Paid with / received in,Amount (RM),Source,App',
    for (final e in sorted)
      [
        e.date,
        e.direction == Direction.moneyIn ? 'In' : 'Out',
        q(e.item),
        q(categoryOf(e.category).label),
        q(paymentLabel(e.payment)),
        e.amount.toStringAsFixed(2),
        e.source.name,
        q(e.app ?? ''),
      ].join(','),
  ].join('\n');
}
