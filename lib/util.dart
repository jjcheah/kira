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

final _whole = NumberFormat('#,##0', 'en_MY');

/// A forecast figure: the size of [v], to the nearest RM 10, no cents ("RM 3,640").
String aboutMoney(double v) => 'RM ${_whole.format((v.abs() / 10).round() * 10)}';

/// A rough amount: the size of [v] in whole ringgit ("RM 28").
String roughMoney(double v) => 'RM ${_whole.format(v.abs().round())}';

/// 1st, 2nd, 3rd, 4th ... 11th, 12th, 13th ... 21st.
String ordinalDay(int d) {
  if (d % 100 >= 11 && d % 100 <= 13) return '${d}th';
  return switch (d % 10) { 1 => '${d}st', 2 => '${d}nd', 3 => '${d}rd', _ => '${d}th' };
}
