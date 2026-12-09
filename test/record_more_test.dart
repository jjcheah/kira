// The design proposals on real screens: Again, Add money in, Today, the History bar,
// Stats by day, and sorting Other.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/main.dart';
import 'package:kira/models.dart';
import 'package:kira/state/app_state.dart';
import 'package:kira/ui/quick_entry_bar.dart';
import 'package:kira/ui/sort_other_screen.dart';
import 'package:kira/util.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers.dart';

void main() {
  setUpAll(() {
    setUpTestEnv();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  final now = DateTime.now();
  final today = isoDay(now);
  String daysAgo(int n) => isoDay(now.subtract(Duration(days: n)));
  var n = 0;

  Future<AppState> start(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final s = (await tester.runAsync(() => freshState(prefs: const {'onboarded': true})))!;
    await tester.pumpWidget(KiraApp(state: s));
    await tester.pumpAndSettle();
    return s;
  }

  Future<void> add(WidgetTester tester, AppState s, List<Expense> records) async {
    await tester.runAsync(() async {
      for (final e in records) {
        await s.restoreExpense(e);
      }
    });
    await tester.pumpAndSettle();
  }

  Expense rec(String item, double amount, String date,
          {String category = 'food', Direction dir = Direction.moneyOut, Source source = Source.quick}) =>
      Expense(
        id: 'r${n++}', amount: amount, item: item, category: category, payment: 'tng', date: date,
        createdAt: n, direction: dir, source: source,
      );

  Finder entryField() => find.descendant(of: find.byType(QuickEntryBar), matching: find.byType(TextField));

  testWidgets('Again: the most frequent spends, one tap puts one in To confirm for today', (tester) async {
    final s = await start(tester);
    await add(tester, s, [
      rec('Grab', 6.30, daysAgo(1), category: 'transport'),
      rec('Grab', 7.10, daysAgo(3), category: 'transport'),
      rec('Grab', 6.30, daysAgo(5), category: 'transport'),
      rec('Kopi', 4.50, daysAgo(2)),
      rec('Kopi', 4.50, daysAgo(4)),
      rec('Laptop', 3000, daysAgo(2), category: 'shopping'),
    ]);
    final again = find.byKey(const ValueKey('again'));
    expect(again, findsOneWidget);
    expect(find.descendant(of: again, matching: find.text('Grab')), findsOneWidget);
    expect(find.descendant(of: again, matching: find.text('6.30')), findsOneWidget, reason: 'what it cost last time');
    expect(find.descendant(of: again, matching: find.text('Kopi')), findsOneWidget);
    expect(find.descendant(of: again, matching: find.text('Laptop')), findsNothing, reason: 'bought once');

    await tester.tap(find.descendant(of: again, matching: find.text('Grab')));
    await tester.pumpAndSettle();
    final p = s.pending.single;
    expect((p.item, p.amount, p.category, p.payment, p.date), ('Grab', 6.30, 'transport', 'tng', today));
    expect(find.text('To confirm'), findsOneWidget);
  });

  testWidgets('a new person sees examples, not Again', (tester) async {
    final s = await start(tester);
    await add(tester, s, [rec('Kopi', 4.50, daysAgo(1)), rec('Kopi', 4.50, daysAgo(2))]);
    expect(find.byKey(const ValueKey('again')), findsNothing);
    expect(find.text('Several at once? Separate with commas.'), findsOneWidget);
  });

  testWidgets('Add money in: the box starts with salary, the kinds swap the word, then it is saved as money in',
      (tester) async {
    final s = await start(tester);
    await add(tester, s, [rec('Kopi', 4.50, today)]);
    await tester.tap(find.byKey(const ValueKey('add-money-in')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('money-in-kinds')), findsOneWidget);
    expect(tester.widget<TextField>(entryField()).controller!.text, 'salary ');
    expect(find.textContaining('Now the amount, like'), findsOneWidget);

    await tester.tap(find.text('Side income'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(entryField()).controller!.text, 'side income ');

    await tester.tap(find.text('Salary'));
    await tester.pumpAndSettle();
    await tester.enterText(entryField(), 'salary 4600');
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    final p = s.pending.single;
    expect((p.amount, p.direction), (4600.0, Direction.moneyIn));
    expect(find.byKey(const ValueKey('money-in-kinds')), findsNothing, reason: 'back to the usual bar');
  });

  testWidgets('Add money in, then leaving the box empty-handed, goes back to the usual bar', (tester) async {
    await start(tester);
    await tester.tap(find.byKey(const ValueKey('add-money-in')));
    await tester.pumpAndSettle();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('money-in-kinds')), findsNothing);
    expect(tester.widget<TextField>(entryField()).controller!.text, isEmpty);
  });

  testWidgets('Today: what was saved today, newest first, below To confirm', (tester) async {
    final s = await start(tester);
    expect(find.byKey(const ValueKey('today')), findsNothing);
    await add(tester, s, [rec('Kopi', 4.50, today), rec('Nasi lemak', 5, today), rec('Old', 9, daysAgo(1))]);
    final todayList = find.byKey(const ValueKey('today'));
    expect(find.descendant(of: todayList, matching: find.textContaining('Today, ')), findsOneWidget);
    expect(find.descendant(of: todayList, matching: find.text('9.50')), findsOneWidget, reason: 'the day total');
    expect(find.descendant(of: todayList, matching: find.text('Old')), findsNothing);
    final first = tester.getTopLeft(find.descendant(of: todayList, matching: find.text('Nasi lemak')));
    final second = tester.getTopLeft(find.descendant(of: todayList, matching: find.text('Kopi')));
    expect(first.dy, lessThan(second.dy));
  });

  testWidgets('History: one bar for money in, and the bolt explained when a record came from a notification',
      (tester) async {
    final s = await start(tester);
    await add(tester, s, [rec('Kopi', 4.50, today)]);
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('month-bar')), findsNothing, reason: 'no money in yet');
    expect(find.byKey(const ValueKey('bolt-note')), findsNothing);

    await add(tester, s, [
      rec('Salary', 1000, today, category: 'salary', dir: Direction.moneyIn),
      rec('Grab', 250, today, category: 'transport', source: Source.notification),
    ]);
    expect(
      tester.getSemantics(find.byKey(const ValueKey('month-bar'))),
      matchesSemantics(label: 'Spent 25 percent of what came in'),
    );
    // Both parts are drawn at the bar's full height, about a quarter and three quarters wide.
    final parts = find.descendant(of: find.byKey(const ValueKey('month-bar')), matching: find.byType(DecoratedBox));
    final sizes = [for (final e in parts.evaluate()) (e.renderObject! as RenderBox).size];
    expect(sizes.map((z) => z.height), [10, 10]);
    expect(sizes[0].width / (sizes[0].width + sizes[1].width), closeTo(0.25, 0.01));
    expect(find.byKey(const ValueKey('bolt-note')), findsOneWidget);
  });

  testWidgets('Stats: by day in the first month, Other last with a way to sort it', (tester) async {
    final s = await start(tester);
    await add(tester, s, [
      rec('Kopi', 4.50, today),
      rec('Something', 80, today, category: 'other'),
      rec('Thing', 20, today, category: 'other'),
    ]);
    await tester.tap(find.text('Stats'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('stats-days')), findsOneWidget);
    expect(find.text('Each day'), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('stats-day-picked')), matching: find.text('RM 104.50')),
        findsOneWidget, reason: 'today is picked to start');
    if (now.day > 1) {
      await tester.tap(find.byKey(const ValueKey('day-1')));
      await tester.pumpAndSettle();
      expect(find.descendant(of: find.byKey(const ValueKey('stats-day-picked')), matching: find.text('Nothing spent')),
          findsOneWidget);
    }

    // Other is the largest, yet comes last.
    expect(tester.getTopLeft(find.text('Food & drinks')).dy, lessThan(tester.getTopLeft(find.text('Other')).dy));
    await tester.ensureVisible(find.byKey(const ValueKey('sort-other')));
    expect(find.text('Sort 2 records'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('sort-other')));
    await tester.pumpAndSettle();
    expect(find.byType(SortOtherScreen), findsOneWidget);
  });

  testWidgets('Sort Other: a tap gives a type and Kira learns the name; tap again to undo; More has the rest',
      (tester) async {
    final s = await start(tester);
    final a = rec('Mydin', 40, today, category: 'other');
    final b = rec('Kedai Ah Seng', 12, today, category: 'other');
    await add(tester, s, [a, b]);
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.push(MaterialPageRoute(builder: (_) => SortOtherScreen(month: monthKey(now))));
    await tester.pumpAndSettle();
    expect(find.text('0 of 2 sorted'), findsOneWidget);
    final first = tester.getTopLeft(find.text('Mydin')).dy;
    expect(first, lessThan(tester.getTopLeft(find.text('Kedai Ah Seng')).dy), reason: 'largest first');

    final card = find.byKey(ValueKey('sort-${a.id}'));
    await tester.tap(find.descendant(of: card, matching: find.text('Shopping')));
    await tester.pumpAndSettle();
    expect(s.expenses.firstWhere((e) => e.id == a.id).category, 'shopping');
    expect(s.learned['mydin'], 'shopping');
    expect(find.text('1 of 2 sorted'), findsOneWidget);
    expect(find.text('Mydin'), findsOneWidget, reason: 'a sorted record stays, dimmed');

    await tester.tap(find.descendant(of: card, matching: find.text('Shopping')));
    await tester.pumpAndSettle();
    expect(s.expenses.firstWhere((e) => e.id == a.id).category, 'other');

    final other = find.byKey(ValueKey('sort-${b.id}'));
    await tester.ensureVisible(find.descendant(of: other, matching: find.text('More')));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: other, matching: find.text('More')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Family'));
    await tester.pumpAndSettle();
    expect(s.expenses.firstWhere((e) => e.id == b.id).category, 'family');
    expect(find.descendant(of: other, matching: find.text('Family')), findsOneWidget, reason: 'More shows what was picked');

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.byType(SortOtherScreen), findsNothing);
  });
}
