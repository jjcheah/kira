import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models.dart';

/// Everything is stored on the phone in one SQLite file. Nothing is uploaded.
class AppDb {
  final Database _db;
  AppDb._(this._db);

  /// [path] and [factory] are for tests; the app uses the defaults.
  static Future<AppDb> open({String? path, DatabaseFactory? factory}) async {
    path ??= p.join(await getDatabasesPath(), 'kira.db');
    final db = await (factory ?? databaseFactory).openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 2,
        onUpgrade: (db, from, _) async {
          // Version 2: records can be money in. Everything saved before is money out.
          if (from < 2) {
            await db.execute("ALTER TABLE expenses ADD COLUMN direction TEXT NOT NULL DEFAULT 'out'");
          }
        },
        onCreate: (db, _) async {
          await db.execute('''
          CREATE TABLE expenses(
            id TEXT PRIMARY KEY,
            amount REAL NOT NULL,
            item TEXT NOT NULL,
            category TEXT NOT NULL,
            payment TEXT NOT NULL,
            date TEXT NOT NULL,
            created_at INTEGER NOT NULL,
            secs REAL,
            source TEXT NOT NULL,
            app TEXT,
            direction TEXT NOT NULL DEFAULT 'out'
          )''');
          await db.execute('CREATE INDEX expenses_date ON expenses(date)');
          await db.execute(
            'CREATE TABLE pending(id TEXT PRIMARY KEY, json TEXT NOT NULL, created_at INTEGER NOT NULL)',
          );
          await db.execute('''
          CREATE TABLE capture_log(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            package TEXT NOT NULL,
            app TEXT NOT NULL,
            text TEXT NOT NULL,
            posted_at INTEGER NOT NULL,
            outcome TEXT NOT NULL
          )''');
          await db.execute('CREATE TABLE learned(word TEXT PRIMARY KEY, category TEXT NOT NULL)');
        },
      ),
    );
    return AppDb._(db);
  }

  Future<void> close() => _db.close();

  // ---- expenses ----
  Future<List<Expense>> allExpenses() async =>
      (await _db.query('expenses', orderBy: 'date DESC, created_at DESC')).map(Expense.fromRow).toList();

  Future<void> upsertExpense(Expense e) =>
      _db.insert('expenses', e.toRow(), conflictAlgorithm: ConflictAlgorithm.replace);

  Future<void> deleteExpense(String id) => _db.delete('expenses', where: 'id = ?', whereArgs: [id]);

  // ---- confirm inbox ----
  Future<List<PendingItem>> allPending() async => (await _db.query(
    'pending',
    orderBy: 'created_at ASC',
  )).map((r) => PendingItem.fromJson(jsonDecode(r['json'] as String) as Map<String, dynamic>)).toList();

  Future<void> upsertPending(PendingItem item) => _db.insert('pending', {
    'id': item.id,
    'json': jsonEncode(item.toJson()),
    'created_at': item.capturedAt,
  }, conflictAlgorithm: ConflictAlgorithm.replace);

  Future<void> deletePending(String id) => _db.delete('pending', where: 'id = ?', whereArgs: [id]);

  // ---- capture log (kept to the latest 300) ----
  Future<void> addLog(String package, String app, String text, int postedAt, String outcome) async {
    await _db.insert('capture_log', {
      'package': package,
      'app': app,
      'text': text,
      'posted_at': postedAt,
      'outcome': outcome,
    });
    await _db.execute(
      'DELETE FROM capture_log WHERE id NOT IN (SELECT id FROM capture_log ORDER BY id DESC LIMIT 300)',
    );
  }

  Future<List<CaptureLogEntry>> log() async =>
      (await _db.query('capture_log', orderBy: 'id DESC')).map(CaptureLogEntry.fromRow).toList();

  Future<void> clearLog() => _db.delete('capture_log');

  // ---- learned categories ----
  Future<Map<String, String>> learned() async => {
    for (final r in await _db.query('learned')) r['word'] as String: r['category'] as String,
  };

  Future<void> learn(String word, String category) =>
      _db.insert('learned', {'word': word, 'category': category}, conflictAlgorithm: ConflictAlgorithm.replace);

  Future<void> clearLearned() => _db.delete('learned');
}
