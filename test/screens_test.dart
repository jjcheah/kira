// Taps through the real screens with a real database, the way a person would.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/ui/motion.dart';
import 'package:kira/main.dart';
import 'package:kira/models.dart';
import 'package:kira/state/app_state.dart';
import 'package:intl/intl.dart';
import 'package:kira/ui/kira_theme.dart';
import 'package:kira/ui/quick_entry_bar.dart';
import 'package:kira/ui/settings_screen.dart';
import 'package:kira/util.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers.dart';

void main() {
  setUpAll(() {
    setUpTestEnv();
    // Runs database work in the test's own isolate so taps complete normally.
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  final today = isoDay(DateTime.now());

  String byMonthEnd() {
    final now = DateTime.now();
    // Day and month are held together by a non-breaking space so "30 Nov" never wraps apart.
    return 'By ${DateTime(now.year, now.month + 1, 0).day}\u00a0${DateFormat('MMM').format(now)}';
  }

  Future<AppState> start(WidgetTester tester, {FakeCapture? capture, Map<String, Object>? prefs}) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final s = (await tester.runAsync(() => freshState(capture: capture, prefs: prefs ?? const {'onboarded': true})))!;
    await tester.pumpWidget(KiraApp(state: s));
    await tester.pumpAndSettle();
    return s;
  }

  Finder settingsList() =>
      find.descendant(of: find.byType(SettingsScreen), matching: find.byType(Scrollable)).first;

  Finder entryField() => find.descendant(of: find.byType(QuickEntryBar), matching: find.byType(TextField));

  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(entryField(), text);
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
  }

  testWidgets('first launch shows onboarding, "Not now" opens the app', (tester) async {
    final cap = FakeCapture(enabled: false);
    final s = await start(tester, capture: cap, prefs: const {});
    expect(find.text('Record every ringgit in seconds.'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Turn on automatic capture'), 200);
    await tester.tap(find.text('Turn on automatic capture'));
    await tester.pumpAndSettle();
    expect(cap.settingsOpened, 1);
    expect(s.onboarded, isTrue);
    expect(entryField(), findsOneWidget);
    expect(find.text('Automatic capture is off'), findsOneWidget);
  });

  testWidgets('type an expense, confirm it, see it in the header', (tester) async {
    await start(tester);
    expect(find.byKey(const ValueKey('capture-pill')), findsOneWidget);

    await type(tester, 'nasi lemak 5');
    expect(find.text('To confirm'), findsOneWidget);
    expect(find.text('RM 5.00'), findsOneWidget);
    expect(find.text('Nasi lemak'), findsOneWidget);
    final spent = find.byKey(const ValueKey('spent-today'));
    expect(find.descendant(of: spent, matching: find.text('RM 0.00')), findsOneWidget);
    expect(find.descendant(of: spent, matching: find.text('5.00 more to confirm')), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Saved RM 5.00'), findsOneWidget);
    expect(find.text('To confirm'), findsNothing);
    final header = find.byKey(const ValueKey('record-header'));
    final month = DateFormat('MMMM').format(DateTime.now());
    expect(find.descendant(of: header, matching: find.text('Spent in $month')), findsOneWidget,
        reason: 'no money in yet, so nothing to be over');
    expect(find.descendant(of: spent, matching: find.text('RM 5.00')), findsOneWidget);
    expect(find.byKey(const ValueKey('waiting-today')), findsNothing);
  });

  testWidgets('a saved slip slides away before it is gone; with Remove animations on, it goes at once', (tester) async {
    await start(tester);
    await type(tester, 'nasi lemak 5');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    final slips = find.byKey(const ValueKey('slips'));
    expect(find.descendant(of: slips, matching: find.text('Nasi lemak')), findsOneWidget, reason: 'still sliding away');
    await tester.pumpAndSettle();
    expect(find.descendant(of: slips, matching: find.text('Nasi lemak')), findsNothing);
    expect(find.descendant(of: find.byKey(const ValueKey('today')), matching: find.text('Nasi lemak')), findsOneWidget,
        reason: 'saved, so it is in Today');

    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pump(const Duration(seconds: 5)); // let the "Saved" note go
    await tester.pumpAndSettle();
    await type(tester, 'teh tarik 3');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pump();
    await tester.pump();
    expect(find.descendant(of: find.byKey(const ValueKey('slips')), matching: find.text('Teh tarik')), findsNothing);
  });

  testWidgets('header with no money in: what was spent, no bars, and a hint; History leaves Left blank', (tester) async {
    final s = await start(tester);
    await tester.runAsync(() => s.restoreExpense(Expense(
        id: newId(), amount: 317.05, item: 'Groceries', category: 'groceries', payment: 'card', date: today, createdAt: 1)));
    await tester.pumpAndSettle();
    final header = find.byKey(const ValueKey('record-header'));
    final month = DateFormat('MMMM').format(DateTime.now());
    expect(find.descendant(of: header, matching: find.text('Spent in $month')), findsOneWidget);
    expect(find.textContaining('Over'), findsNothing);
    final amount = tester.widget<Text>(find.descendant(of: find.byKey(const ValueKey('left-amount')), matching: find.text('RM 317.05')));
    expect((amount.textSpan! as TextSpan).children!.first.style?.color, KiraColors.light.ink);
    expect(find.byKey(const ValueKey('header-bars')), findsNothing);
    expect(find.byKey(const ValueKey('add-money-in')), findsOneWidget);

    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(find.text('Over'), findsNothing);
    expect(find.text('Left'), findsOneWidget);
    expect(find.text('–'), findsOneWidget);
  });

  testWidgets('editing a payment card: the quick entry bar steps aside while the keyboard is up', (tester) async {
    await start(tester);
    await type(tester, 'nasi lemak 5');
    await tester.tap(find.text('Nasi lemak'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextField, 'Nasi lemak'));
    tester.view.viewInsets = const FakeViewPadding(bottom: 900);
    await tester.pumpAndSettle();
    expect(entryField(), findsNothing);

    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pumpAndSettle();
    expect(entryField(), findsOneWidget, reason: 'keyboard closed');
  });

  testWidgets('with large text on a narrow phone, the card amount gets its own full-width row', (tester) async {
    Rect amount() => tester.getRect(find.widgetWithText(TextField, '5.00'));
    Rect what() => tester.getRect(find.widgetWithText(TextField, 'Nasi lemak'));

    await start(tester);
    tester.view.physicalSize = const Size(1080, 2400); // 360 dp wide
    await type(tester, 'nasi lemak 5');
    await tester.tap(find.text('Nasi lemak'));
    await tester.pumpAndSettle();
    // Normal text: side by side.
    expect(amount().top, what().top);

    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    final list = find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(find.widgetWithText(TextField, 'Nasi lemak'), 200, scrollable: list);
    await tester.pumpAndSettle();
    expect(amount().bottom, lessThan(what().top));
    expect(amount().width, what().width);
  });

  testWidgets('example chip, editing the amount on the card, and Save all', (tester) async {
    final s = await start(tester);
    await tester.ensureVisible(find.widgetWithText(ActionChip, 'kopi 4.50, roti canai 2'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ActionChip, 'kopi 4.50, roti canai 2'));
    await tester.pumpAndSettle();
    expect(find.text('Save all 2'), findsOneWidget);

    // Newest card comes first, so the kopi card is further down.
    final list = find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(find.text('RM 4.50'), 200, scrollable: list);
    await tester.ensureVisible(find.text('RM 4.50'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('RM 4.50'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, '4.50'), '5.20');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Save all 2'), -200, scrollable: list);
    await tester.tap(find.text('Save all 2'));
    await tester.pumpAndSettle();
    expect(find.text('Saved 2 records'), findsOneWidget);
    expect(s.expenses.map((e) => e.amount).toSet(), {5.2, 2.0});
  });

  testWidgets('a note with no amount asks for one', (tester) async {
    await start(tester);
    await type(tester, 'something random');
    expect(find.widgetWithText(TextField, 'Amount'), findsOneWidget, reason: 'no amount, so the form is open');
    expect(find.text('Done editing'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(find.text('Add the amount first.'), findsOneWidget);
  });

  testWidgets('captured notifications show up flagged correctly', (tester) async {
    final cap = FakeCapture()
      ..post('my.com.tngdigital.ewallet', 'Payment successful', 'You have paid RM12.50 to ZUS Coffee Bangsar.')
      ..post('my.com.tngdigital.ewallet', 'Reload successful', 'You have reloaded RM50.00 into your eWallet.',
          at: DateTime.now().add(const Duration(seconds: 1)));
    final s = await start(tester, capture: cap);

    expect(find.text('To confirm'), findsOneWidget);
    expect(find.textContaining('top-up or a transfer'), findsOneWidget);
    expect(find.text('Not spending'), findsOneWidget);
    expect(find.text('Save anyway'), findsOneWidget);

    await tester.ensureVisible(find.text('Not spending'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Not spending'));
    await tester.pumpAndSettle();
    expect(s.pending, hasLength(1));
    expect(s.expenses, isEmpty, reason: 'the top-up is not counted');
    expect(find.text('ZUS Coffee Bangsar'), findsOneWidget);
    expect(find.textContaining("From Touch 'n Go, "), findsOneWidget);
    expect(find.text('Food & drinks'), findsOneWidget);

    await tester.tap(find.text('ZUS Coffee Bangsar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show notification'));
    await tester.pumpAndSettle();
    expect(find.textContaining("From Touch 'n Go notification"), findsOneWidget);
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(s.expenses.single.amount, 12.5);
  });

  testWidgets('a waiting payment is a short card; tap it to edit, Done editing to close', (tester) async {
    final s = await start(tester);
    await type(tester, 'nasi lemak 5');
    expect(find.byType(TextField), findsOneWidget, reason: 'only the note box; the card has no fields');
    expect(find.text('Food & drinks'), findsOneWidget);
    expect(find.text('Cash'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);

    await tester.tap(find.text('Nasi lemak'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, '5.00'), '6');
    await tester.ensureVisible(find.text('Done editing'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done editing'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, '6'), findsNothing);
    expect(find.text('RM 6.00'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(s.expenses.single.amount, 6.0);
  });

  testWidgets('money in shows green with a plus on the short card', (tester) async {
    await start(tester);
    await type(tester, 'gaji 4500');
    final amount = tester.widget<Text>(find.text('+ RM 4,500.00'));
    expect(amount.style?.color, KiraColors.light.moneyIn);
  });

  testWidgets('header: spent today and left this month; Spent today opens History', (tester) async {
    final s = await start(tester);
    expect(find.text('Spent today'), findsNothing, reason: 'nothing recorded yet');

    final now = DateTime.now();
    final lastMonth = monthKey(DateTime(now.year, now.month - 1));
    Expense rec(double amount, String category, String date) => Expense(
          id: newId(), amount: amount, item: category, category: category, payment: 'cash',
          date: date, createdAt: 1,
        );
    await tester.runAsync(() async {
      await s.restoreExpense(rec(12.50, 'food', today));
      await s.restoreExpense(rec(100, 'salary', today).copyWith(direction: Direction.moneyIn));
      await s.restoreExpense(rec(40, 'transport', '$lastMonth-01'));
    });
    await tester.pumpAndSettle();
    final header = find.byKey(const ValueKey('record-header'));
    final spent = find.byKey(const ValueKey('spent-today'));
    expect(find.descendant(of: spent, matching: find.text('Spent today')), findsOneWidget);
    expect(find.descendant(of: spent, matching: find.text('RM 12.50')), findsOneWidget);
    expect(find.descendant(of: header, matching: find.text('Left in ${DateFormat('MMMM').format(now)}')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('left-amount')), matching: find.text('RM 87.50')), findsOneWidget);
    expect(find.descendant(of: header, matching: find.text('+ 100.00')), findsOneWidget);
    expect(find.descendant(of: header, matching: find.text('12.50')), findsOneWidget);

    await tester.tap(spent);
    await tester.pumpAndSettle();
    expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 1);
  });

  testWidgets('header shows an overspent month in cili, and fits with large text', (tester) async {
    final s = await start(tester);
    tester.view.physicalSize = const Size(1080, 2400); // 360 dp wide
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.runAsync(() async {
      await s.restoreExpense(Expense(
          id: newId(), amount: 1000, item: 'Gaji', category: 'salary', payment: 'duitnow',
          date: today, createdAt: 1, direction: Direction.moneyIn,
        ));
      await s.restoreExpense(Expense(
          id: newId(), amount: 2234.56, item: 'Rent', category: 'bills', payment: 'duitnow',
          date: today, createdAt: 2,
        ));
    });
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final header = find.byKey(const ValueKey('record-header'));
    final month = DateFormat('MMMM').format(DateTime.now());
    expect(find.descendant(of: header, matching: find.text('Overspent in $month')), findsOneWidget);
    final left = tester.widget<Text>(find.descendant(of: find.byKey(const ValueKey('left-amount')), matching: find.text('RM 1,234.56')));
    expect((left.textSpan! as TextSpan).children!.first.style?.color, KiraColors.light.cili);
  });

  Future<void> seedHeader(WidgetTester tester, AppState s, List<(double, String, String, Direction)> today_) async {
    final now = DateTime.now();
    final lastMonth = monthKey(DateTime(now.year, now.month - 1));
    var n = 0;
    await tester.runAsync(() async {
      await s.restoreExpense(Expense(
          id: newId(), amount: 30, item: 'lunch', category: 'food', payment: 'cash', date: '$lastMonth-05', createdAt: n++));
      for (final (amount, item, category, dir) in today_) {
        await s.restoreExpense(Expense(
            id: newId(), amount: amount, item: item, category: category, payment: 'cash', date: today, createdAt: n++, direction: dir));
      }
    });
    await tester.pumpAndSettle();
  }

  String forecastText(WidgetTester tester) =>
      tester.widget<Text>(find.descendant(of: find.byKey(const ValueKey('forecast-line')), matching: find.byType(Text)).first)
          .textSpan!.toPlainText();

  testWidgets('header: the month-end forecast line opens Stats on this month', (tester) async {
    final s = await start(tester);
    await seedHeader(tester, s, [(5000, 'Gaji', 'salary', Direction.moneyIn)]);
    final line = forecastText(tester);
    expect(line, startsWith('${byMonthEnd()}: about RM '));
    expect(line, endsWith(' left'));

    final now = DateTime.now();
    final lastMonth = monthKey(DateTime(now.year, now.month - 1));
    await tester.tap(find.text('Stats'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('stats-month-$lastMonth')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('stats-likely')), findsNothing, reason: 'last month is picked');
    await tester.tap(find.text('Record'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('forecast-line')));
    await tester.pumpAndSettle();
    expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 2);
    expect(find.byKey(const ValueKey('stats-likely')), findsOneWidget, reason: 'this month again');
  });

  testWidgets('header: a short month is shown in coral, and wraps with large text', (tester) async {
    final s = await start(tester);
    tester.view.physicalSize = const Size(1080, 2400); // 360 dp wide
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await seedHeader(tester, s, [
      (10, 'Gaji', 'salary', Direction.moneyIn),
      (500, 'shoes', 'shopping', Direction.moneyOut),
    ]);
    expect(tester.takeException(), isNull);
    expect(forecastText(tester), endsWith(' short'));
    final rich = tester.widget<Text>(find.descendant(of: find.byKey(const ValueKey('forecast-line')), matching: find.byType(Text)).first);
    final short = (rich.textSpan! as TextSpan).children!.whereType<TextSpan>().last;
    expect(short.text, endsWith(' short'));
    expect(short.style?.color, KiraColors.light.cili);
  });

  testWidgets('header: the In, Out and Left labels stay apart with large text', (tester) async {
    final s = await start(tester);
    tester.view.physicalSize = const Size(1080, 2400); // 360 dp wide
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await seedHeader(tester, s, [(5000, 'Gaji', 'salary', Direction.moneyIn)]);
    expect(find.byKey(const ValueKey('header-bars')), findsOneWidget);
    final header = find.byKey(const ValueKey('record-header'));
    Rect label(String t) => tester.getRect(find.descendant(of: header, matching: find.text(t)));
    expect(label('Out').left - label('In').right, greaterThanOrEqualTo(4));
    expect(label('Left').left - label('Out').right, greaterThanOrEqualTo(4));
  });

  testWidgets('header: no forecast line while learning', (tester) async {
    final s = await start(tester);
    await tester.runAsync(() => s.restoreExpense(Expense(
        id: newId(), amount: 12.50, item: 'teh', category: 'food', payment: 'cash', date: today, createdAt: 1)));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('forecast-line')), findsNothing);
  });

  testWidgets('header: with no money in, the line says what will be spent', (tester) async {
    final s = await start(tester);
    await seedHeader(tester, s, []);
    expect(forecastText(tester), contains(': likely to spend about RM '));
  });

  testWidgets('expenses tab: list, search, edit, delete and undo', (tester) async {
    final s = await start(tester);
    await tester.runAsync(() async {
      for (final e in [
        Expense(id: 'a', amount: 4.5, item: 'Kopi', category: 'food', payment: 'cash', date: today, createdAt: 1),
        Expense(id: 'b', amount: 50, item: 'Petrol', category: 'transport', payment: 'card', date: today, createdAt: 2),
      ]) {
        await s.restoreExpense(e);
      }
    });
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(find.text('Kopi'), findsOneWidget);
    expect(find.text('Petrol'), findsOneWidget);
    expect(find.text('54.50'), findsWidgets, reason: 'History amounts leave out RM');

    // Search
    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Search records'), 'transport');
    await tester.pumpAndSettle();
    expect(find.text('Kopi'), findsNothing);
    expect(find.text('Petrol'), findsOneWidget);
    await tester.tap(find.byTooltip('Close search'));
    await tester.pumpAndSettle();

    // Edit
    await tester.tap(find.text('Kopi'));
    await tester.pumpAndSettle();
    expect(find.text('Edit record'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, '4.50'), '6');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(s.expenses.firstWhere((e) => e.id == 'a').amount, 6);
    expect(find.text('6.00'), findsOneWidget);

    // Swipe to delete, then undo
    await tester.drag(find.text('Petrol'), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(find.text('Deleted Petrol'), findsOneWidget);
    expect(s.expenses, hasLength(1));
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(s.expenses, hasLength(2));
    expect(find.text('Petrol'), findsOneWidget);
  });

  testWidgets('history: totals, day headings, and large text on a narrow phone', (tester) async {
    final s = await start(tester);
    tester.view.physicalSize = const Size(1080, 2400); // 360 dp wide
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.runAsync(() async {
      await s.restoreExpense(Expense(
          id: 'a', amount: 1234.56, item: 'Laptop repair at the shop downstairs', category: 'shopping',
          payment: 'card', date: today, createdAt: 1));
      await s.restoreExpense(Expense(
          id: 'b', amount: 2500, item: 'Salary', category: 'salary', payment: 'duitnow', date: today, createdAt: 2,
          direction: Direction.moneyIn));
    });
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('Today, '), findsOneWidget);
    expect(find.text('+ 2,500.00'), findsWidgets);
    expect(find.text('1,265.44'), findsOneWidget, reason: 'left this month, without RM');
    expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.chevron_right)).onPressed, isNull,
        reason: 'no months after this one');
  });

  testWidgets('add an expense by hand checks the amount', (tester) async {
    final s = await start(tester);
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add record'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(find.text('Enter an amount above RM 0.'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, 'Amount'), '12.30');
    await tester.enterText(find.widgetWithText(TextField, 'What'), 'Chicken rice');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(s.expenses.single.item, 'Chicken rice');
    expect(find.text('Chicken rice'), findsOneWidget);
  });

  testWidgets('month arrows move between months', (tester) async {
    await start(tester);
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    final now = DateTime.now();
    final prev = monthTitle(monthKey(DateTime(now.year, now.month - 1)));
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    expect(find.text('Nothing recorded for $prev.'), findsOneWidget);
  });

  testWidgets('stats: spending per month, and what it went on', (tester) async {
    final s = await start(tester);
    final now = DateTime.now();
    final thisMonth = monthKey(now), lastMonth = monthKey(DateTime(now.year, now.month - 1));
    Expense rec(double amount, String category, String month) => Expense(
          id: newId(), amount: amount, item: category, category: category, payment: 'cash',
          date: '$month-01', createdAt: 1,
        );
    await tester.runAsync(() async {
      await s.restoreExpense(rec(45.90, 'transport', lastMonth));
      await s.restoreExpense(rec(12.50, 'food', thisMonth));
      await s.restoreExpense(rec(4500, 'salary', thisMonth).copyWith(direction: Direction.moneyIn));
    });
    await tester.tap(find.text('Stats'));
    await tester.pumpAndSettle();

    expect(find.text('Spent per month'), findsOneWidget);
    expect(find.text('Average RM 45.90'), findsOneWidget);
    expect(find.byKey(ValueKey('stats-month-$lastMonth')), findsOneWidget);
    // This month is picked first; money in is not spending. "Coming up" may name the
    // type again once the forecast has enough days, so only the type rows are checked.
    expect(find.descendant(of: find.byKey(const ValueKey('stats-type-food')), matching: find.text('Food & drinks')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('stats-type-salary')), findsNothing);
    expect(find.textContaining('usual'), findsNothing); // no usual amount for food yet
    expect(find.text('Salary'), findsNothing);
    // A screen reader reads the month and its total, not the bar's percentage.
    final semantics = tester.ensureSemantics();
    final row = tester.getSemantics(find.byKey(ValueKey('stats-month-$lastMonth')));
    expect(row.label, contains('RM 45.90'));
    expect(row.value, isEmpty);
    semantics.dispose();

    await tester.tap(find.byKey(ValueKey('stats-month-$lastMonth')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('stats-type-transport')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('stats-type-transport')), matching: find.text('Transport')),
        findsOneWidget);
    expect(find.text('Same as usual'), findsOneWidget);
    expect(find.byKey(const ValueKey('stats-type-food')), findsNothing);
  });

  testWidgets('stats: the bars grow from nothing each time Stats opens', (tester) async {
    final s = await start(tester);
    final now = DateTime.now();
    await tester.runAsync(() async {
      await s.restoreExpense(Expense(
        id: newId(), amount: 12.50, item: 'Lunch', category: 'food', payment: 'cash',
        date: '${monthKey(now)}-01', createdAt: 1,
      ));
      // A second month, so Stats shows months rather than days.
      await s.restoreExpense(Expense(
        id: newId(), amount: 30, item: 'Lunch', category: 'food', payment: 'cash',
        date: '${monthKey(DateTime(now.year, now.month - 1))}-05', createdAt: 2,
      ));
    });
    double typeBar() => tester.getSize(find.descendant(of: find.byType(GrowTo), matching: find.byType(Container)).last).width;
    double monthBar() => tester.getSize(find.descendant(of: find.byType(GrowTo), matching: find.byType(AnimatedContainer)).first).height;

    for (var visit = 0; visit < 2; visit++) {
      await tester.tap(find.text('Stats'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final (w, h) = (typeBar(), monthBar());
      await tester.pumpAndSettle();
      expect(w, lessThan(typeBar()), reason: 'visit $visit: the category bar is still growing');
      expect(h, lessThan(monthBar()), reason: 'visit $visit: the month bar is still growing');
      await tester.tap(find.text('Record'));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('stats: this month is forecast once there are two weeks of records', (tester) async {
    final s = await start(tester);
    final now = DateTime.now();
    final lastMonth = monthKey(DateTime(now.year, now.month - 1));
    final lastDay = DateTime(now.year, now.month + 1, 0).day;
    await tester.runAsync(() async {
      await s.restoreExpense(Expense(
          id: newId(), amount: 200, item: 'lunch', category: 'food', payment: 'cash', date: '$lastMonth-10', createdAt: 1));
      await s.restoreExpense(Expense(
          id: newId(), amount: 12.50, item: 'teh', category: 'food', payment: 'cash', date: today, createdAt: 2));
    });
    await tester.tap(find.text('Stats'));
    await tester.pumpAndSettle();
    final likely = tester.widget<Text>(find.byKey(const ValueKey('stats-likely'))).data!;
    expect(likely, startsWith('Likely about RM '));
    expect(likely, endsWith('by the ${ordinalDay(lastDay)}'));
    expect(find.textContaining(RegExp(r'^Likely about RM .* by the ')), findsNWidgets(2), reason: 'the total and Food & drinks');
    final semantics = tester.ensureSemantics();
    expect(tester.getSemantics(find.byKey(ValueKey('stats-month-${monthKey(now)}'))).label, contains('likely about RM '));
    semantics.dispose();
  });

  testWidgets('stats: still learning shows a note and no forecast', (tester) async {
    final s = await start(tester);
    await tester.runAsync(() => s.restoreExpense(Expense(
        id: newId(), amount: 12.50, item: 'teh', category: 'food', payment: 'cash', date: today, createdAt: 1)));
    await tester.tap(find.text('Stats'));
    await tester.pumpAndSettle();
    final from = DateFormat('d\u00a0MMM').format(DateTime.now().add(const Duration(days: 14)));
    expect(find.text('Kira is still learning your spending. A forecast appears from $from.'), findsOneWidget);
    expect(find.byKey(const ValueKey('stats-learning')), findsOneWidget);
    expect(find.byKey(const ValueKey('stats-likely')), findsNothing);
  });

  /// Two months of a bill and salary on the 28th, lunch last month, and teh today.
  Future<void> seedForecast(WidgetTester tester, AppState s, {bool salary = true}) async {
    final now = DateTime.now();
    var n = 0;
    Expense rec(double amount, String item, String category, String date, {Direction dir = Direction.moneyOut}) =>
        Expense(id: newId(), amount: amount, item: item, category: category, payment: 'cash', date: date, createdAt: n++, direction: dir);
    await tester.runAsync(() async {
      for (final i in [1, 2]) {
        final m = monthKey(DateTime(now.year, now.month - i));
        await s.restoreExpense(rec(210, 'Great Eastern', 'insurance', '$m-28'));
        if (salary) await s.restoreExpense(rec(4600, 'Gaji', 'salary', '$m-28', dir: Direction.moneyIn));
      }
      await s.restoreExpense(rec(200, 'lunch', 'food', '${monthKey(DateTime(now.year, now.month - 1))}-10'));
      await s.restoreExpense(rec(12.50, 'teh', 'food', today));
    });
  }

  testWidgets('stats: coming up lists repeating payments, salary and the daily pace', (tester) async {
    final s = await start(tester);
    await seedForecast(tester, s);
    await tester.tap(find.text('Stats'));
    await tester.pumpAndSettle();
    final coming = find.byKey(const ValueKey('coming-up'));
    await tester.ensureVisible(coming);
    await tester.pumpAndSettle();
    for (final t in ['Coming up', 'Great Eastern', '~RM 210', '+ ~RM 4,600', 'Every day', 'Food & drinks']) {
      expect(find.descendant(of: coming, matching: find.text(t)), findsOneWidget, reason: t);
    }
    final by = find.byKey(const ValueKey('forecast-by'));
    for (final t in [byMonthEnd(), 'In', 'Out', 'Left']) {
      expect(find.descendant(of: by, matching: find.text(t)), findsOneWidget, reason: t);
    }
    // Amounts line up on the right edge, like every other amount in Stats.
    final right = tester.getTopRight(coming).dx;
    expect(tester.getTopRight(find.descendant(of: coming, matching: find.text('~RM 210'))).dx, closeTo(right, 1));
    expect(tester.getTopRight(find.descendant(of: by, matching: find.textContaining('about RM'))).dx, closeTo(right, 1));
  });

  testWidgets('stats: small everyday amounts share one row', (tester) async {
    final s = await start(tester);
    await seedForecast(tester, s);
    final lastMonth = monthKey(DateTime(DateTime.now().year, DateTime.now().month - 1));
    await tester.runAsync(() async {
      for (final (amount, category) in [(20.0, 'groceries'), (15.0, 'transport')]) {
        await s.restoreExpense(Expense(
            id: newId(), amount: amount, item: category, category: category, payment: 'cash', date: '$lastMonth-12', createdAt: 99));
      }
    });
    await tester.tap(find.text('Stats'));
    await tester.pumpAndSettle();
    final coming = find.byKey(const ValueKey('coming-up'));
    await tester.ensureVisible(coming);
    await tester.pumpAndSettle();
    // Each is under RM 1 a day, so neither has a row of its own; together they still count.
    for (final t in ['Groceries', 'Transport']) {
      expect(find.descendant(of: coming, matching: find.text(t)), findsNothing, reason: t);
    }
    expect(find.descendant(of: coming, matching: find.text('Other types')), findsOneWidget);
    expect(find.descendant(of: coming, matching: find.text('~RM 1')), findsOneWidget);
  });

  testWidgets('stats: coming up fits with large text', (tester) async {
    final s = await start(tester);
    tester.view.physicalSize = const Size(1080, 2400); // 360 dp wide
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await seedForecast(tester, s);
    await tester.tap(find.text('Stats'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('forecast-by')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('stats: with no money in, only spending is forecast', (tester) async {
    final s = await start(tester);
    await seedForecast(tester, s, salary: false);
    await tester.tap(find.text('Stats'));
    await tester.pumpAndSettle();
    final by = find.byKey(const ValueKey('forecast-by'));
    await tester.ensureVisible(by);
    await tester.pumpAndSettle();
    expect(find.descendant(of: by, matching: find.text('Out')), findsOneWidget);
    for (final t in ['In', 'Left', 'Short']) {
      expect(find.descendant(of: by, matching: find.text(t)), findsNothing, reason: t);
    }
  });

  testWidgets('stats: a year of months scrolls sideways and fits with large text', (tester) async {
    final s = await start(tester);
    tester.view.physicalSize = const Size(1080, 2400); // 360 dp wide
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final now = DateTime.now();
    await tester.runAsync(() async {
      for (var i = 0; i < 12; i++) {
        await s.restoreExpense(Expense(
            id: newId(), amount: 1000.0 + i * 37, item: 'Rent', category: 'bills', payment: 'duitnow',
            date: '${monthKey(DateTime(now.year, now.month - i))}-01', createdAt: 1));
      }
    });
    await tester.tap(find.text('Stats'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Show earlier months'), findsOneWidget);
    await tester.ensureVisible(find.text('Show earlier months'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show earlier months'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final first = monthKey(DateTime(now.year, now.month - 11));
    expect(find.byKey(ValueKey('stats-month-$first')), findsOneWidget);
    expect(find.byKey(ValueKey('stats-month-${monthKey(now)}')).hitTestable(), findsOneWidget,
        reason: 'the bars start scrolled to this month');
    expect(find.textContaining('over a usual month'), findsNothing, reason: 'this month is the lowest so far');
  });

  testWidgets('settings: capture shows On, and the theme can be set to dark and back', (tester) async {
    final s = await start(tester);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Automatic capture: On'), findsOneWidget);
    Brightness now() => Theme.of(tester.element(find.byType(SettingsScreen))).brightness;
    expect(now(), Brightness.light);

    await tester.scrollUntilVisible(find.byKey(const ValueKey('theme-mode')), 200, scrollable: settingsList());
    await tester.ensureVisible(find.byKey(const ValueKey('theme-mode')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('theme-mode')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark').last);
    await tester.pumpAndSettle();
    expect(now(), Brightness.dark);
    expect(s.prefs.getString('theme'), 'dark');

    await tester.tap(find.byKey(const ValueKey('theme-mode')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Phone default').last);
    await tester.pumpAndSettle();
    expect(now(), Brightness.light);
  });

  testWidgets('settings: capture log, muting an app, forgetting learned words', (tester) async {
    final cap = FakeCapture()..post('com.shopee.my', '11.11 deals', 'Claim your RM10 voucher now!');
    final s = await start(tester, capture: cap);
    // Correct a category once so Kira learns a word.
    await tester.runAsync(() async {
      await s.quickEntry('ayam 12');
      s.pending.single.category = 'groceries';
      await s.confirm(s.pending.single);
    });
    await tester.pumpAndSettle();

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Needs a Claude API key'), findsOneWidget);

    await tester.tap(find.text('Capture log'));
    await tester.pumpAndSettle();
    expect(find.text('not a payment'), findsOneWidget);
    expect(find.text('Shopee'), findsNWidgets(2), reason: 'in Apps seen and in the log');
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(s.mutedApps, contains('com.shopee.my'));
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('1 word learned from your corrections'), 200, scrollable: settingsList());
    await tester.scrollUntilVisible(find.text('Forget learned categories'), 200, scrollable: settingsList());
    await tester.tap(find.text('Forget learned categories'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Forget'));
    await tester.pumpAndSettle();
    expect(s.learned, isEmpty);
    expect(find.text('0 words learned from your corrections'), findsOneWidget);
  });

  testWidgets('capture the phone stopped: banner, keep-running steps, reconnect', (tester) async {
    final cap = FakeCapture(connected: false, reconnectWorks: false, brand: 'HONOR');
    final s = await start(tester, capture: cap);
    expect(s.captureStalled, isTrue);
    expect(find.text('Reading payment notifications'), findsNothing);
    expect(find.text('Kira stopped receiving notifications'), findsOneWidget);

    await tester.tap(find.text('Kira stopped receiving notifications'));
    await tester.pumpAndSettle();
    expect(find.text('Keep Kira running'), findsOneWidget);
    expect(find.textContaining('App launch'), findsWidgets);

    await tester.tap(find.text('Open phone settings'));
    await tester.pumpAndSettle();
    expect(cap.backgroundSettingsOpened, 1);

    cap.reconnectWorks = true;
    await tester.tap(find.text('Reconnect now'));
    await tester.pumpAndSettle();
    expect(s.captureStalled, isFalse);
    expect(find.text('Kira is receiving notifications again.'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Kira stopped receiving notifications'), findsNothing);
    expect(find.byKey(const ValueKey('capture-pill')), findsOneWidget);
  });

  testWidgets('settings: keep Kira running is always reachable', (tester) async {
    await start(tester, capture: FakeCapture(brand: 'Xiaomi'));
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keep Kira running'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Autostart'), findsWidgets);
  });

  testWidgets('settings: saving an API key turns AI reading on', (tester) async {
    final s = await start(tester);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Claude API key'), 200, scrollable: settingsList());
    await tester.ensureVisible(find.text('Claude API key'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Claude API key'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'sk-ant-abc-9876');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(s.apiKey, 'sk-ant-abc-9876');
    expect(s.aiEnabled, isTrue);
    await tester.scrollUntilVisible(find.text('Saved on this phone, ending 9876'), 200, scrollable: settingsList());
    expect(find.text('Saved on this phone, ending 9876'), findsOneWidget);
  });
}
