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

    test('a name used more than twice in a month is everyday spending, not a monthly payment', () {
      final g = repeatingGroups([
        for (final d in ['2026-09-01', '2026-09-02', '2026-09-15', '2026-10-01', '2026-10-03'])
          rec(12, 'transport', d, item: 'Grab'),
      ], '2026-11');
      expect(g, isEmpty);
    });

    test('a payment that comes twice a month keeps its second day', () {
      final g = repeatingGroups([
        rec(300, 'family', '2026-09-01', item: 'Mama'),
        rec(250, 'family', '2026-09-15', item: 'Mama'),
        rec(300, 'family', '2026-10-02', item: 'Mama'),
        rec(250, 'family', '2026-10-16', item: 'Mama'),
      ], '2026-11');
      final item = g.values.single;
      expect(item.times, 2);
      expect(item.day, 2); // median of 1 and 2 rounds up
      expect(item.laterDay, 16); // median of 15 and 16 rounds up
    });

    test("a day past the month's end is clamped", () {
      final g = repeatingGroups([
        rec(80, 'bills', '2026-12-31', item: 'Unifi'),
        rec(80, 'bills', '2027-01-31', item: 'Unifi'),
      ], '2027-02');
      expect(g.values.single.day, 28);
    });
  });

  group('forecast', () {
    final today = DateTime(2026, 11, 20);

    List<Expense> month() => [
          rec(210, 'insurance', '2026-09-25', item: 'Great Eastern'),
          rec(210, 'insurance', '2026-10-24', item: 'Great Eastern'),
          inRec(4600, 'salary', '2026-09-28', item: 'Gaji'),
          inRec(4600, 'salary', '2026-10-28', item: 'Gaji'),
          rec(280, 'food', '2026-10-01', item: 'lunch'),
          rec(280, 'food', '2026-11-05', item: 'lunch'),
          rec(350, 'shopping', '2026-11-02', item: 'laptop'),
          rec(20, 'food', '2026-11-20', item: 'teh'),
        ];

    test('learning until 14 days of records', () {
      final early = forecast([rec(10, 'food', '2026-11-10')], today);
      expect(early.learning, isTrue);
      expect(early.learningUntil, '2026-11-24');
      expect(forecast([rec(10, 'food', '2026-11-06')], today).learning, isFalse);
      final none = forecast([], today);
      expect(none.learning, isTrue);
      expect(none.learningUntil, isNull);
    });

    test('adds up so far, still to come and the everyday pace', () {
      final f = forecast(month(), today);
      expect(f.learning, isFalse);
      expect(f.month, '2026-11');
      expect(f.lastDay, 30);
      expect(f.daysLeft, 10);
      expect(f.outSoFar, 650);
      expect(f.inSoFar, 0);
      // 560 of food over the 56 days 25 Sep to 19 Nov; the laptop (over RM 300), the repeating
      // insurance and today's teh are left out.
      expect(f.dailyPace, {'food': 10.0});
      expect(f.toCome.map((e) => (e.name, e.day, e.amount, e.direction)).toList(), [
        ('Great Eastern', 25, 210.0, Direction.moneyOut),
        ('Gaji', 28, 4600.0, Direction.moneyIn),
      ]);
      expect(f.expectedOut, 960);
      expect(f.expectedIn, 4600);
      expect(f.left, 3640);
      expect(f.likelyFor('food'), 400);
      expect(f.likelyFor('insurance'), 210);
      expect(f.likelyFor('shopping'), 350);
      expect(f.hasMoneyIn, isTrue);
    });

    test('a repeating payment already made this month is not still to come', () {
      final f = forecast([...month(), rec(210, 'insurance', '2026-11-21', item: 'Great Eastern')], today);
      expect(f.toCome.map((e) => e.name), ['Gaji']);
      expect(f.outSoFar, 860);
    });

    test('a payment that comes twice a month is still to come after the first', () {
      final mama = [
        rec(300, 'family', '2026-09-01', item: 'Mama'),
        rec(250, 'family', '2026-09-15', item: 'Mama'),
        rec(300, 'family', '2026-10-01', item: 'Mama'),
        rec(250, 'family', '2026-10-15', item: 'Mama'),
      ];
      final f = forecast([...month(), ...mama, rec(300, 'family', '2026-11-01', item: 'Mama')], today);
      final rest = f.toCome.where((e) => e.name == 'Mama').single;
      expect((rest.day, rest.amount), (15, 250.0));
      expect(f.likelyFor('family'), 550);

      final both = forecast([...month(), ...mama, rec(300, 'family', '2026-11-01', item: 'Mama'),
          rec(250, 'family', '2026-11-15', item: 'Mama')], today);
      expect(both.toCome.map((e) => e.name), isNot(contains('Mama')));
    });

    test('everyday spending under one name counts in the pace', () {
      final grab = [
        for (var d = DateTime(2026, 9, 1); d.isBefore(DateTime(2026, 11, 20)); d = d.add(const Duration(days: 1)))
          rec(10, 'transport', isoDay(d), item: 'Grab'),
      ];
      final f = forecast([...month(), ...grab], today);
      expect(f.dailyPace['transport'], closeTo(10, 1e-9));
      expect(f.toCome.map((e) => e.name), ['Great Eastern', 'Gaji']);
    });

    test('the last day of the month has no days left', () {
      final f = forecast(month(), DateTime(2026, 11, 30));
      expect(f.daysLeft, 0);
      expect(f.expectedOut, 650 + 210);
    });

    test('a short window starts at the first record', () {
      final f = forecast([rec(140, 'food', '2026-11-01')], today);
      expect(f.dailyPace['food'], closeTo(140 / 19, 1e-9));
    });

    test('short only when it rounds to at least RM 10 short', () {
      Forecast at(double out) => Forecast(
            learning: false, learningUntil: null, month: '2026-11', lastDay: 30, daysLeft: 0, hasMoneyIn: true,
            inSoFar: 100, outSoFar: out, outSoFarByType: const {}, toCome: const [], dailyPace: const {},
          );
      expect(at(104.9).short, isFalse); // "about RM 0" is not short
      expect(at(105).short, isTrue); // "about RM 10 short"
      expect(at(90).short, isFalse);
    });

    test('no money in ever', () {
      expect(forecast(month().where((e) => e.direction == Direction.moneyOut).toList(), today).hasMoneyIn, isFalse);
    });
  });
}
