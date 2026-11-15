import 'dart:math';

import 'package:intl/intl.dart';

String _pad(int n) => n.toString().padLeft(2, '0');

/// Local date as `YYYY-MM-DD`.
String isoDay(DateTime d) => '${d.year}-${_pad(d.month)}-${_pad(d.day)}';

String daysAgoIso(int n, [DateTime? now]) =>
    isoDay((now ?? DateTime.now()).subtract(Duration(days: n)));

DateTime parseIso(String iso) {
  final p = iso.split('-').map(int.parse).toList();
  return DateTime(p[0], p[1], p[2]);
}

/// `YYYY-MM` of a date.
String monthKey(DateTime d) => '${d.year}-${_pad(d.month)}';

final _money = NumberFormat('#,##0.00', 'en_MY');
String money(num n) => 'RM ${_money.format(n)}';

String monthTitle(String key) {
  final p = key.split('-').map(int.parse).toList();
  return DateFormat('MMMM yyyy').format(DateTime(p[0], p[1]));
}

String dayTitle(String iso, [DateTime? now]) {
  if (iso == daysAgoIso(0, now)) return 'Today';
  if (iso == daysAgoIso(1, now)) return 'Yesterday';
  return DateFormat('EEE, d MMM').format(parseIso(iso));
}

final _rand = Random();
String newId() =>
    '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${_rand.nextInt(1 << 30).toRadixString(36)}';

String capitalize(String s) =>
    s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
