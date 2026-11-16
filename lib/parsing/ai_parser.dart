import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models.dart';
import '../util.dart';
import 'text_parser.dart';

class AiParseException implements Exception {
  final String message;
  const AiParseException(this.message);
  @override
  String toString() => message;
}

/// Reads free-form expense notes with Claude, through the Messages API.
/// Used only when the built-in reader can't find an amount or category,
/// and only when the person has added their own API key in Settings.
class AiParser {
  static const _endpoint = 'https://api.anthropic.com/v1/messages';
  static const model = 'claude-opus-5-5';

  final String apiKey;
  final http.Client _client;
  AiParser(this.apiKey, {http.Client? client}) : _client = client ?? http.Client();

  String _prompt(String note, DateTime now) => '''
You read quick money notes (spending or money received) typed or spoken by a person in Malaysia. Notes may mix English and Malay and use local names (mamak, tapau, TNG, Grab, Shopee, 99 Speedmart). Currency is Malaysian ringgit (RM).
Today is ${isoDay(now)}.
Turn the note into a JSON array with one object per record:
{"amount": number in RM or null if not stated, "item": short name of 1-4 words in the note's language, "direction": "in" for money received (salary, side income, refunds, cashback, money from others) or "out" for spending, "category": for "out" one of ${jsonEncode(spendingCategories.map((c) => c.key).toList())}, for "in" one of ${jsonEncode(incomeCategories.map((c) => c.key).toList())}, "payment": one of ${jsonEncode(paymentMethods.map((p) => p.key).toList())} or null if not stated, "date": "YYYY-MM-DD"}
"semalam" means yesterday, "kelmarin" means 2 days ago. "Grab" alone is a ride (transport); GrabFood is food.
"gaji" is salary. Anything without a sign of money received is spending.
Reply with only the JSON array, no other text.

Note: """$note"""''';

  Future<List<ParsedEntry>> parse(String note, {DateTime? now}) async {
    final today = now ?? DateTime.now();
    final http.Response res;
    try {
      res = await _client
          .post(
            Uri.parse(_endpoint),
            headers: {
              'content-type': 'application/json',
              'x-api-key': apiKey,
              'anthropic-version': '2026-10-21',
              // Server-side fallback: if a safety classifier declines, the API
              // retries on a fallback model inside the same call.
              'anthropic-beta': 'server-side-fallback-2026-07-01',
            },
            body: jsonEncode({
              'model': model,
              'max_tokens': 4000,
              // Short extraction job: low effort keeps it fast.
              'output_config': {'effort': 'low'},
              'fallbacks': 'default',
              'messages': [
                {'role': 'user', 'content': _prompt(note.length > 600 ? note.substring(0, 600) : note, today)},
              ],
            }),
          )
          .timeout(const Duration(seconds: 45));
    } on Exception {
      throw const AiParseException('No connection to the AI service.');
    }

    if (res.statusCode == 401 || res.statusCode == 403) {
      throw const AiParseException('The API key was not accepted. Check it in Settings.');
    }
    if (res.statusCode == 429) {
      throw const AiParseException('AI is busy right now. Used the built-in reader.');
    }
    if (res.statusCode != 200) {
      throw AiParseException('AI reading failed (${res.statusCode}).');
    }

    final body = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    if (body['stop_reason'] == 'refusal') {
      throw const AiParseException('AI could not read this note.');
    }
    final text = (body['content'] as List)
        .whereType<Map<String, dynamic>>()
        .where((b) => b['type'] == 'text')
        .map((b) => b['text'] as String)
        .join('\n');
    return decode(text, today);
  }

  /// Turns the model's reply into entries, ignoring anything malformed.
  static List<ParsedEntry> decode(String text, DateTime today) {
    final start = text.indexOf('[');
    final end = text.lastIndexOf(']');
    if (start < 0 || end <= start) throw const AiParseException('AI reply had no expenses.');
    final List<dynamic> list;
    try {
      list = jsonDecode(text.substring(start, end + 1)) as List<dynamic>;
    } on FormatException {
      throw const AiParseException('AI reply could not be read.');
    }
    final isoRe = RegExp(r'^\d{4}-\d{2}-\d{2}$');
    return list.whereType<Map<String, dynamic>>().take(12).map((o) {
      final rawCat = o['category'] is String ? o['category'] as String : '';
      final dir = switch (o['direction']) {
        'in' => Direction.moneyIn,
        'out' => Direction.moneyOut,
        _ => directionOfCategory(rawCat),
      };
      final cat = categoriesFor(dir).any((c) => c.key == rawCat) ? rawCat : otherFor(dir);
      final pay = paymentMethods.any((p) => p.key == o['payment']) ? o['payment'] as String : null;
      final amt = o['amount'] is num && (o['amount'] as num) > 0
          ? ((o['amount'] as num) * 100).round() / 100
          : null;
      final date = o['date'] is String && isoRe.hasMatch(o['date'] as String) ? o['date'] as String : isoDay(today);
      final rawItem = (o['item'] ?? categoryOf(cat).label).toString();
      final item = rawItem.length > 60 ? rawItem.substring(0, 60) : rawItem;
      return ParsedEntry(
          amount: amt, item: capitalize(item), category: cat, payment: pay, date: date, direction: dir);
    }).toList();
  }
}
