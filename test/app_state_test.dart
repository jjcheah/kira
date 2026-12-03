// Tests of the app's logic against a real SQLite database (run on the PC via
// sqflite_common_ffi). Android-only parts are replaced by FakeCapture / FakeAi.
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/models.dart';
import 'package:kira/state/app_state.dart';
import 'package:kira/util.dart';

import 'helpers.dart';

void main() {
  setUpAll(setUpTestEnv);
  final today = isoDay(DateTime.now());

  group('quick entry and confirm inbox', () {
    test('typed note goes to the inbox and survives closing the app', () async {
      final s = await freshState();
      await s.quickEntry('nasi lemak 5');
      expect(s.pending, hasLength(1));
      expect(s.pending.single.amount, 5);
      expect(s.pending.single.category, 'food');
      expect(s.pending.single.source, Source.quick);

      final again = await reopen(s);
      expect(again.pending.single.item, 'Nasi lemak');
    });

    test('several expenses at once', () async {
      final s = await freshState();
      await s.quickEntry('kopi 4.50, roti canai 2');
      expect(s.pending.map((p) => p.amount), [4.5, 2]);
    });

    test('empty note does nothing', () async {
      final s = await freshState();
      await s.quickEntry('   ');
      expect(s.pending, isEmpty);
    });

    test('confirm saves the expense, records entry time and remembers payment method', () async {
      final s = await freshState();
      final started = DateTime.now().millisecondsSinceEpoch - 2500;
      await s.quickEntry('Grab 18 ke office tng', startedAt: started);
      expect(await s.confirm(s.pending.single), isNull);

      expect(s.pending, isEmpty);
      final e = s.expenses.single;
      expect(e.amount, 18);
      expect(e.category, 'transport');
      expect(e.payment, 'tng');
      expect(e.date, today);
      expect(e.secs, inInclusiveRange(2.4, 10));
      expect(s.lastPayment, 'tng');

      // Next note without a payment method uses the last one.
      await s.quickEntry('teh tarik 2');
      expect(s.pending.single.payment, 'tng');

      final again = await reopen(s);
      expect(again.expenses.single.amount, 18);
      expect(again.pending, hasLength(1));
    });

    test('entry time counts typing only, not time waiting in the inbox', () async {
      final s = await freshState();
      final started = DateTime.now().millisecondsSinceEpoch - 3000;
      await s.quickEntry('nasi lemak 5', startedAt: started);
      // Pretend the card waited 10 minutes before being saved.
      final p = s.pending.single;
      final waited = PendingItem(
        id: p.id, amount: p.amount, item: p.item, category: p.category, suggested: p.suggested,
        payment: p.payment, date: p.date, source: p.source, startedAt: started - 600000,
        capturedAt: p.capturedAt - 600000,
      );
      expect(entrySeconds(waited), inInclusiveRange(2.9, 3.5));
      await s.confirm(s.pending.single);
      expect(s.expenses.single.secs, inInclusiveRange(2.9, 3.5));
    });

    test('cannot confirm without an amount', () async {
      final s = await freshState();
      await s.quickEntry('something random');
      expect(await s.confirm(s.pending.single), 'Add the amount first.');
      expect(s.expenses, isEmpty);

      s.pending.single.amount = 7;
      expect(await s.confirm(s.pending.single), isNull);
      expect(s.expenses.single.amount, 7);
    });

    test('discard removes it for good', () async {
      final s = await freshState();
      await s.quickEntry('nasi lemak 5');
      await s.discard(s.pending.single);
      expect(s.pending, isEmpty);
      expect((await reopen(s)).pending, isEmpty);
    });

    test('edits on a card are kept if the app closes before saving', () async {
      final s = await freshState();
      await s.quickEntry('nasi lemak 5');
      final p = s.pending.single
        ..amount = 6.5
        ..category = 'groceries';
      await s.persistPending(p);
      final again = await reopen(s);
      expect(again.pending.single.amount, 6.5);
      expect(again.pending.single.category, 'groceries');
    });
  });

  group('learning categories', () {
    test('a correction is remembered, survives restart and can be forgotten', () async {
      final s = await freshState();
      await s.quickEntry('ayam 12');
      expect(s.pending.single.category, isNot('groceries'));
      s.pending.single.category = 'groceries';
      await s.confirm(s.pending.single);
      expect(s.learned['ayam'], 'groceries');

      final again = await reopen(s);
      await again.quickEntry('ayam 15');
      expect(again.pending.single.category, 'groceries');

      await again.resetLearned();
      expect(again.learned, isEmpty);
      expect((await reopen(again)).learned, isEmpty);
    });

    test('changing the category of a saved expense also teaches Kira', () async {
      final s = await freshState();
      await s.quickEntry('kedai 21');
      await s.confirm(s.pending.single);
      expect(s.learned, isEmpty);
      await s.updateExpense(s.expenses.single.copyWith(category: 'groceries'));
      expect(s.learned['kedai'], 'groceries');
      // Editing something else does not.
      await s.updateExpense(s.expenses.single.copyWith(amount: 22));
      expect(s.learned, hasLength(1));
    });
  });

  group('automatic capture', () {
    test('a notification read late is captured and says so in the log', () async {
      final cap = FakeCapture();
      final s = await freshState(capture: cap);
      final at = DateTime.now().subtract(const Duration(hours: 1));
      cap.post('com.grabtaxi.passenger', 'Grab', 'Your GrabPay Wallet has been charged RM 9.30 for booking A-A5F5N3.',
          at: at, late: true);
      cap.post('com.instagram.android', 'Instagram', 'Win RM50 vouchers!', late: true);
      expect(await s.pollCaptures(), 1);
      expect(s.pending.single.capturedAt, at.millisecondsSinceEpoch);
      expect((await s.db.log()).map((e) => e.outcome), containsAll(['captured (caught up)', 'not a payment (caught up)']));
    });

    test('e-wallet payment is captured and logged', () async {
      final cap = FakeCapture();
      final s = await freshState(capture: cap);
      cap.post('my.com.tngdigital.ewallet', 'Payment successful', 'You have paid RM12.50 to ZUS Coffee Bangsar.');
      expect(await s.pollCaptures(), 1);

      final p = s.pending.single;
      expect(p.amount, 12.5);
      expect(p.item, 'ZUS Coffee Bangsar');
      expect(p.payment, 'tng');
      expect(p.source, Source.notification);
      expect(p.flag, Flag.none);
      expect(p.app, "Touch 'n Go");
      expect(p.raw, contains('RM12.50'));
      expect((await s.db.log()).single.outcome, 'captured');

      await s.confirm(p);
      expect(s.expenses.single.app, "Touch 'n Go");
      expect(s.expenses.single.secs, isNull);
    });

    test('top-up is flagged, money in is captured for checking, promotions are skipped', () async {
      final cap = FakeCapture();
      final s = await freshState(capture: cap);
      cap
        ..post('my.com.tngdigital.ewallet', 'Reload successful', 'You have reloaded RM50.00 into your eWallet.')
        ..post('com.maybank2u.life', 'DuitNow', 'You have received RM100.00 from AHMAD.')
        ..post('com.shopee.my', '11.11 deals', 'Claim your RM10 voucher now!');
      expect(await s.pollCaptures(), 2);
      expect(s.pending.map((p) => (p.direction, p.flag)).toSet(),
          {(Direction.moneyOut, Flag.transfer), (Direction.moneyIn, Flag.none)});
      final outcomes = (await s.db.log()).map((e) => e.outcome).toSet();
      expect(outcomes, {'captured (transfer)', 'captured (money in)', 'not a payment'});
    });

    test('screens are told to refresh even when only skipped alerts arrive', () async {
      final cap = FakeCapture();
      final s = await freshState(capture: cap);
      var told = 0;
      s.addListener(() => told++);
      cap.post('com.shopee.my', '11.11 deals', 'Claim your RM10 voucher now!');
      expect(await s.pollCaptures(), 0);
      expect(told, 1);
    });

    test('same payment from bank and e-wallet is flagged as a duplicate', () async {
      final cap = FakeCapture();
      final s = await freshState(capture: cap);
      final t = DateTime.now();
      cap
        ..post('my.com.tngdigital.ewallet', 'Payment successful', 'You have paid RM12.50 to ZUS Coffee.', at: t)
        ..post('com.maybank2u.life', 'Card transaction', 'Your debit card was charged MYR 12.50 at ZUS COFFEE.',
            at: t.add(const Duration(minutes: 2)));
      expect(await s.pollCaptures(), 2);
      expect(s.pending.map((p) => p.flag), [Flag.none, Flag.duplicate]);
    });

    test('a cash entry followed by the same amount from an app is flagged', () async {
      final cap = FakeCapture();
      final s = await freshState(capture: cap);
      await s.quickEntry('kopi 12.50');
      await s.confirm(s.pending.single);
      cap.post('my.com.tngdigital.ewallet', 'Payment successful', 'You have paid RM12.50 to Kopitiam.');
      await s.pollCaptures();
      expect(s.pending.single.flag, Flag.duplicate);
    });

    test('Android re-posting the same alert is skipped', () async {
      final cap = FakeCapture();
      final s = await freshState(capture: cap);
      final t = DateTime.now();
      cap
        ..post('my.com.tngdigital.ewallet', 'Payment successful', 'You have paid RM8.00 to Tealive.', at: t)
        ..post('my.com.tngdigital.ewallet', 'Payment successful', 'You have paid RM8.00 to Tealive.',
            at: t.add(const Duration(seconds: 20)));
      expect(await s.pollCaptures(), 1);
      expect((await s.db.log()).first.outcome, 'repeat, skipped');
    });

    test('two real payments with identical text are both kept, the second flagged', () async {
      final cap = FakeCapture();
      final s = await freshState(capture: cap);
      final t = DateTime.now();
      cap
        ..post('my.com.tngdigital.ewallet', 'Payment successful', 'You have paid RM5.00 to Kopitiam.', at: t, key: 'a')
        ..post('my.com.tngdigital.ewallet', 'Payment successful', 'You have paid RM5.00 to Kopitiam.',
            at: t.add(const Duration(seconds: 40)), key: 'b');
      expect(await s.pollCaptures(), 2);
      expect(s.pending.map((p) => p.flag), [Flag.none, Flag.duplicate]);
    });

    test('muted apps are ignored', () async {
      final cap = FakeCapture();
      final s = await freshState(capture: cap);
      await s.setMuted('com.shopee.my', true);
      cap.post('com.shopee.my', 'Order paid', 'You paid RM45.90 for your order.');
      expect(await s.pollCaptures(), 0);
      expect((await s.db.log()).single.outcome, 'muted app');

      await s.setMuted('com.shopee.my', false);
      cap.post('com.shopee.my', 'Order paid', 'You paid RM45.90 for your order.',
          at: DateTime.now().add(const Duration(minutes: 5)));
      expect(await s.pollCaptures(), 1);
    });

    test('capture status follows Android settings', () async {
      final cap = FakeCapture(enabled: false);
      final s = await freshState(capture: cap);
      expect(s.captureEnabled, isFalse);
      cap.enabled = true;
      await s.refreshCaptureStatus();
      expect(s.captureEnabled, isTrue);
    });

    test('a listener the phone dropped is reconnected', () async {
      final cap = FakeCapture(connected: false);
      final s = await freshState(capture: cap);
      expect(cap.reconnects, 1);
      expect(s.captureStalled, isFalse);

      // Dropped again while the app was in the background.
      cap.connected = false;
      await s.refreshCaptureStatus();
      expect(cap.reconnects, 2);
      expect(s.captureStalled, isFalse);
    });

    test('capture shows as stalled when reconnecting fails', () async {
      final cap = FakeCapture(connected: false, reconnectWorks: false);
      final s = await freshState(capture: cap);
      expect(s.captureEnabled, isTrue);
      expect(s.captureStalled, isTrue);

      cap.reconnectWorks = true;
      await s.refreshCaptureStatus();
      expect(s.captureStalled, isFalse);
    });

    test('no reconnecting when notification access is off', () async {
      final cap = FakeCapture(enabled: false, connected: false);
      final s = await freshState(capture: cap);
      expect(cap.reconnects, 0);
      expect(s.captureStalled, isFalse);
    });

    test('remembers the phone brand for the keep-running steps', () async {
      final s = await freshState(capture: FakeCapture(brand: 'HONOR'));
      expect(s.phoneBrand, 'HONOR');
    });
  });

  group('expenses, months and export', () {
    test('names read by older versions lose "successfully" and "berjaya" when the app opens', () async {
      final s = await freshState();
      Expense rec(String id, String item, Source source) => Expense(
        id: id, amount: 5, item: item, category: 'food', payment: 'bank', date: '2026-11-16', createdAt: 1, source: source);
      await s.restoreExpense(rec('a', 'ZUS Coffee successfully', Source.notification));
      await s.restoreExpense(rec('b', 'Mydin telah berjaya', Source.notification));
      await s.restoreExpense(rec('c', 'Kopi berjaya', Source.quick));
      await s.restoreExpense(rec('d', 'Tealive', Source.notification));
      final again = await reopen(s);
      final names = {for (final e in again.expenses) e.id: e.item};
      expect(names, {'a': 'ZUS Coffee', 'b': 'Mydin', 'c': 'Kopi berjaya', 'd': 'Tealive'});
      expect({for (final e in (await reopen(again)).expenses) e.id: e.item}, names);
    });

    Expense ex(String id, double amount, String date, {String item = 'Kopi', String cat = 'food'}) =>
        Expense(id: id, amount: amount, item: item, category: cat, payment: 'cash', date: date, createdAt: 1);

    test('add, edit, delete and undo', () async {
      final s = await freshState();
      await s.restoreExpense(ex('a', 5, '2026-11-02'));
      await s.restoreExpense(ex('b', 9, '2026-11-10'));
      expect(s.expenses.map((e) => e.id), ['b', 'a'], reason: 'newest date first');

      await s.updateExpense(s.expenses.last.copyWith(amount: 6, date: '2026-11-12'));
      expect(s.expenses.first.id, 'a');
      expect((await reopen(s)).expenses.firstWhere((e) => e.id == 'a').amount, 6);

      final gone = s.expenses.first;
      await s.deleteExpense(gone);
      expect((await reopen(s)).expenses, hasLength(1));
      await s.restoreExpense(gone);
      expect((await reopen(s)).expenses, hasLength(2));
    });

    test('months', () async {
      final s = await freshState();
      await s.restoreExpense(ex('a', 5, '2026-10-31'));
      await s.restoreExpense(ex('b', 9, '2026-11-01'));
      expect(s.expensesIn('2026-11').map((e) => e.id), ['b']);
      s.setMonth('2026-01');
      s.shiftMonth(-1);
      expect(s.month, '2025-12');
      s.shiftMonth(2);
      expect(s.month, '2026-02');
    });

  });

  group('optional AI reading', () {
    const key = 'sk-ant-test-1234';

    test('not used without an API key', () async {
      final ai = FakeAi();
      final s = await freshState(ai: ai);
      await s.quickEntry('something random');
      expect(ai.sent, isEmpty);
    });

    test('not used when the built-in reader understands the note', () async {
      final ai = FakeAi();
      final s = await freshState(ai: ai, apiKey: key);
      await s.quickEntry('nasi lemak 5');
      expect(ai.sent, isEmpty);
    });

    test('reads notes the built-in reader cannot, sending only the note', () async {
      final ai = FakeAi(reply: '[{"amount": 35, "item": "hadiah mak", "category": "shopping", '
          '"payment": "card", "date": "$today"}]');
      final s = await freshState(ai: ai, apiKey: key);
      expect(s.aiEnabled, isTrue);
      final msg = await s.quickEntry('belanja hadiah untuk mak tiga puluh lima ringgit guna kad');
      expect(msg, isNull);
      expect(ai.sent.single, contains('belanja hadiah untuk mak'));
      final p = s.pending.single;
      expect(p.source, Source.ai);
      expect(p.amount, 35);
      expect(p.category, 'shopping');
      expect(p.payment, 'card');
      expect(s.reading, isFalse);
    });

    test('a rejected key gives a clear message and keeps the built-in reading', () async {
      final ai = FakeAi(status: 401);
      final s = await freshState(ai: ai, apiKey: key);
      final msg = await s.quickEntry('something random');
      expect(msg, contains('API key'));
      expect(s.pending.single.source, Source.quick);
      expect(s.reading, isFalse);
    });

    test('switch and key can be turned off', () async {
      final s = await freshState(apiKey: key);
      await s.setAiSwitch(false);
      expect(s.aiEnabled, isFalse);
      await s.setAiSwitch(true);
      await s.setApiKey('');
      expect(s.apiKey, isNull);
      expect(s.aiEnabled, isFalse);
      await s.setApiKey('  sk-ant-new  ');
      expect(s.apiKey, 'sk-ant-new');
    });
  });
}
