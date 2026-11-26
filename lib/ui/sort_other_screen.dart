import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../util.dart';
import 'app_scope.dart';
import 'kira_theme.dart';

/// Gives each of a month's "Other" records a real type, one tap each. Kira learns each name
/// (as it does for any change of type), so the same name is sorted by itself next time.
///
/// The list is fixed when the screen opens, so a record stays in place (dimmed) once sorted,
/// and tapping its type again puts it back in Other.
class SortOtherScreen extends StatefulWidget {
  /// "2026-11"
  final String month;
  const SortOtherScreen({super.key, required this.month});

  @override
  State<SortOtherScreen> createState() => _SortOtherScreenState();
}

class _SortOtherScreenState extends State<SortOtherScreen> {
  /// The records to sort, by id, largest first.
  List<String>? _ids;

  /// Shown as chips; the rest are under More.
  static const _main = ['food', 'transport', 'groceries', 'shopping', 'bills', 'health'];
  static const _more = ['fun', 'family', 'education', 'insurance'];

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final k = KiraColors.of(context);
    _ids ??= [
      for (final e in (s.expenses
          .where((e) => e.direction == Direction.moneyOut && e.category == 'other' && e.date.startsWith(widget.month))
          .toList()
        ..sort((a, b) => b.amount.compareTo(a.amount))))
        e.id,
    ];
    final byId = {for (final e in s.expenses) e.id: e};
    final records = [for (final id in _ids!) ?byId[id]];
    final sorted = records.where((e) => e.category != 'other').length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Sort Other'),
        actions: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 20),
              child: Text(
                '$sorted of ${records.length} sorted',
                key: const ValueKey('sort-count'),
                style: TextStyle(fontSize: 14, color: k.muted),
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 14),
            child: Text(
              'Pick a type for each one. Kira remembers the name, so next time it is sorted for you.',
              style: TextStyle(fontSize: 14, height: 1.4, color: k.muted),
            ),
          ),
          if (records.isEmpty)
            Padding(
              padding: const EdgeInsets.all(4),
              child: Text('Nothing left in Other.', style: TextStyle(fontSize: 15, color: k.ink)),
            ),
          for (final e in records) ...[
            _SortCard(
              key: ValueKey('sort-${e.id}'),
              record: e,
              main: _main,
              more: _more,
              onPick: (type) => s.updateExpense(e.copyWith(category: type == e.category ? 'other' : type)),
            ),
            const SizedBox(height: 10),
          ],
        ],
      ),
      // Always in reach, however long the list.
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton(
            onPressed: () => Navigator.pop(context),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            child: const Text('Done'),
          ),
        ),
      ),
    );
  }
}

class _SortCard extends StatelessWidget {
  final Expense record;
  final List<String> main;
  final List<String> more;
  final ValueChanged<String> onPick;
  const _SortCard({super.key, required this.record, required this.main, required this.more, required this.onPick});

  @override
  Widget build(BuildContext context) {
    final k = KiraColors.of(context);
    final e = record;
    final done = e.category != 'other';
    final inMore = more.contains(e.category);
    Widget chip(String label, {Color? dot, bool selected = false, Key? key, required VoidCallback onTap}) => Semantics(
          button: true,
          selected: selected,
          child: Material(
            key: key,
            color: selected ? k.ink : k.tile,
            shape: StadiumBorder(side: BorderSide(color: selected ? k.ink : k.rule)),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 40),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (dot != null) ...[
                        Container(width: 8, height: 8, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
                        const SizedBox(width: 7),
                      ],
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                          color: selected ? k.sheet : k.ink,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );

    Future<void> pickMore() async {
      final type = await showModalBottomSheet<String>(
        context: context,
        showDragHandle: true,
        builder: (context) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final key in more)
                ListTile(
                  leading: Icon(categoryOf(key).icon, color: categoryOf(key).color),
                  title: Text(categoryOf(key).label),
                  selected: key == e.category,
                  onTap: () => Navigator.pop(context, key),
                ),
            ],
          ),
        ),
      );
      if (type != null) onPick(type);
    }

    return AnimatedOpacity(
      opacity: done ? 0.55 : 1,
      duration: const Duration(milliseconds: 200),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: BoxDecoration(
          color: k.sheet,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: k.rule),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(e.item, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: k.ink)),
                      const SizedBox(height: 2),
                      Text(
                        '${DateFormat('EEE d MMM').format(parseIso(e.date))}, ${paymentLabel(e.payment)}',
                        style: TextStyle(fontSize: 13, color: k.muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Text(plainMoney(money(e.amount)), style: amountStyle(18, color: k.ink)),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final key in main)
                  chip(
                    categoryOf(key).label,
                    dot: categoryOf(key).color,
                    selected: e.category == key,
                    onTap: () => onPick(key),
                  ),
                chip(
                  inMore ? categoryOf(e.category).label : 'More',
                  dot: inMore ? categoryOf(e.category).color : null,
                  selected: inMore,
                  onTap: inMore ? () => onPick(e.category) : pickMore,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
