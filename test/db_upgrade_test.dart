import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kira/data/db.dart';
import 'package:kira/models.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Directory dir;

  setUpAll(sqfliteFfiInit);
  setUp(() async => dir = await Directory.systemTemp.createTemp('kira_db_test'));
  tearDown(() async {
    try {
      await dir.delete(recursive: true);
    } on FileSystemException {
      // Windows can hold the file briefly; the temp folder is cleaned up later.
    }
  });

  test('an existing version 1 database keeps its expenses as money out', () async {
    final path = p.join(dir.path, 'kira.db');
    final v1 = await databaseFactoryFfi.openDatabase(path,
        options: OpenDatabaseOptions(
          version: 1,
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
            app TEXT
          )''');
          },
        ));
    await v1.insert('expenses', {
      'id': 'old', 'amount': 12.5, 'item': 'Kopi', 'category': 'food', 'payment': 'cash',
      'date': '2026-11-01', 'created_at': 1, 'source': 'quick',
    });
    await v1.close();

    final db = await AppDb.open(path: path, factory: databaseFactoryFfi);
    final list = await db.allExpenses();
    expect(list.single.id, 'old');
    expect(list.single.amount, 12.5);
    expect(list.single.direction, Direction.moneyOut);
    await db.upsertExpense(const Expense(
      id: 'new', amount: 4500, item: 'Gaji', category: 'salary', payment: 'bank',
      date: '2026-11-02', createdAt: 2, direction: Direction.moneyIn,
    ));
    expect((await db.allExpenses()).firstWhere((e) => e.id == 'new').direction, Direction.moneyIn);
    await db.close();
  });

  test('a fresh database stores money in', () async {
    final db = await AppDb.open(path: p.join(dir.path, 'fresh.db'), factory: databaseFactoryFfi);
    await db.upsertExpense(const Expense(
      id: 'a', amount: 20, item: 'Refund', category: 'refund', payment: 'bank',
      date: '2026-11-02', createdAt: 2, direction: Direction.moneyIn,
    ));
    expect((await db.allExpenses()).single.direction, Direction.moneyIn);
    await db.close();
  });
}
