// Moving between the tabs: swiping, the back button, and tapping the open tab again.
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/main.dart';
import 'package:kira/models.dart';
import 'package:kira/state/app_state.dart';
import 'package:kira/ui/settings_screen.dart';
import 'package:kira/util.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers.dart';

void main() {
  setUpAll(() {
    setUpTestEnv();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  final today = isoDay(DateTime.now());

  Future<AppState> start(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final s = (await tester.runAsync(() => freshState(prefs: const {'onboarded': true})))!;
    await tester.pumpWidget(KiraApp(state: s));
    await tester.pumpAndSettle();
    return s;
  }

  int tab(WidgetTester tester) => tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;

  testWidgets('swiping sideways moves to the next and previous tab', (tester) async {
    await start(tester);
    await tester.drag(find.byKey(const ValueKey('record-header')), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(tab(tester), 1);
    expect(find.text('History'), findsWidgets);

    await tester.dragFrom(const Offset(195, 300), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(tab(tester), 2);

    await tester.dragFrom(const Offset(195, 300), const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(tab(tester), 1);
  });

  testWidgets('on a History row, swiping right goes back to Record and swiping left still deletes', (tester) async {
    final s = await start(tester);
    await tester.runAsync(() async {
      await s.restoreExpense(Expense(
          id: 'a', amount: 4.5, item: 'Kopi', category: 'food', payment: 'cash', date: today, createdAt: 1));
      await s.restoreExpense(Expense(
          id: 'b', amount: 50, item: 'Petrol', category: 'transport', payment: 'card', date: today, createdAt: 2));
    });
    // Like a real phone: Android's 8 dp touch slop, and a finger that moves a little at a time.
    tester.view.gestureSettings = const ui.GestureSettings(physicalTouchSlop: 24);
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();

    final finger = await tester.startGesture(tester.getCenter(find.text('Petrol')));
    for (var i = 0; i < 200; i++) {
      await finger.moveBy(const Offset(1.5, 0));
      await tester.pump(const Duration(milliseconds: 8));
    }
    await finger.up();
    await tester.pumpAndSettle();
    expect(tab(tester), 0);
    expect(s.expenses, hasLength(2), reason: 'nothing deleted');

    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    await tester.drag(find.text('Petrol'), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(tab(tester), 1);
    expect(find.text('Deleted Petrol'), findsOneWidget);
    expect(s.expenses, hasLength(1));
  });

  testWidgets('back on another tab returns to Record', (tester) async {
    await start(tester);
    await tester.tap(find.text('Stats'));
    await tester.pumpAndSettle();
    expect(tab(tester), 2);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(tab(tester), 0);
    expect(find.byKey(const ValueKey('record-header')), findsOneWidget);
  });

  testWidgets('tapping the open tab again scrolls it back to the top', (tester) async {
    await start(tester);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    final list = find.descendant(of: find.byType(SettingsScreen), matching: find.byType(Scrollable)).first;
    await tester.drag(list, const Offset(0, -400));
    await tester.pumpAndSettle();
    final scrolled = tester.state<ScrollableState>(list).position.pixels;
    expect(scrolled, greaterThan(0));

    await tester.tap(find.text('Settings').last);
    await tester.pumpAndSettle();
    expect(tester.state<ScrollableState>(list).position.pixels, 0);
  });

  testWidgets('the tab bar pill follows a swipe, and glides across on a long jump', (tester) async {
    await start(tester);
    Rect pill() => tester.getRect(find.byKey(const ValueKey('tab-pill')));
    double tabX(String label) =>
        tester.getCenter(find.descendant(of: find.byType(NavigationBar), matching: find.text(label))).dx;
    final rest = pill();
    expect(rest.center.dx, closeTo(tabX('Record'), 1));

    // Halfway through a swipe the pill is between Record and History, and stretched.
    final finger = await tester.startGesture(tester.getCenter(find.byKey(const ValueKey('record-header'))));
    for (var i = 0; i < 65; i++) {
      await finger.moveBy(const Offset(-3, 0));
      await tester.pump(const Duration(milliseconds: 8));
    }
    final mid = pill();
    expect(mid.center.dx, greaterThan(tabX('Record') + 10));
    expect(mid.center.dx, lessThan(tabX('History') - 10));
    expect(mid.width, greaterThan(rest.width));
    for (var i = 0; i < 40; i++) {
      await finger.moveBy(const Offset(-3, 0));
      await tester.pump(const Duration(milliseconds: 8));
    }
    await finger.up();
    await tester.pumpAndSettle();
    expect(pill().center.dx, closeTo(tabX('History'), 1));
    expect(pill().width, closeTo(rest.width, 0.5));

    // A jump past the tabs between: the pill passes over Stats on its way to Settings.
    await tester.tap(find.text('Record').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(pill().center.dx, greaterThan(tabX('Record') + 10));
    expect(pill().center.dx, lessThan(tabX('Settings') - 10));
    await tester.pumpAndSettle();
    expect(pill().center.dx, closeTo(tabX('Settings'), 1));
  });
}
