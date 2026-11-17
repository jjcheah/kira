import 'package:flutter_test/flutter_test.dart';
import 'package:kira/models.dart';
import 'package:kira/state/spending_stats.dart';

var _n = 0;
Expense spent(double amount, String category, String date, {Direction dir = Direction.moneyOut}) => Expense(
      id: 'e${_n++}', amount: amount, item: category, category: category, payment: 'cash',
      date: date, createdAt: _n, direction: dir,
    );

void main() {
  test('months run from the first spending to this month, oldest first, gaps are zero', () {
    final s = spendingStats([
      spent(100, 'food', '2026-09-03'),
      spent(4500, 'salary', '2026-07-01', dir: Direction.moneyIn), // money in does not start the range
      spent(40, 'transport', '2026-11-02'),
    ], '2026-11');
    expect(s.months, ['2026-09', '2026-10', '2026-11']);
    expect(s.byMonth['2026-10']!.moneyOut, 0);
    expect(s.byMonth['2026-09']!.moneyOut, 100);
    expect(s.hasEarlier, isFalse);
  });

  test('only the last 6 months unless more are asked for', () {
    final all = [spent(10, 'food', '2026-01-05'), spent(20, 'food', '2026-11-05')];
    final s = spendingStats(all, '2026-11');
    expect(s.months, ['2026-06', '2026-07', '2026-08', '2026-09', '2026-10', '2026-11']);
    expect(s.hasEarlier, isTrue);
    final more = spendingStats(all, '2026-11', months: 12);
    expect(more.months.first, '2026-01');
    expect(more.hasEarlier, isFalse);
  });

  test('a year boundary is crossed correctly', () {
    final s = spendingStats([spent(10, 'food', '2025-12-31'), spent(5, 'food', '2026-01-01')], '2026-01');
    expect(s.months, ['2025-12', '2026-01']);
  });

  test('money in is left out of every figure', () {
    final s = spendingStats([
      spent(30, 'food', '2026-11-01'),
      spent(4500, 'salary', '2026-11-01', dir: Direction.moneyIn),
    ], '2026-11');
    expect(s.byMonth['2026-11']!.moneyOut, 30);
    expect(s.byMonth['2026-11']!.inByType, isEmpty);
  });

  test('the average leaves out this month and counts months a type was zero', () {
    final s = spendingStats([
      spent(100, 'food', '2026-09-03'),
      spent(60, 'transport', '2026-09-04'),
      spent(200, 'food', '2026-10-03'),
      spent(999, 'food', '2026-11-03'), // this month, still running
    ], '2026-11');
    expect(s.average, 180); // (160 + 200) / 2
    expect(s.typeAverage, {'food': 150.0, 'transport': 30.0});
  });

  test('no average until there is a complete month', () {
    final s = spendingStats([spent(10, 'food', '2026-11-03')], '2026-11');
    expect(s.average, isNull);
    expect(s.typeAverage, isEmpty);
  });

  test('nothing spent yet', () {
    final s = spendingStats([spent(4500, 'salary', '2026-11-01', dir: Direction.moneyIn)], '2026-11');
    expect(s.months, isEmpty);
  });

  test('a type in this month shows its usual amount, not a misleading half-month difference', () {
    expect(typeNote(44.60, 446, current: true), (text: 'Usually RM 446.00 a month', more: false));
    expect(typeNote(500, 446, current: true), (text: 'Already RM 54.00 over a usual month', more: true));
    expect(typeNote(12.50, 0, current: true), isNull); // nothing to compare with
    expect(typeNote(10, null, current: true), isNull);
  });

  test('a past month says how a type compares with usual', () {
    expect(typeNote(480, 420, current: false), (text: 'RM 60.00 more than usual', more: true));
    expect(typeNote(290, 310, current: false), (text: 'RM 20.00 less than usual', more: false));
    expect(typeNote(310.001, 310, current: false), (text: 'Same as usual', more: false));
    expect(typeNote(10, 0, current: false), (text: 'RM 10.00 more than usual', more: true));
    expect(typeNote(10, null, current: false), isNull);
  });

  test('this month says what a type is likely to reach', () {
    expect(typeNote(300, 600, current: true, likely: 640, lastDay: 30), (text: 'Likely about RM 640 by the 30th', more: true));
    expect(typeNote(300, 600, current: true, likely: 590, lastDay: 30), (text: 'Likely about RM 590 by the 30th', more: false));
    expect(typeNote(700, 600, current: true, likely: 900, lastDay: 30), (text: 'Already RM 100.00 over a usual month', more: true));
    expect(typeNote(12.5, null, current: true, likely: 40, lastDay: 31), (text: 'Likely about RM 40 by the 31st', more: false));
    expect(typeNote(12.5, 0, current: true, likely: 40, lastDay: 30), (text: 'Likely about RM 40 by the 30th', more: false));
  });
}
