import 'package:flutter/material.dart';

/// Whether money went out (spending) or came in (salary, refunds...).
enum Direction {
  moneyIn,
  moneyOut;

  /// What gets stored in the database and JSON.
  String get key => this == moneyIn ? 'in' : 'out';
}

Direction directionFromKey(String? key) => key == 'in' ? Direction.moneyIn : Direction.moneyOut;

/// Colour for money coming in.
const Color moneyInColor = Color(0xFF1E8E4E);

/// A type of record. `key` is what gets stored in the database and must not change.
class Category {
  final String key;
  final String label;
  final IconData icon;
  final Color color;
  const Category(this.key, this.label, this.icon, this.color);
}

/// Spending types. Other stays last.
const spendingCategories = <Category>[
  Category('food', 'Food & drinks', Icons.restaurant, Color(0xFFD9822B)),
  Category('transport', 'Transport', Icons.directions_car, Color(0xFF2F6FCF)),
  Category('groceries', 'Groceries', Icons.shopping_basket, Color(0xFF3E9A4B)),
  Category('shopping', 'Shopping', Icons.shopping_bag, Color(0xFFB4479B)),
  Category('bills', 'Bills', Icons.receipt_long, Color(0xFF7A5BC7)),
  Category('fun', 'Fun & leisure', Icons.celebration, Color(0xFFD2475A)),
  Category('health', 'Health', Icons.local_hospital, Color(0xFF1F9AA6)),
  Category('family', 'Family', Icons.family_restroom, Color(0xFFC0675A)),
  Category('education', 'Education', Icons.school, Color(0xFF4A6FA5)),
  Category('insurance', 'Insurance / takaful', Icons.health_and_safety, Color(0xFF6B7F3A)),
  Category('other', 'Other', Icons.more_horiz, Color(0xFF8A948F)),
];

/// Money-in types. Other stays last.
const incomeCategories = <Category>[
  Category('salary', 'Salary', Icons.work, Color(0xFF1E8E4E)),
  Category('side', 'Side income', Icons.storefront, Color(0xFF0F7C8C)),
  Category('refund', 'Refund / cashback', Icons.undo, Color(0xFF8C7A0F)),
  Category('from_others', 'From others', Icons.people, Color(0xFF5E6AD2)),
  Category('other_in', 'Other', Icons.more_horiz, Color(0xFF7D8F86)),
];

List<Category> categoriesFor(Direction d) => d == Direction.moneyIn ? incomeCategories : spendingCategories;

Direction directionOfCategory(String key) =>
    incomeCategories.any((c) => c.key == key) ? Direction.moneyIn : Direction.moneyOut;

/// The catch-all type for a direction.
String otherFor(Direction d) => d == Direction.moneyIn ? 'other_in' : 'other';

Category categoryOf(String key) =>
    spendingCategories.firstWhere((c) => c.key == key,
        orElse: () => incomeCategories.firstWhere((c) => c.key == key, orElse: () => spendingCategories.last));

/// How an expense was paid.
class PaymentMethod {
  final String key;
  final String label;
  const PaymentMethod(this.key, this.label);
}

const paymentMethods = <PaymentMethod>[
  PaymentMethod('cash', 'Cash'),
  PaymentMethod('tng', "Touch 'n Go"),
  PaymentMethod('grabpay', 'GrabPay'),
  PaymentMethod('shopeepay', 'ShopeePay'),
  PaymentMethod('boost', 'Boost'),
  PaymentMethod('duitnow', 'DuitNow QR'),
  PaymentMethod('card', 'Card'),
  PaymentMethod('bank', 'Bank / FPX'),
];

String paymentLabel(String key) => paymentMethods
    .firstWhere((p) => p.key == key, orElse: () => paymentMethods.first)
    .label;

/// Where a record came from.
enum Source { quick, ai, notification }

Source sourceFromName(String? s) =>
    Source.values.firstWhere((v) => v.name == s, orElse: () => Source.quick);

/// Why a captured payment needs a closer look before it counts.
enum Flag {
  none,

  /// Same amount was already captured from another app a few minutes earlier.
  duplicate,

  /// A top-up or a move between the person's own accounts: not spending.
  transfer,
}

Flag flagFromName(String? s) =>
    Flag.values.firstWhere((v) => v.name == s, orElse: () => Flag.none);

/// A saved expense.
class Expense {
  final String id;
  final double amount;
  final String item;
  final String category;
  final String payment;

  /// Local date, `YYYY-MM-DD`.
  final String date;
  final int createdAt;

  /// Seconds from starting the entry to saving it (quick entry only).
  final double? secs;
  final Source source;

  /// App that sent the payment notification, if captured automatically.
  final String? app;

  /// Money out (spending) or money in.
  final Direction direction;

  const Expense({
    required this.id,
    required this.amount,
    required this.item,
    required this.category,
    required this.payment,
    required this.date,
    required this.createdAt,
    this.secs,
    this.source = Source.quick,
    this.app,
    this.direction = Direction.moneyOut,
  });

  Map<String, Object?> toRow() => {
        'id': id,
        'amount': amount,
        'item': item,
        'category': category,
        'payment': payment,
        'date': date,
        'created_at': createdAt,
        'secs': secs,
        'source': source.name,
        'app': app,
        'direction': direction.key,
      };

  factory Expense.fromRow(Map<String, Object?> r) => Expense(
        id: r['id'] as String,
        amount: (r['amount'] as num).toDouble(),
        item: r['item'] as String,
        category: r['category'] as String,
        payment: r['payment'] as String,
        date: r['date'] as String,
        createdAt: r['created_at'] as int,
        secs: (r['secs'] as num?)?.toDouble(),
        source: sourceFromName(r['source'] as String?),
        app: r['app'] as String?,
        direction: directionFromKey(r['direction'] as String?),
      );

  Expense copyWith({
    double? amount,
    String? item,
    String? category,
    String? payment,
    String? date,
    Direction? direction,
  }) =>
      Expense(
        id: id,
        amount: amount ?? this.amount,
        item: item ?? this.item,
        category: category ?? this.category,
        payment: payment ?? this.payment,
        date: date ?? this.date,
        createdAt: createdAt,
        secs: secs,
        source: source,
        app: app,
        direction: direction ?? this.direction,
      );
}

/// A captured or typed expense waiting in the confirm inbox.
class PendingItem {
  final String id;
  double? amount;
  String item;
  String category;

  /// The category the reader guessed; if the person changes it, the app learns.
  final String suggested;
  String payment;
  String date;
  final Source source;
  final Flag flag;

  /// When the person started typing or speaking (quick entry only).
  final int? startedAt;
  final String? app;

  /// The original notification text, so the person can see what was read.
  final String? raw;
  final int capturedAt;

  /// Money out (spending) or money in.
  Direction direction;

  PendingItem({
    required this.id,
    required this.amount,
    required this.item,
    required this.category,
    required this.suggested,
    required this.payment,
    required this.date,
    required this.source,
    this.flag = Flag.none,
    this.startedAt,
    this.app,
    this.raw,
    required this.capturedAt,
    this.direction = Direction.moneyOut,
  });

  /// Flips between money in and out, keeping the type valid for the new direction:
  /// Kira's first suggestion if it belongs there, then [guessedCategory], otherwise that direction's Other.
  void switchDirection(Direction d, String guessedCategory) {
    direction = d;
    bool fits(String k) => directionOfCategory(k) == d && categoryOf(k).key == k;
    category = fits(suggested)
        ? suggested
        : fits(guessedCategory)
            ? guessedCategory
            : otherFor(d);
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'amount': amount,
        'item': item,
        'category': category,
        'suggested': suggested,
        'payment': payment,
        'date': date,
        'source': source.name,
        'flag': flag.name,
        'startedAt': startedAt,
        'app': app,
        'raw': raw,
        'capturedAt': capturedAt,
        'direction': direction.key,
      };

  factory PendingItem.fromJson(Map<String, dynamic> j) => PendingItem(
        id: j['id'] as String,
        amount: (j['amount'] as num?)?.toDouble(),
        item: j['item'] as String? ?? '',
        category: j['category'] as String? ?? 'other',
        suggested: j['suggested'] as String? ?? 'other',
        payment: j['payment'] as String? ?? 'cash',
        date: j['date'] as String,
        source: sourceFromName(j['source'] as String?),
        flag: flagFromName(j['flag'] as String?),
        startedAt: j['startedAt'] as int?,
        app: j['app'] as String?,
        raw: j['raw'] as String?,
        capturedAt: j['capturedAt'] as int,
        direction: directionFromKey(j['direction'] as String?),
      );
}

/// One notification the capture service saw, for the capture log screen.
class CaptureLogEntry {
  final int id;
  final String package;
  final String app;
  final String text;
  final int postedAt;

  /// What the app did with it: captured, ignored-incoming, ignored-no-payment, duplicate-repost, muted-app.
  final String outcome;

  const CaptureLogEntry({
    required this.id,
    required this.package,
    required this.app,
    required this.text,
    required this.postedAt,
    required this.outcome,
  });

  factory CaptureLogEntry.fromRow(Map<String, Object?> r) => CaptureLogEntry(
        id: r['id'] as int,
        package: r['package'] as String,
        app: r['app'] as String,
        text: r['text'] as String,
        postedAt: r['posted_at'] as int,
        outcome: r['outcome'] as String,
      );
}
