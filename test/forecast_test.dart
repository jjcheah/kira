import 'package:flutter_test/flutter_test.dart';
import 'package:kira/models.dart';
import 'package:kira/state/forecast.dart';
import 'package:kira/util.dart';

var _n = 0;
Expense rec(double amount, String category, String date, {String? item, Direction dir = Direction.moneyOut}) => Expense(
      id: 'f${_n++}', amount: amount, item: item ?? category, category: category, payment: 'cash',
      date: date, createdAt: _n, direction: dir,
    );

Expense inRec(double amount, String category, String date, {String? item}) =>
    rec(amount, category, date, item: item, dir: Direction.moneyIn);

void main() {
  test('helpers round and name days', () {
    expect(aboutMoney(3643.2), 'RM 3,640');
    expect(aboutMoney(-204), 'RM 200');
    expect(roughMoney(28.4), 'RM 28');
    expect([1, 2, 3, 4, 11, 12, 13, 21, 22, 23, 28, 30, 31].map(ordinalDay).toList(),
        ['1st', '2nd', '3rd', '4th', '11th', '12th', '13th', '21st', '22nd', '23rd', '28th', '30th', '31st']);
  });

  group('repeating groups', () {
    test('a payment in 2 of the last 3 months near the same day repeats', () {
      final g = repeatingGroups([
        rec(210, 'insurance', '2026-09-25', item: 'Great Eastern'),
        rec(210, 'insurance', '2026-10-24', item: 'Great Eastern'),
      ], '2026-11');
      expect(g.length, 1);
      final item = g.values.single;
      expect(item.name, 'Great Eastern');
      expect(item.amount, 210);
      expect(item.day, 25); // median 24.5 rounds up
      expect(item.category, 'insurance');
      expect(item.direction, Direction.moneyOut);
    });

    test('one month, far-apart days, or too old is not repeating', () {
      Expense ge(String date) => rec(210, 'insurance', date, item: 'Great Eastern');
      expect(repeatingGroups([ge('2026-10-24')], '2026-11'), isEmpty);
      expect(repeatingGroups([ge('2026-09-05'), ge('2026-10-25')], '2026-11'), isEmpty);
      expect(repeatingGroups([ge('2026-07-25'), ge('2026-10-25')], '2026-11'), isEmpty);
      expect(repeatingGroups([ge('2026-08-25'), ge('2026-10-25')], '2026-11').length, 1);
    });

    test('names differing in case and spaces are one group, named by the latest', () {
      final g = repeatingGroups([
        rec(45, 'fun', '2026-09-10', item: 'Netflix '),
        rec(45, 'fun', '2026-10-11', item: 'netflix'),
      ], '2026-11');
      expect(g.values.single.name, 'netflix');
    });

    test('salary is one group whatever its name', () {
      final g = repeatingGroups([
        inRec(4600, 'salary', '2026-09-28', item: 'Gaji Sept'),
        inRec(4600, 'salary', '2026-10-28', item: 'salary oct'),
      ], '2026-11');
      final item = g.values.single;
      expect(item.direction, Direction.moneyIn);
      expect(item.day, 28);
      expect(item.amount, 4600);
    });

    test("two payments in one month count as that month's sum", () {
      final g = repeatingGroups([
        rec(300, 'family', '2026-09-01', item: 'Mama'),
        rec(300, 'family', '2026-09-03', item: 'Mama'),
        rec(500, 'family', '2026-10-02', item: 'Mama'),
      ], '2026-11');
      expect(g.values.single.amount, 550);
    });

    test("a day past the month's end is clamped", () {
      final g = repeatingGroups([
        rec(80, 'bills', '2026-12-31', item: 'Unifi'),
        rec(80, 'bills', '2027-01-31', item: 'Unifi'),
      ], '2027-02');
      expect(g.values.single.day, 28);
    });
  });
}
