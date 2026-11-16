import 'package:flutter_test/flutter_test.dart';
import 'package:kira/models.dart';
import 'package:kira/state/month_totals.dart';

var _n = 0;
Expense rec(double amount, String category, Direction dir, {String date = '2026-11-02'}) => Expense(
      id: 'e${_n++}', amount: amount, item: category, category: category, payment: 'cash',
      date: date, createdAt: _n, direction: dir,
    );

void main() {
  final t = monthTotals([
    rec(4500, 'salary', Direction.moneyIn),
    rec(12.5, 'food', Direction.moneyOut),
    rec(30, 'food', Direction.moneyOut),
  ]);

  test('in, out and left', () {
    expect((t.moneyIn, t.moneyOut, t.left, t.inCount, t.outCount), (4500.0, 42.5, 4457.5, 1, 2));
    expect(t.outByType, {'food': 42.5});
    expect(t.inByType, {'salary': 4500.0});
  });

  test('left can be negative', () {
    expect(monthTotals([rec(100, 'food', Direction.moneyOut)]).left, -100);
  });

  test('a month with only money in', () {
    final onlyIn = monthTotals([rec(20, 'refund', Direction.moneyIn)]);
    expect((onlyIn.moneyOut, onlyIn.left), (0.0, 20.0));
    expect(onlyIn.outByType, isEmpty);
  });

  test('types are listed largest first', () {
    final m = monthTotals([
      rec(5, 'food', Direction.moneyOut),
      rec(50, 'transport', Direction.moneyOut),
      rec(20, 'food', Direction.moneyOut),
    ]);
    expect(m.outByType.keys, ['transport', 'food']);
  });

  test('comparison with the month before', () {
    expect(spendingComparison(t, monthTotals([]), 'October'), isNull);
    expect(spendingComparison(t, monthTotals([rec(252.5, 'food', Direction.moneyOut)]), 'October'),
        'Spent RM 210.00 less than October');
    expect(spendingComparison(t, monthTotals([rec(2.5, 'food', Direction.moneyOut)]), 'October'),
        'Spent RM 40.00 more than October');
    expect(spendingComparison(t, monthTotals([rec(42.5, 'food', Direction.moneyOut)]), 'October'),
        'Spent the same as October');
    // A month before with only money in has no spending to compare with.
    expect(spendingComparison(t, monthTotals([rec(4500, 'salary', Direction.moneyIn)]), 'October'), isNull);
  });

  test('left reads like the out line when it is negative', () {
    expect(leftText(-100), '− RM 100.00');
    expect(leftText(4493.4), 'RM 4,493.40');
    expect(leftText(-0.001), 'RM 0.00');
  });
}
