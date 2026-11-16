import 'package:flutter_test/flutter_test.dart';
import 'package:kira/data/csv.dart';
import 'package:kira/models.dart';

void main() {
  test('CSV has an In/Out column and positive amounts, oldest first', () {
    final csv = expensesCsv(const [
      Expense(id: 'a', amount: 12.5, item: 'Kopi', category: 'food', payment: 'cash',
          date: '2026-11-02', createdAt: 2),
      Expense(id: 'b', amount: 4500, item: 'Gaji', category: 'salary', payment: 'bank',
          date: '2026-11-01', createdAt: 1, direction: Direction.moneyIn),
    ]);
    final lines = csv.split('\n');
    expect(lines[0], 'Date,Type,Item,Category,Paid with / received in,Amount (RM),Source,App');
    expect(lines[1], startsWith('2026-11-01,In,'));
    expect(lines[1], contains('"Salary"'));
    expect(lines[1], contains(',4500.00,'));
    expect(lines[2], startsWith('2026-11-02,Out,"Kopi","Food & drinks"'));
    expect(lines[2], contains(',12.50,'));
  });
}
