import '../models.dart';
import '../util.dart';

/// Result of reading one piece of quick-entry text.
class ParsedEntry {
  final double? amount;
  final String item;
  final String category;
  final String? payment;
  final String date;
  const ParsedEntry({
    required this.amount,
    required this.item,
    required this.category,
    required this.payment,
    required this.date,
  });
}

/// Keyword lists for Malaysian spending. Longest match wins, so
/// "grabfood" (food) beats "grab" (transport).
const Map<String, List<String>> categoryKeywords = {
  'food': [
    'nasi', 'nasi lemak', 'nasi kandar', 'nasi goreng', 'nasi ayam', 'nasi campur',
    'mee', 'mi', 'maggi', 'roti', 'roti canai', 'teh', 'teh tarik', 'teh o', 'kopi',
    'coffee', 'latte', 'lunch', 'dinner', 'breakfast', 'brunch', 'supper', 'sarapan',
    'makan', 'mamak', 'tapau', 'minum', 'kfc', 'mcd', 'mcdonald', "mcdonald's",
    'starbucks', 'zus', 'tealive', 'chatime', 'boba', 'bubble tea', 'laksa', 'satay',
    'ayam', 'burger', 'pizza', 'sushi', 'dim sum', 'kopitiam', 'cafe', 'snack', 'kuih',
    'cendol', 'durian', 'bakery', 'grabfood', 'grab food', 'foodpanda', 'shopeefood',
    'char kuey teow', 'chicken rice', 'food', 'drinks', 'milo', 'bubur', 'mixed rice',
    'economy rice', 'restaurant', 'restoran',
  ],
  'transport': [
    'grab', 'grabcar', 'petrol', 'minyak', 'ron95', 'ron97', 'ron 95', 'ron 97', 'toll',
    'tol', 'parking', 'parkir', 'lrt', 'mrt', 'monorail', 'ktm', 'ets', 'bus', 'bas',
    'rapid', 'taxi', 'teksi', 'airasia', 'flight', 'car wash', 'servis kereta',
    'car service', 'tayar', 'tyre', 'indrive', 'shell', 'petronas', 'petron', 'caltex',
  ],
  'groceries': [
    'tesco', 'lotus', "lotus's", 'aeon', 'mydin', 'giant', 'jaya grocer',
    'village grocer', '99 speedmart', 'speedmart', 'econsave', 'nsk', 'pasar',
    'pasar malam', 'sayur', 'groceries', 'grocery', 'barang dapur', '7-eleven',
    '7 eleven', '7eleven', 'kk mart', 'familymart', 'family mart', 'lulu', 'hero',
    'beras', 'telur', 'susu',
  ],
  'shopping': [
    'shopee', 'lazada', 'zalora', 'tiktok shop', 'uniqlo', 'h&m', 'baju', 'kasut',
    'shoes', 'shirt', 'ikea', 'mr diy', 'mrdiy', 'daiso', 'popular', 'buku', 'book',
    'books', 'gadget', 'phone case', 'shopping',
  ],
  'bills': [
    'tnb', 'elektrik', 'letrik', 'electric', 'unifi', 'time fibre', 'maxis', 'celcom',
    'digi', 'umobile', 'u mobile', 'astro', 'bil', 'bill', 'bills', 'rent', 'sewa',
    'indah water', 'air selangor', 'syabas', 'insurance', 'insurans', 'takaful',
    'ptptn', 'loan', 'pinjaman', 'prepaid', 'internet', 'wifi', 'jompay',
  ],
  'fun': [
    'netflix', 'spotify', 'youtube premium', 'disney', 'gsc', 'tgv', 'mbo', 'wayang',
    'movie', 'cinema', 'game', 'games', 'steam', 'karaoke', 'gym', 'holiday', 'cuti',
    'hotel', 'concert', 'bowling', 'futsal', 'badminton',
  ],
  'health': [
    'klinik', 'clinic', 'doctor', 'doktor', 'farmasi', 'pharmacy', 'ubat', 'medicine',
    'guardian', 'watsons', 'caring', 'dental', 'gigi', 'hospital', 'vitamin',
    'panadol', 'checkup',
  ],
};

/// Payment words a person might type or say.
const List<List<String>> paymentKeywords = [
  ['cash', 'cash'], ['tunai', 'cash'], ['duit tunai', 'cash'],
  ['tng', 'tng'], ['touch n go', 'tng'], ["touch 'n go", 'tng'], ['touchngo', 'tng'],
  ['tng ewallet', 'tng'], ['ewallet', 'tng'],
  ['grabpay', 'grabpay'], ['grab pay', 'grabpay'],
  ['shopeepay', 'shopeepay'], ['shopee pay', 'shopeepay'], ['spay', 'shopeepay'],
  ['boost', 'boost'],
  ['duitnow', 'duitnow'], ['duit now', 'duitnow'], ['qr', 'duitnow'],
  ['card', 'card'], ['kad', 'card'], ['credit card', 'card'], ['debit card', 'card'],
  ['kad kredit', 'card'], ['visa', 'card'], ['mastercard', 'card'],
  ['mae', 'bank'], ['maybank', 'bank'], ['cimb', 'bank'], ['public bank', 'bank'],
  ['rhb', 'bank'], ['fpx', 'bank'], ['online banking', 'bank'], ['transfer', 'bank'],
];

const List<(String, int)> _dateWords = [
  ('semalam', 1), ('yesterday', 1), ('kelmarin', 2), ('hari ini', 0), ('today', 0), ('tadi', 0),
];

const List<String> _filler = [
  'to', 'ke', 'pakai', 'guna', 'using', 'by', 'with', 'via', 'for', 'untuk', 'rm',
  'ringgit', 'myr', 'bayar', 'paid', 'pay', 'at', 'kat', 'dekat', 'di', 'on',
];

RegExp _wordRe(String kw) =>
    RegExp('(^|[^a-z0-9])${RegExp.escape(kw)}(?=[^a-z0-9]|\$)', caseSensitive: false);

final List<(String, String)> _categoryPairs = [
  for (final e in categoryKeywords.entries)
    for (final kw in e.value) (kw, e.key),
];

/// Reads quick-entry text like "nasi lemak 5" or "semalam petrol 50 kad"
/// without any network call.
class TextParser {
  /// Words the person has re-categorised before (word -> category key).
  final Map<String, String> learned;
  const TextParser({this.learned = const {}});

  static (String, String)? _longest(String text, Iterable<(String, String)> pairs) {
    (String, String)? best;
    for (final p in pairs) {
      if (_wordRe(p.$1).hasMatch(text) && (best == null || p.$1.length > best.$1.length)) {
        best = p;
      }
    }
    return best;
  }

  String guessCategory(String text) {
    final lower = text.toLowerCase();
    for (final w in lower.split(RegExp(r"[^a-z0-9&'-]+"))) {
      final hit = learned[w];
      if (hit != null) return hit;
    }
    return _longest(lower, _categoryPairs)?.$2 ?? 'other';
  }

  static String? guessPayment(String text) =>
      _longest(text.toLowerCase(), paymentKeywords.map((p) => (p[0], p[1])))?.$2;

  /// Finds the amount; returns it with the rest of the text.
  static (double?, String) takeAmount(String input) {
    final s = input.replaceAllMapped(RegExp(r'(\d),(\d{3})(?!\d)'), (m) => '${m[1]}${m[2]}');
    // Hide digits that belong to names, not amounts.
    final masked = s.replaceAllMapped(
      RegExp(r'99\s*speedmart|7[\s-]?eleven|ron\s*9[57]|h&m', caseSensitive: false),
      (m) => m[0]!.replaceAll(RegExp(r'\d'), '#'),
    );
    RegExpMatch? m = RegExp(r'\brm\s*(\d+(?:[.,]\d{1,2})?)', caseSensitive: false).firstMatch(masked) ??
        RegExp(r'(\d+(?:[.,]\d{1,2})?)\s*(?:rm|ringgit|myr)\b', caseSensitive: false).firstMatch(masked);
    double? value;
    int start = -1, end = -1;
    if (m != null) {
      value = double.tryParse(m[1]!.replaceAll(',', '.'));
      start = m.start;
      end = m.end;
    } else {
      final sen = RegExp(r'(\d+)\s*sen\b', caseSensitive: false).firstMatch(masked);
      if (sen != null) {
        value = int.parse(sen[1]!) / 100;
        start = sen.start;
        end = sen.end;
      } else {
        final all = RegExp(r'\d+(?:[.,]\d{1,2})?').allMatches(masked).toList();
        if (all.isNotEmpty) {
          final last = all.last;
          value = double.tryParse(last[0]!.replaceAll(',', '.'));
          start = last.start;
          end = last.end;
        }
      }
    }
    final rest = start >= 0 ? '${s.substring(0, start)} ${s.substring(end)}' : s;
    return (value != null && value > 0 ? value : null, rest);
  }

  ParsedEntry parse(String segment, {DateTime? now}) {
    var rest = segment;
    var days = 0;
    for (final (w, n) in _dateWords) {
      final re = _wordRe(w);
      if (re.hasMatch(rest)) {
        days = n;
        rest = rest.replaceFirstMapped(re, (m) => m[1] ?? '');
      }
    }
    final (amount, afterAmount) = takeAmount(rest);
    rest = afterAmount;
    String? payment;
    final pay = _longest(rest.toLowerCase(), paymentKeywords.map((p) => (p[0], p[1])));
    if (pay != null) {
      payment = pay.$2;
      rest = rest.replaceFirstMapped(_wordRe(pay.$1), (m) => m[1] ?? '');
    }
    final category = guessCategory(segment);
    for (final f in _filler) {
      rest = rest.replaceAllMapped(
        RegExp('(^|\\s)${RegExp.escape(f)}(?=\\s|\$)', caseSensitive: false),
        (m) => m[1] ?? '',
      );
    }
    var item = rest.replaceAll(RegExp(r'[\s,.;:+\-]+'), ' ').trim();
    if (item.isEmpty) item = categoryOf(category).label;
    return ParsedEntry(
      amount: amount,
      item: capitalize(item),
      category: category,
      payment: payment,
      date: daysAgoIso(days, now),
    );
  }

  /// Splits "kopi 4.50, roti canai 2" into separate expenses.
  List<ParsedEntry> parseAll(String text, {DateTime? now}) => text
      .split(RegExp(r'[,;\n]+'))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .map((s) => parse(s, now: now))
      .toList();
}
