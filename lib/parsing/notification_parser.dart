import '../models.dart';
import '../util.dart';
import 'text_parser.dart';

/// A notification with no amount the same app showed shortly before a payment, such as
/// Grab's "Your food is on the way". It says what the payment was for.
class EarlierNote {
  final String title;
  final String text;

  /// Android notification channel; offers come on their own channel.
  final String channel;
  final int postedAt;
  const EarlierNote({required this.title, required this.text, this.channel = '', required this.postedAt});

  factory EarlierNote.fromJson(Map<String, dynamic> j) => EarlierNote(
        title: j['title'] as String? ?? '',
        text: j['text'] as String? ?? '',
        channel: j['channel'] as String? ?? '',
        postedAt: (j['postedAt'] as num?)?.toInt() ?? 0,
      );
}

/// A raw notification as the Android capture service hands it over.
class RawNotification {
  final String package;

  /// Android's id for this notification. A re-post of the same alert keeps it;
  /// a new payment gets a new one.
  final String key;
  final String app;
  final String title;
  final String text;
  final int postedAt;

  /// The app's recent notifications with no amount, oldest first.
  final List<EarlierNote> earlier;

  /// The listener missed it when it came, and read it later from the notifications still on the phone.
  final bool late;
  const RawNotification({
    required this.package,
    this.key = '',
    required this.app,
    required this.title,
    required this.text,
    required this.postedAt,
    this.earlier = const [],
    this.late = false,
  });

  factory RawNotification.fromJson(Map<String, dynamic> j) => RawNotification(
        package: j['package'] as String? ?? '',
        key: j['key'] as String? ?? '',
        app: j['app'] as String? ?? '',
        title: j['title'] as String? ?? '',
        text: j['text'] as String? ?? '',
        postedAt: (j['postedAt'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
        earlier: [
          for (final e in (j['earlier'] as List?) ?? const [])
            if (e is Map) EarlierNote.fromJson(Map<String, dynamic>.from(e)),
        ],
        late: j['late'] == true,
      );

  String get combined => [title, text].where((s) => s.trim().isNotEmpty).join('\n');
}

/// What the parser decided about a notification.
enum NotificationKind { spending, transfer, incoming, notPayment }

class NotificationReading {
  final NotificationKind kind;
  final double? amount;
  final String item;
  final String category;
  final String payment;
  final String date;

  /// Money in for incoming payments and transfers from your own account.
  final Direction direction;
  const NotificationReading({
    required this.kind,
    this.amount,
    this.item = '',
    this.category = 'other',
    this.payment = 'bank',
    this.date = '',
    this.direction = Direction.moneyOut,
  });
}

/// Friendly names for apps whose package names are known. Anything else
/// falls back to the label Android reports.
const Map<String, String> knownApps = {
  'tngdigital': "Touch 'n Go",
  'grabtaxi': 'Grab',
  'shopee': 'Shopee',
  'boost': 'Boost',
  'maybank': 'Maybank MAE',
  'cimb': 'CIMB',
  'publicbank': 'Public Bank',
  'rhb': 'RHB',
  'hongleong': 'Hong Leong',
  'ambank': 'AmBank',
  'bigpay': 'BigPay',
  'bankislam': 'Bank Islam',
};

String appName(String package, String reported) {
  final p = package.toLowerCase();
  for (final e in knownApps.entries) {
    if (p.contains(e.key)) return e.value;
  }
  return reported.isNotEmpty ? reported : package;
}

final _amountRe = RegExp(r'(?:RM|MYR)\s?([\d,]+(?:\.\d{1,2})?)', caseSensitive: false);

/// Package or label words of banks and e-wallets. Their alerts are trusted on
/// ordinary payment words; other apps (email, chat, shops, social) mention RM in
/// offers and job ads all day, so they must say plainly that money moved.
const _moneyAppWords = [
  'bank', 'pay', 'wallet', 'tngdigital', 'grabtaxi', 'shopee', 'boost', 'maybank', 'm2u', 'cimb', 'rhb',
  'hongleong', 'ambank', 'affin', 'alliance', 'bsn', 'muamalat', 'rakyat', 'ocbc', 'uob', 'hsbc', 'setel',
];

bool isMoneyApp(String package, String label) {
  final p = package.toLowerCase();
  final l = label.toLowerCase();
  return _moneyAppWords.any(p.contains) || ['bank', 'pay', 'wallet'].any(l.contains);
}

/// Wording that says money left, for apps that are not banks or e-wallets.
/// Not "you'll be charged" or "any meal purchase": those are reminders and offers.
final _paidClearly = RegExp(
  r"\byou(?:'ve| have)? (?:paid|spent|been charged)\b"
  r'|\b(?:has|have) been (?:paid|charged|debited|deducted)\b'
  r'|\bwas (?:charged|debited|deducted|paid)\b'
  r'|\bdebited (?:from|rm|myr)|\bdeducted from\b|\bcharged to your\b'
  r'|\bpayment (?:is |was |has been )?(?:successful|completed|approved|accepted)\b'
  r'|\bsuccessful(?:ly)? (?:paid|payment|purchase|transaction)\b'
  r'|\breceived your payment\b|\btransaction alert\b|\bfpx payment\b|\bpurchase of (?:rm|myr)'
  r'|\bpembayaran\b.{0,60}\bberjaya\b|\btelah (?:dibayar|ditolak|didebitkan)\b|\btelah membayar\b',
);

/// Wording that says money arrived, for apps that are not banks or e-wallets.
/// "Salary" or "rewards" alone is a job ad or a loyalty offer.
final _receivedClearly = RegExp(
  r"\byou(?:'ve| have)? received\b|\breceived (?:rm|myr|from)\b|\b(?:has|have) been (?:credited|refunded)\b"
  r'|\bcredited (?:to|into)\b|\brefund of (?:rm|myr)|\btransferred to you\b|\bdikreditkan\b|\badded to your\b',
);

/// The first amount above zero. Malaysian SMS start with their own cost, "RM0".
RegExpMatch? _firstAmount(String body) {
  for (final m in _amountRe.allMatches(body)) {
    if ((double.tryParse(m[1]!.replaceAll(',', '')) ?? 0) > 0) return m;
  }
  return null;
}

/// Money coming in. Recorded as money in, not spending.
const _incoming = [
  'received', 'you have received', 'credited', 'refund', 'refunded', 'cashback',
  'cash back', 'terima', 'diterima', 'dikreditkan', 'sent you', 'transferred to you',
  'incoming', 'salary', 'gaji', 'reward',
];

/// Words that show money actually moved out.
const _outgoing = [
  'paid', 'payment', 'spent', 'purchase', 'debited', 'deducted', 'charged',
  'transaction', 'transferred', 'sent', 'successful', 'pembayaran', 'bayaran',
  'dibayar', 'membayar', 'berjaya', 'ditolak', 'top up', 'topup', 'top-up', 'reload',
  'tambah nilai', 'auto-debit', 'auto debit', 'autodebit', 'withdrawal',
  'pindahan', 'transfer', 'duitnow to',
];

/// Money moved into the person's own e-wallet or account. Not spending.
const _ownTransfer = [
  'top up', 'topup', 'top-up', 'reload', 'reloaded', 'tambah nilai', 'add money',
  'added to your', 'own account', 'akaun sendiri', 'to your ewallet', 'to your e-wallet',
];

const _walletNames = [
  "touch 'n go", 'touch n go', 'tng', 'grabpay', 'shopeepay', 'boost', 'bigpay', 'ewallet', 'e-wallet',
  // GrabPay's company name on FPX ("FPX Payment RM50.00 to GPAY NETWORK (M) SDN BHD").
  'gpay network',
];

/// Words that show the person paid, so the notification is not money in.
const _paidOut = ['paid', 'pembayaran', 'spent', 'debited', 'membayar', 'purchase', 'charged', 'deducted'];

/// "Payment" is money out unless someone sent it to you ("a payment of RM50 from AHMAD").
const _paymentWords = ['payment', 'bayaran'];
const _sentBy = ['from ', 'daripada '];

/// Received, but not money.
const _notMoney = ['voucher', 'baucar', 'points', 'mata ganjaran'];

/// Marketing words; only skipped when no outgoing word is present.
const _promo = ['promo', 'voucher', 'deal', 'discount', 'off ', '% off', 'win ', 'claim', 'jom'];

/// Words that show money actually arrived, so the promotion check doesn't drop it.
const _arrived = [
  'received', 'credited', 'refunded', 'diterima', 'dikreditkan', 'transferred to you', 'sent you',
  'added to your', 'ke akaun anda',
];

/// Money only set aside, not spent yet ("RM7.30 is currently on hold"). The
/// real charge comes in its own notification once the service is complete.
const _hold = ['on hold', 'only be charged', 'pre-auth', 'preauth', 'ditahan'];

bool _hasAny(String lower, List<String> words) => words.any(lower.contains);

/// Reads Malaysian bank and e-wallet payment notifications.
class NotificationParser {
  final TextParser text;
  const NotificationParser(this.text);

  NotificationReading read(RawNotification n) {
    final body = n.combined;
    final lower = body.toLowerCase();
    final m = _firstAmount(body);
    if (m == null) return const NotificationReading(kind: NotificationKind.notPayment);
    final amount = double.parse(m[1]!.replaceAll(',', ''));
    final strict = !isMoneyApp(n.package, n.app);

    // "Terima kasih" is thank you, not "receive". The sender's own reference can say anything.
    final cue = lower.replaceAll('terima kasih', ' ');
    final head = cue.split(RegExp(r'\b(?:ref|reference|rujukan)\b')).first;
    final paidOut = _hasAny(head, _paidOut) || (_hasAny(head, _paymentWords) && !_hasAny(head, _sentBy));
    if (_hasAny(cue, _incoming) && !paidOut && (!strict || _receivedClearly.hasMatch(cue))) {
      if (_hasAny(cue, _notMoney) || (_hasAny(lower, _promo) && !_hasAny(lower, _arrived))) {
        return const NotificationReading(kind: NotificationKind.notPayment);
      }
      return _incomingReading(n, body, lower, amount);
    }
    if (!_hasAny(lower, _outgoing) || _hasAny(lower, _hold) || (strict && !_paidClearly.hasMatch(lower))) {
      return const NotificationReading(kind: NotificationKind.notPayment);
    }
    if (_hasAny(lower, _promo) && !_hasAny(lower, ['paid', 'debited', 'pembayaran', 'successful', 'berjaya'])) {
      return const NotificationReading(kind: NotificationKind.notPayment);
    }

    final found = _merchant(body);
    // Paying an e-wallet from a bank app is a top-up, not spending.
    final toWallet = found != null && _hasAny(found.toLowerCase(), _walletNames);
    final transfer = _hasAny(lower, _ownTransfer) || toWallet;
    final app = appName(n.package, n.app);
    // Grab charges a meal and a ride with the same words; its notes just before tell them apart.
    final usedFor = transfer ? null : _usedFor(n);
    final merchant = found ?? (transfer ? 'Top-up' : (usedFor == 'food' && app == 'Grab' ? 'GrabFood' : app));
    final category = usedFor ?? text.guessCategory('$merchant $body', direction: Direction.moneyOut);
    return NotificationReading(
      kind: transfer ? NotificationKind.transfer : NotificationKind.spending,
      amount: amount,
      item: capitalize(merchant),
      category: category,
      payment: _payment(n.package, lower),
      date: isoDay(DateTime.fromMillisecondsSinceEpoch(n.postedAt)),
    );
  }

  NotificationReading _incomingReading(RawNotification n, String body, String lower, double amount) {
    final app = appName(n.package, n.app);
    final sender = _sender(body);
    // Moving money between your own accounts is not income.
    final own = _hasAny(lower, ['own account', 'akaun sendiri']);
    var category = text.guessCategory('${sender ?? ''} $body', direction: Direction.moneyIn);
    if (category == otherFor(Direction.moneyIn)) category = 'from_others';
    return NotificationReading(
      kind: own ? NotificationKind.transfer : NotificationKind.incoming,
      direction: Direction.moneyIn,
      amount: amount,
      item: capitalize(sender ?? app),
      category: category,
      payment: _payment(n.package, lower),
      date: isoDay(DateTime.fromMillisecondsSinceEpoch(n.postedAt)),
    );
  }

  /// 'food' or 'transport' when the app's latest note from the last [_noteWindow] says the
  /// payment was a meal or a ride; null when nothing says. Offers don't count.
  static String? _usedFor(RawNotification n) {
    for (final e in n.earlier.reversed) {
      final age = n.postedAt - e.postedAt;
      if (age < -60 * 1000 || age > _noteWindow.inMilliseconds) continue;
      if (e.channel.toLowerCase().contains('offer')) continue;
      final lower = '${e.title}\n${e.text}'.toLowerCase();
      if (_foodNote.hasMatch(lower)) return 'food';
      if (_rideNote.hasMatch(lower)) return 'transport';
    }
    return null;
  }

  static const _noteWindow = Duration(hours: 2);

  /// Food first: a food order's notes may mention the driver too.
  static final _foodNote = RegExp(r'\b(food|grabfood|grabmart|restaurant|restoran|makanan|order is ready)\b');
  static final _rideNote = RegExp(r'\b(driver|ride|trip|pick-?up|arriving|arrived|pemandu|perjalanan)\b');

  /// The merchant usually follows "to", "at" or "kepada".
  static String? _merchant(String body) =>
      _nameAfter(body, r'\b(?:to|at|kepada|di|for|merchant:?)\s+(?=([A-Za-z0-9&][^\n.,;!]{1,40}))');

  /// Who sent the money usually follows "from" or "daripada".
  static String? _sender(String body) => _nameAfter(body, r'\b(?:from|daripada)\s+(?=([A-Za-z0-9&][^\n.,;!]{1,40}))');

  /// The first name that follows [pattern]. "to your Debit Card … at TNG EWALLET TOP" and
  /// "DuitNow to Acct RM 450.00 to TAN …" name the person's own account first, so those
  /// are passed over for the next one.
  static String? _nameAfter(String body, String pattern) {
    for (final m in RegExp(pattern, caseSensitive: false).allMatches(body)) {
      var s = m[1]!;
      s = s.split(RegExp(
        r'\s+(?:on|using|via|with|ref|from|dengan|pada|melalui|is|was|has|successfully|successful|accepted|berjaya|telah)\b',
        caseSensitive: false,
      )).first;
      s = s.replaceAll(_amountRe, '').trim();
      // "TAN SHAYAN SHUH/United Ove": the bank comes after the slash. "A/L" and "S/O" are part of a name.
      s = s.replaceFirst(RegExp(r'\s*/(?![lpo]\b)[^/]*$', caseSensitive: false), '').trim();
      if (s.isEmpty || RegExp(r'^(your|you|akaun|account|acct)\b', caseSensitive: false).hasMatch(s)) continue;
      // "for booking A-A3DALC…" or "for order 2311AB…" names a reference, not a merchant.
      if (RegExp(r'^(booking|order|tempahan|pesanan)\b', caseSensitive: false).hasMatch(s)) continue;
      return s.length > 40 ? s.substring(0, 40).trim() : s;
    }
    return null;
  }

  static String _payment(String package, String lower) {
    final p = package.toLowerCase();
    if (lower.contains('duitnow')) return 'duitnow';
    if (p.contains('tngdigital')) return 'tng';
    if (p.contains('grab')) return 'grabpay';
    if (p.contains('shopee')) return 'shopeepay';
    if (p.contains('boost')) return 'boost';
    if (_hasAny(lower, ['card', 'kad', 'visa', 'mastercard', 'debit card', 'credit card'])) return 'card';
    return 'bank';
  }
}

/// A merchant name without the status words older versions kept at its end:
/// "ZUS Coffee successfully" becomes "ZUS Coffee", "Mydin telah berjaya" becomes "Mydin".
String withoutStatusWords(String name) {
  final tail = RegExp(r'\s+(?:successfully|successful|accepted|berjaya|telah|is|was|has)$', caseSensitive: false);
  var s = name.trim();
  while (tail.hasMatch(s)) {
    s = s.replaceFirst(tail, '').trim();
  }
  return s.isEmpty ? name : s;
}

/// Decides whether a new capture repeats one already captured or saved.
/// A payment often shows up twice: once from the bank and once from the
/// e-wallet or merchant app, within a few minutes of each other.
Flag assessDuplicate({
  required double amount,
  required int postedAt,
  required String package,
  required Direction direction,
  required Iterable<({double amount, int at, String? app, Direction direction})> recent,
  Duration window = const Duration(minutes: 15),
}) {
  for (final r in recent) {
    // Paying RM50 and receiving RM50 are two different records.
    if (r.direction == direction &&
        (r.amount - amount).abs() < 0.005 &&
        (r.at - postedAt).abs() <= window.inMilliseconds) {
      return Flag.duplicate;
    }
  }
  return Flag.none;
}
