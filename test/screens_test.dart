// Taps through the real screens with a real database, the way a person would.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/main.dart';
import 'package:kira/models.dart';
import 'package:kira/state/app_state.dart';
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
    expect(find.text('What did you spend or earn?'), findsOneWidget);
    expect(find.text('Automatic capture is off'), findsOneWidget);
  });

  testWidgets('type an expense, confirm it, see it in the summary', (tester) async {
    await start(tester);
    expect(find.text('Auto-capture on'), findsOneWidget);

    await type(tester, 'nasi lemak 5');
    expect(find.text('To confirm'), findsOneWidget);
    expect(find.widgetWithText(TextField, '5.00'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Nasi lemak'), findsOneWidget);
    expect(find.text('Read instantly'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Saved RM 5.00'), findsOneWidget);
    expect(find.text('To confirm'), findsNothing);
    expect(find.text('RM 5.00'), findsWidgets);
    expect(find.text('Food & drinks'), findsOneWidget);
    expect(find.textContaining('1 expense'), findsOneWidget);
  });

  testWidgets('with large text on a narrow phone, the card amount gets its own full-width row', (tester) async {
    Rect amount() => tester.getRect(find.widgetWithText(TextField, '5.00'));
    Rect what() => tester.getRect(find.widgetWithText(TextField, 'Nasi lemak'));

    await start(tester);
    tester.view.physicalSize = const Size(1080, 2400); // 360 dp wide
    await type(tester, 'nasi lemak 5');
    // Normal text: side by side.
    expect(amount().top, what().top);

    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    expect(amount().bottom, lessThan(what().top));
    expect(amount().width, what().width);
  });

  testWidgets('example chip, editing the amount on the card, and Save all', (tester) async {
    final s = await start(tester);
    await tester.tap(find.widgetWithText(ActionChip, 'kopi 4.50, roti canai 2'));
    await tester.pumpAndSettle();
    expect(find.text('Save all 2'), findsOneWidget);

    // Newest card comes first, so the kopi card is further down.
    final list = find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(find.widgetWithText(TextField, '4.50'), 200, scrollable: list);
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
    expect(find.widgetWithText(TextField, 'ZUS Coffee Bangsar'), findsOneWidget);

    await tester.tap(find.text('Show notification'));
    await tester.pumpAndSettle();
    expect(find.textContaining("From Touch 'n Go notification"), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(s.expenses.single.amount, 12.5);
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
    expect(find.text('RM 54.50'), findsWidgets);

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
    expect(find.text('RM 6.00'), findsWidgets);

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
    expect(find.text('avg RM 45.90'), findsOneWidget);
    expect(find.byKey(ValueKey('stats-month-$lastMonth')), findsOneWidget);
    // This month is picked first; money in is not spending.
    expect(find.text('Food & drinks'), findsOneWidget);
    expect(find.textContaining('vs avg'), findsNothing); // half a month is not compared with whole ones
    expect(find.text('Salary'), findsNothing);
    // A screen reader reads the month and its total, not the bar's percentage.
    final semantics = tester.ensureSemantics();
    final row = tester.getSemantics(find.byKey(ValueKey('stats-month-$lastMonth')));
    expect(row.label, contains('RM 45.90'));
    expect(row.value, isEmpty);
    semantics.dispose();

    await tester.tap(find.byKey(ValueKey('stats-month-$lastMonth')));
    await tester.pumpAndSettle();
    expect(find.text('Transport'), findsOneWidget);
    expect(find.text('same as avg'), findsOneWidget);
    expect(find.text('Food & drinks'), findsNothing);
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

  testWidgets('settings: saving an API key turns AI reading on', (tester) async {
    final s = await start(tester);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Claude API key'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'sk-ant-abc-9876');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(s.apiKey, 'sk-ant-abc-9876');
    expect(s.aiEnabled, isTrue);
    expect(find.text('Saved on this phone, ending 9876'), findsOneWidget);
  });
}
