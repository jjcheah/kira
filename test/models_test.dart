import 'package:flutter_test/flutter_test.dart';
import 'package:kira/models.dart';

void main() {
  PendingItem pending(String category) => PendingItem.fromJson({
        'id': 'a',
        'amount': 50,
        'item': 'Ahmad',
        'category': category,
        'suggested': category,
        'payment': 'bank',
        'date': '2026-11-15',
        'source': 'notification',
        'capturedAt': 1,
      });

  test('type lists', () {
    expect(spendingCategories.map((c) => c.key), [
      'food', 'transport', 'groceries', 'shopping', 'bills', 'fun', 'health',
      'family', 'education', 'insurance', 'other',
    ]);
    expect(incomeCategories.map((c) => c.key), ['salary', 'side', 'refund', 'from_others', 'other_in']);
    expect(categoryOf('salary').label, 'Salary');
    expect(categoryOf('insurance').label, 'Insurance / takaful');
    expect(categoryOf('nope').key, 'other');
    expect(directionOfCategory('refund'), Direction.moneyIn);
    expect(directionOfCategory('food'), Direction.moneyOut);
  });

  test('pending items saved before this change read as money out', () {
    final p = PendingItem.fromJson({
      'id': 'a', 'amount': 5, 'item': 'Kopi', 'category': 'food', 'suggested': 'food',
      'payment': 'cash', 'date': '2026-11-15', 'source': 'quick', 'capturedAt': 1,
    });
    expect(p.direction, Direction.moneyOut);
    final back = PendingItem.fromJson((p..direction = Direction.moneyIn).toJson());
    expect(back.direction, Direction.moneyIn);
  });

  test('expense rows keep their direction', () {
    const e = Expense(
      id: 'x', amount: 4500, item: 'Gaji', category: 'salary', payment: 'bank',
      date: '2026-11-01', createdAt: 1, direction: Direction.moneyIn,
    );
    expect(e.toRow()['direction'], 'in');
    expect(Expense.fromRow(e.toRow()).direction, Direction.moneyIn);
    final old = Map<String, Object?>.of(e.toRow())..remove('direction');
    expect(Expense.fromRow(old).direction, Direction.moneyOut);
  });

  test('switching direction always leaves a type from the new list', () {
    final p = pending('food');
    p.switchDirection(Direction.moneyIn, 'food');
    expect((p.direction, p.category), (Direction.moneyIn, 'other_in'));
    p.switchDirection(Direction.moneyIn, 'from_others');
    expect(p.category, 'from_others');
    p.switchDirection(Direction.moneyOut, 'salary');
    expect((p.direction, p.category), (Direction.moneyOut, 'food'));
  });

  test('switching out and back in returns to the type Kira first suggested', () {
    final p = pending('from_others');
    p.switchDirection(Direction.moneyOut, 'other');
    expect((p.direction, p.category), (Direction.moneyOut, 'other'));
    p.switchDirection(Direction.moneyIn, 'other_in');
    expect((p.direction, p.category), (Direction.moneyIn, 'from_others'));
  });
}
