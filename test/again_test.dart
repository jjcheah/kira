import 'package:flutter_test/flutter_test.dart';
import 'package:kira/models.dart';
import 'package:kira/state/again.dart';

var _n = 0;
Expense rec(String item, double amount, String date, {Direction dir = Direction.moneyOut}) => Expense(
      id: 'e${_n++}', amount: amount, item: item, category: 'food', payment: 'cash',
      date: date, createdAt: _n, direction: dir,
    );

void main() {
  final now = DateTime(2026, 11, 26);

  test('most frequent first, each with what it cost last time', () {
    final list = [
      rec('Grab', 6.30, '2026-11-20'),
      rec('Kopi', 4.50, '2026-11-21'),
      rec('grab', 7.10, '2026-11-25'),
      rec('Grab', 6.30, '2026-11-10'),
      rec('Kopi', 4.00, '2026-11-01'),
      rec("McDonald's", 13.80, '2026-11-24'),
      rec("McDonald's", 12.90, '2026-11-12'),
    ];
    final got = againChoices(list, now);
    expect(got.map((e) => (e.item, e.amount)), [('grab', 7.10), ("McDonald's", 13.80), ('Kopi', 4.50)],
        reason: 'Grab 3 times; McDonald\'s and Kopi twice each, McDonald\'s more recently');
  });

  test('one-off records, money in and old records are left out', () {
    final list = [
      rec('Laptop', 3000, '2026-11-20'),
      rec('Salary', 4600, '2026-11-25', dir: Direction.moneyIn),
      rec('Salary', 4600, '2026-10-25', dir: Direction.moneyIn),
      rec('Durian', 40, '2026-08-01'),
      rec('Durian', 40, '2026-08-02'),
    ];
    expect(againChoices(list, now), isEmpty);
  });

  test('at most three', () {
    final list = [
      for (final name in ['A', 'B', 'C', 'D']) ...[rec(name, 1, '2026-11-20'), rec(name, 1, '2026-11-21')],
    ];
    expect(againChoices(list, now), hasLength(3));
  });
}
