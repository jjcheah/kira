import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/capture_channel.dart';
import '../data/db.dart';
import '../models.dart';
import '../parsing/ai_parser.dart';
import '../parsing/notification_parser.dart';
import '../parsing/text_parser.dart';
import '../util.dart';

class AppState extends ChangeNotifier {
  final AppDb db;
  final CaptureChannel capture;
  final SharedPreferences prefs;
  final FlutterSecureStorage secure;

  List<Expense> expenses = [];
  List<PendingItem> pending = [];
  Map<String, String> learned = {};
  String? apiKey;
  bool captureEnabled = false;
  bool reading = false;
  String month = monthKey(DateTime.now());

  /// Recently seen notification texts, to skip Android re-posting the same alert.
  final Map<String, int> _seen = {};
  bool _polling = false;

  AppState._(this.db, this.capture, this.prefs, this.secure);

  static Future<AppState> load() async {
    final s = AppState._(
      await AppDb.open(),
      CaptureChannel(),
      await SharedPreferences.getInstance(),
      const FlutterSecureStorage(),
    );
    s.expenses = await s.db.allExpenses();
    s.pending = await s.db.allPending();
    s.learned = await s.db.learned();
    try {
      s.apiKey = await s.secure.read(key: 'anthropic_api_key');
    } catch (_) {
      s.apiKey = null;
    }
    s.captureEnabled = await s.capture.isEnabled();
    s.capture.onNewCapture(s.pollCaptures);
    return s;
  }

  // ---------- settings ----------
  bool get onboarded => prefs.getBool('onboarded') ?? false;
  Future<void> completeOnboarding() async {
    await prefs.setBool('onboarded', true);
    notifyListeners();
  }

  String get lastPayment => prefs.getString('lastPayment') ?? 'cash';

  bool get aiEnabled => apiKey != null && apiKey!.isNotEmpty && (prefs.getBool('aiOn') ?? true);
  bool get aiSwitch => prefs.getBool('aiOn') ?? true;
  Future<void> setAiSwitch(bool on) async {
    await prefs.setBool('aiOn', on);
    notifyListeners();
  }

  Future<void> setApiKey(String? key) async {
    final k = key?.trim();
    if (k == null || k.isEmpty) {
      await secure.delete(key: 'anthropic_api_key');
      apiKey = null;
    } else {
      await secure.write(key: 'anthropic_api_key', value: k);
      apiKey = k;
    }
    notifyListeners();
  }

  Future<void> setVoiceLocale(String locale) async {
    await prefs.setString('voiceLocale', locale);
    notifyListeners();
  }

  Set<String> get mutedApps => (prefs.getStringList('mutedApps') ?? const []).toSet();
  Future<void> setMuted(String package, bool muted) async {
    final s = mutedApps;
    muted ? s.add(package) : s.remove(package);
    await prefs.setStringList('mutedApps', s.toList());
    notifyListeners();
  }

  Future<void> resetLearned() async {
    await db.clearLearned();
    learned = {};
    notifyListeners();
  }

  TextParser get parser => TextParser(learned: learned);

  // ---------- quick entry ----------
  /// Reads typed or spoken text into the confirm inbox.
  /// Returns a message to show the person, or null.
  Future<String?> quickEntry(String text, {int? startedAt}) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;
    var entries = parser.parseAll(trimmed);
    var source = Source.quick;
    String? message;

    if (aiEnabled && entries.any((e) => e.amount == null || e.category == 'other')) {
      reading = true;
      notifyListeners();
      try {
        final ai = await AiParser(apiKey!).parse(trimmed);
        if (ai.isNotEmpty) {
          entries = ai;
          source = Source.ai;
        }
      } on AiParseException catch (e) {
        message = e.message;
      } finally {
        reading = false;
      }
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    for (final e in entries) {
      final word = e.item.toLowerCase().split(RegExp(r'\s+')).first;
      final cat = source == Source.ai ? (learned[word] ?? e.category) : e.category;
      final item = PendingItem(
        id: newId(),
        amount: e.amount,
        item: e.item,
        category: cat,
        suggested: cat,
        payment: e.payment ?? lastPayment,
        date: e.date,
        source: source,
        startedAt: startedAt ?? now,
        capturedAt: now,
      );
      pending.add(item);
      await db.upsertPending(item);
    }
    notifyListeners();
    return message;
  }

  // ---------- confirm inbox ----------
  /// Saves a confirmed item. Returns an error message, or null on success.
  Future<String?> confirm(PendingItem p) async {
    final amount = p.amount;
    if (amount == null || amount <= 0) return 'Add the amount first.';
    final now = DateTime.now().millisecondsSinceEpoch;
    final secs = p.source != Source.notification && p.startedAt != null
        ? ((now - p.startedAt!) / 100).round() / 10
        : null;
    final e = Expense(
      id: p.id,
      amount: (amount * 100).round() / 100,
      item: p.item.trim().isEmpty ? categoryOf(p.category).label : p.item.trim(),
      category: p.category,
      payment: p.payment,
      date: p.date,
      createdAt: now,
      secs: secs,
      source: p.source,
      app: p.app,
    );
    await db.upsertExpense(e);
    await db.deletePending(p.id);
    pending.removeWhere((x) => x.id == p.id);
    expenses.insert(0, e);
    _sortExpenses();

    if (p.category != p.suggested) {
      final word = e.item.toLowerCase().split(RegExp(r'\s+')).first;
      if (word.length >= 3) {
        learned[word] = p.category;
        await db.learn(word, p.category);
      }
    }
    if (p.source != Source.notification) await prefs.setString('lastPayment', p.payment);
    notifyListeners();
    return null;
  }

  Future<void> discard(PendingItem p) async {
    pending.removeWhere((x) => x.id == p.id);
    await db.deletePending(p.id);
    notifyListeners();
  }

  /// Keeps edits made on a confirm card if the app is closed before saving.
  Future<void> persistPending(PendingItem p) => db.upsertPending(p);

  // ---------- expenses ----------
  void _sortExpenses() => expenses.sort((a, b) {
        final d = b.date.compareTo(a.date);
        return d != 0 ? d : b.createdAt.compareTo(a.createdAt);
      });

  Future<void> updateExpense(Expense e) async {
    await db.upsertExpense(e);
    final i = expenses.indexWhere((x) => x.id == e.id);
    if (i >= 0) expenses[i] = e;
    _sortExpenses();
    notifyListeners();
  }

  Future<void> deleteExpense(Expense e) async {
    await db.deleteExpense(e.id);
    expenses.removeWhere((x) => x.id == e.id);
    notifyListeners();
  }

  Future<void> restoreExpense(Expense e) async {
    await db.upsertExpense(e);
    expenses.add(e);
    _sortExpenses();
    notifyListeners();
  }

  void setMonth(String m) {
    month = m;
    notifyListeners();
  }

  void shiftMonth(int delta) {
    final p = month.split('-').map(int.parse).toList();
    setMonth(monthKey(DateTime(p[0], p[1] + delta)));
  }

  List<Expense> expensesIn(String m) => expenses.where((e) => e.date.startsWith(m)).toList();

  // ---------- automatic capture ----------
  Future<void> refreshCaptureStatus() async {
    final on = await capture.isEnabled();
    if (on != captureEnabled) {
      captureEnabled = on;
      notifyListeners();
    }
  }

  /// Pulls notifications the Android service captured and files them.
  Future<int> pollCaptures() async {
    if (_polling) return 0;
    _polling = true;
    var added = 0;
    try {
      final raws = await capture.drain();
      final muted = mutedApps;
      final reader = NotificationParser(parser);
      for (final raw in raws) {
        final app = appName(raw.package, raw.app);
        final text = raw.combined;
        if (muted.contains(raw.package)) {
          await db.addLog(raw.package, app, text, raw.postedAt, 'muted app');
          continue;
        }
        final key = '${raw.package}|$text';
        final seenAt = _seen[key];
        if (seenAt != null && (raw.postedAt - seenAt).abs() < 2 * 60 * 1000) {
          await db.addLog(raw.package, app, text, raw.postedAt, 'repeat, skipped');
          continue;
        }
        _seen[key] = raw.postedAt;

        final r = reader.read(raw);
        switch (r.kind) {
          case NotificationKind.notPayment:
            await db.addLog(raw.package, app, text, raw.postedAt, 'not a payment');
          case NotificationKind.incoming:
            await db.addLog(raw.package, app, text, raw.postedAt, 'money in, skipped');
          case NotificationKind.spending:
          case NotificationKind.transfer:
            final flag = r.kind == NotificationKind.transfer
                ? Flag.transfer
                : assessDuplicate(
                    amount: r.amount!,
                    postedAt: raw.postedAt,
                    package: raw.package,
                    direction: Direction.moneyOut,
                    recent: [
                      for (final p in pending)
                        if (p.amount != null)
                          (amount: p.amount!, at: p.capturedAt, app: p.app, direction: p.direction),
                      for (final e in expenses.take(50))
                        (amount: e.amount, at: e.createdAt, app: e.app, direction: e.direction),
                    ],
                  );
            final item = PendingItem(
              id: newId(),
              amount: r.amount,
              item: r.item,
              category: r.category,
              suggested: r.category,
              payment: r.payment,
              date: r.date,
              source: Source.notification,
              flag: flag,
              app: app,
              raw: text,
              capturedAt: raw.postedAt,
            );
            pending.add(item);
            await db.upsertPending(item);
            added++;
            await db.addLog(raw.package, app, text, raw.postedAt,
                flag == Flag.none ? 'captured' : 'captured (${flag.name})');
        }
      }
    } finally {
      _polling = false;
    }
    if (added > 0) notifyListeners();
    return added;
  }

  // ---------- export ----------
  /// Writes a CSV of the given month (or everything) and opens the share sheet.
  Future<void> exportCsv({String? onlyMonth}) async {
    final list = (onlyMonth == null ? expenses : expensesIn(onlyMonth)).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    String q(String s) => '"${s.replaceAll('"', '""')}"';
    final rows = [
      'Date,Item,Category,Paid with,Amount (RM),Source,App',
      for (final e in list)
        [
          e.date,
          q(e.item),
          q(categoryOf(e.category).label),
          q(paymentLabel(e.payment)),
          e.amount.toStringAsFixed(2),
          e.source.name,
          q(e.app ?? ''),
        ].join(','),
    ];
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/kira-expenses-${onlyMonth ?? 'all'}.csv');
    await file.writeAsString(rows.join('\n'));
    await SharePlus.instance.share(ShareParams(files: [XFile(file.path)], subject: 'Kira expenses'));
  }
}
