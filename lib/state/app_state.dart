import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/capture_channel.dart';
import '../data/csv.dart';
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

  /// Whether Android is running Kira's listener. False when the phone dropped it.
  bool captureConnected = true;

  /// Access is on but nothing is being captured.
  bool get captureStalled => captureEnabled && !captureConnected;

  /// Phone maker, for the keep-running steps.
  String phoneBrand = '';
  bool reading = false;
  String month = monthKey(DateTime.now());

  /// Recently seen notification texts, to skip Android re-posting the same alert.
  final Map<String, int> _seen = {};
  bool _polling = false;

  /// HTTP client for AI reading; tests replace it with a fake.
  final http.Client? aiClient;

  AppState._(this.db, this.capture, this.prefs, this.secure, this.aiClient);

  /// Loads saved data. Tests pass their own database, capture channel and AI client.
  static Future<AppState> load({AppDb? db, CaptureChannel? capture, http.Client? aiClient}) async {
    final s = AppState._(
      db ?? await AppDb.open(),
      capture ?? CaptureChannel(),
      await SharedPreferences.getInstance(),
      const FlutterSecureStorage(),
      aiClient,
    );
    s.expenses = await s.db.allExpenses();
    s.pending = await s.db.allPending();
    s.learned = await s.db.learned();
    await s._tidyNames();
    try {
      s.apiKey = await s.secure.read(key: 'anthropic_api_key');
    } catch (_) {
      s.apiKey = null;
    }
    s.phoneBrand = await s.capture.manufacturer();
    await s.refreshCaptureStatus();
    s.capture.onNewCapture(s.pollCaptures);
    return s;
  }

  /// Records read from notifications by older versions can end in "successfully" or
  /// "berjaya". Removes those words; names typed by hand are left alone.
  Future<void> _tidyNames() async {
    for (final (i, e) in expenses.indexed) {
      if (e.source != Source.notification) continue;
      final name = withoutStatusWords(e.item);
      if (name == e.item) continue;
      expenses[i] = e.copyWith(item: name);
      await db.upsertExpense(expenses[i]);
    }
    for (final p in pending) {
      if (p.source != Source.notification) continue;
      final name = withoutStatusWords(p.item);
      if (name == p.item) continue;
      p.item = name;
      await db.upsertPending(p);
    }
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

  /// Light, dark, or whatever the phone uses (the default).
  ThemeMode get themeMode => switch (prefs.getString('theme')) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };
  Future<void> setThemeMode(ThemeMode mode) async {
    await prefs.setString('theme', mode.name);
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
        final ai = await AiParser(apiKey!, client: aiClient).parse(trimmed);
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
      // A learned type only replaces the AI's guess if it is for the same direction.
      final hit = learned[word];
      final cat = source == Source.ai && hit != null && directionOfCategory(hit) == e.direction ? hit : e.category;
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
        direction: e.direction,
      );
      pending.add(item);
      await db.upsertPending(item);
    }
    notifyListeners();
    return message;
  }

  /// Puts [e] in To confirm again for today: same name, amount, type and payment.
  Future<void> again(Expense e) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final item = PendingItem(
      id: newId(),
      amount: e.amount,
      item: e.item,
      category: e.category,
      suggested: e.category,
      payment: e.payment,
      date: isoDay(DateTime.now()),
      source: Source.quick,
      startedAt: now,
      capturedAt: now,
      direction: e.direction,
    );
    pending.add(item);
    await db.upsertPending(item);
    notifyListeners();
  }

  // ---------- confirm inbox ----------
  /// Saves a confirmed item. Returns an error message, or null on success.
  Future<String?> confirm(PendingItem p) async {
    final amount = p.amount;
    if (amount == null || amount <= 0) return 'Add the amount first.';
    final now = DateTime.now().millisecondsSinceEpoch;
    final secs = entrySeconds(p);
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
      direction: p.direction,
    );
    await db.upsertExpense(e);
    await db.deletePending(p.id);
    pending.removeWhere((x) => x.id == p.id);
    expenses.insert(0, e);
    _sortExpenses();

    if (p.category != p.suggested) await _learn(e.item, p.category);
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

  /// Remembers that the first word of [item] means [category].
  Future<void> _learn(String item, String category) async {
    final word = item.toLowerCase().split(RegExp(r'\s+')).first;
    if (word.length < 3) return;
    learned[word] = category;
    await db.learn(word, category);
  }

  Future<void> updateExpense(Expense e) async {
    await db.upsertExpense(e);
    final i = expenses.indexWhere((x) => x.id == e.id);
    // Changing the category of a saved expense teaches Kira too.
    if (i >= 0 && expenses[i].category != e.category) await _learn(e.item, e.category);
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
  /// Checks notification access, and reconnects the listener if the phone dropped it.
  Future<void> refreshCaptureStatus() async {
    final on = await capture.isEnabled();
    var connected = true;
    if (on) {
      connected = await capture.isConnected();
      if (!connected) connected = await capture.reconnect();
    }
    if (on != captureEnabled || connected != captureConnected) {
      captureEnabled = on;
      captureConnected = connected;
      notifyListeners();
    }
  }

  /// Pulls notifications the Android service captured and files them.
  Future<int> pollCaptures() async {
    if (_polling) return 0;
    _polling = true;
    var added = 0;
    var seenAny = false;
    try {
      final raws = await capture.drain();
      seenAny = raws.isNotEmpty;
      final muted = mutedApps;
      final reader = NotificationParser(parser);
      for (final raw in raws) {
        final app = appName(raw.package, raw.app);
        final text = raw.combined;
        if (muted.contains(raw.package)) {
          await db.addLog(raw.package, app, text, raw.postedAt, 'muted app');
          continue;
        }
        // Only skip Android re-posting the *same* notification. An identical
        // alert with a new key may be a second real payment: it goes on to the
        // duplicate check below and is shown flagged, never dropped silently.
        final key = '${raw.package}|${raw.key}|$text';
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
          case NotificationKind.spending:
          case NotificationKind.transfer:
            final flag = r.kind == NotificationKind.transfer
                ? Flag.transfer
                : assessDuplicate(
                    amount: r.amount!,
                    postedAt: raw.postedAt,
                    package: raw.package,
                    direction: r.direction,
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
              direction: r.direction,
            );
            pending.add(item);
            await db.upsertPending(item);
            added++;
            await db.addLog(raw.package, app, text, raw.postedAt,
                [
                  'captured',
                  if (r.direction == Direction.moneyIn) '(money in)',
                  if (flag != Flag.none) '(${flag.name})',
                ].join(' '));
        }
      }
    } finally {
      _polling = false;
    }
    // Also notify when only skipped items arrived, so the capture log refreshes.
    if (seenAny) notifyListeners();
    return added;
  }

  // ---------- export ----------
  /// Writes a CSV of the given month (or everything) and opens the share sheet.
  Future<void> exportCsv({String? onlyMonth}) async {
    final list = (onlyMonth == null ? expenses : expensesIn(onlyMonth)).toList();
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/kira-records-${onlyMonth ?? 'all'}.csv');
    await file.writeAsString(expensesCsv(list));
    await SharePlus.instance.share(ShareParams(files: [XFile(file.path)], subject: 'Kira records'));
  }
}

/// Seconds from starting to type or speak until the entry was added: how long
/// recording took. Time the card then waits in the inbox is not counted.
/// Null for automatic captures.
double? entrySeconds(PendingItem p) {
  final started = p.startedAt;
  if (p.source == Source.notification || started == null) return null;
  return ((p.capturedAt - started) / 100).round() / 10;
}

