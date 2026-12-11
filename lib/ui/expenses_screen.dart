import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../state/month_totals.dart';
import '../util.dart';
import 'app_scope.dart';
import 'expense_sheet.dart';
import 'kira_theme.dart';
import 'motion.dart';
import 'tab_pager.dart';

/// The History tab: the month's In, Out and Left, then every saved record as a ledger,
/// grouped by day. Amounts here leave out "RM".
class ExpensesScreen extends StatefulWidget {
  const ExpensesScreen({super.key});
  @override
  State<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends State<ExpensesScreen> {
  String _query = '';
  bool _searching = false;

  /// The records on screen last time, and for which month and search. A record that was not
  /// there before (a new one, or one brought back with Undo) slides into place; changing the
  /// month or the search does not count.
  Set<String> _shown = {};
  String? _shownFor;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final k = KiraColors.of(context);
    final q = _query.toLowerCase();
    final all = s.expensesIn(s.month);
    final list = all.where((e) {
      if (q.isEmpty) return true;
      return e.item.toLowerCase().contains(q) ||
          categoryOf(e.category).label.toLowerCase().contains(q) ||
          paymentLabel(e.payment).toLowerCase().contains(q) ||
          (e.app ?? '').toLowerCase().contains(q);
    }).toList();

    final groups = <String, List<Expense>>{};
    for (final e in list) {
      groups.putIfAbsent(e.date, () => []).add(e);
    }
    final atLatest = s.month.compareTo(monthKey(DateTime.now())) >= 0;
    final ids = {for (final e in list) e.id};
    final view = '${s.month}|$q';
    final fresh = view == _shownFor ? ids.difference(_shown) : const <String>{};
    _shown = ids;
    _shownFor = view;

    Widget circle({required String tooltip, required IconData icon, VoidCallback? onPressed}) => IconButton(
          tooltip: tooltip,
          onPressed: onPressed,
          icon: Icon(icon, size: 22),
          style: IconButton.styleFrom(
            backgroundColor: k.sheet,
            foregroundColor: k.ink,
            disabledBackgroundColor: k.sheet.withValues(alpha: 0.5),
            fixedSize: const Size(44, 44),
          ),
        );

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 60,
        titleSpacing: 16,
        centerTitle: false,
        title: _searching
            ? TextField(
                autofocus: true,
                style: const TextStyle(fontSize: 17),
                decoration: InputDecoration(
                  hintText: 'Search records',
                  prefixIcon: Icon(Icons.search, color: k.muted),
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                ),
                onChanged: (v) => setState(() => _query = v),
              )
            : null,
        actions: [
          circle(
            tooltip: _searching ? 'Close search' : 'Search',
            icon: _searching ? Icons.close : Icons.search,
            onPressed: () => setState(() {
              _searching = !_searching;
              _query = '';
            }),
          ),
          const SizedBox(width: 8),
          circle(tooltip: 'Add record', icon: Icons.add, onPressed: () => showExpenseSheet(context)),
          const SizedBox(width: 16),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 24 + MediaQuery.paddingOf(context).bottom),
        children: [
          if (!_searching) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 0, 14),
              child: Row(
                children: [
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Semantics(header: true, child: Text(monthTitle(s.month), style: largeTitle.copyWith(color: k.ink))),
                    ),
                  ),
                  const SizedBox(width: 8),
                  circle(tooltip: 'Previous month', icon: Icons.chevron_left, onPressed: () => s.shiftMonth(-1)),
                  const SizedBox(width: 8),
                  circle(tooltip: 'Next month', icon: Icons.chevron_right, onPressed: atLatest ? null : () => s.shiftMonth(1)),
                ],
              ),
            ),
            Grouped(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
              children: [_Totals(totals: monthTotals(all))],
            ),
            if (all.any((e) => e.source == Source.notification))
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
                child: Row(
                  key: const ValueKey('bolt-note'),
                  children: [
                    Icon(Icons.bolt, size: 14, color: k.muted),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text('Read from a payment notification', style: TextStyle(fontSize: 13, color: k.muted)),
                    ),
                  ],
                ),
              ),
          ],
          if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Text(
                _query.isEmpty ? 'Nothing recorded for ${monthTitle(s.month)}.' : 'No records match "$_query".',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 15, color: k.muted),
              ),
            ),
          for (final g in groups.entries) ...[
            _DayHeading(date: g.key, records: g.value),
            Grouped(
              indent: 64,
              children: [
                for (final e in g.value)
                  SlipMotion(key: ValueKey('row-${e.id}'), enter: fresh.contains(e.id), child: LedgerRow(e)),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// In, Out and Left side by side, each under a short rule in its bar colour.
/// In, Out and Left, then one bar for the month's money in: the ink part went out, the
/// kunyit part is left. Over budget, the bar is all ink. With no money in there is no bar.
class _Totals extends StatelessWidget {
  final MonthTotals totals;
  const _Totals({required this.totals});

  @override
  Widget build(BuildContext context) {
    final k = KiraColors.of(context);
    // Before any money in is recorded there is nothing to be over, so Left stays blank.
    final noIn = totals.moneyIn < 0.005;
    final over = !noIn && totals.left <= -0.005;
    Widget swatch(Color c) => Container(
          width: 9,
          height: 9,
          margin: const EdgeInsets.only(right: 6),
          decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(2)),
        );
    // Each figure rolls to its new value; null shows a dash (nothing to work out yet).
    Widget column(String label, double? value, String Function(double) show, Color color, {Color? dot}) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (dot != null) swatch(dot),
                  Flexible(child: Text(label, style: TextStyle(fontSize: 13, color: k.muted))),
                ],
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: value == null
                    ? Text('–', maxLines: 1, style: amountStyle(20, color: color))
                    : CountTo(
                        value,
                        builder: (context, v) => Text(show(v), maxLines: 1, style: amountStyle(20, color: color)),
                      ),
              ),
            ],
          ),
        );
    final spent = noIn ? 0.0 : (totals.moneyOut / totals.moneyIn).clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            column('In', totals.moneyIn, (v) => '+ ${plainMoney(money(v))}', k.moneyIn),
            const SizedBox(width: 12),
            column('Out', totals.moneyOut, (v) => plainMoney(money(v)), k.ink, dot: noIn ? null : k.ink),
            const SizedBox(width: 12),
            column(
              over ? 'Over' : 'Left',
              noIn ? null : totals.left.abs() < 0.005 ? 0 : totals.left.abs(),
              (v) => over ? '− ${plainMoney(money(v))}' : plainMoney(money(v)),
              noIn ? k.muted : over ? k.cili : k.ink,
              dot: noIn || over ? null : k.kunyit,
            ),
          ],
        ),
        if (!noIn)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Semantics(
              key: const ValueKey('month-bar'),
              container: true,
              label: over
                  ? 'Spent more than came in'
                  : 'Spent ${(spent * 100).round()} percent of what came in',
              excludeSemantics: true,
              child: GrowTo(
                spent,
                builder: (context, v) => SplitBar(value: v, first: k.ink, rest: k.kunyit),
              ),
            ),
          ),
      ],
    );
  }
}

/// "Today, Tue 17 Nov", "Yesterday, Mon 16 Nov" or "Sat 14 Nov".
String dayHeading(String iso, [DateTime? now]) {
  final full = DateFormat('EEE d MMM').format(parseIso(iso));
  final near = dayTitle(iso, now);
  return near == 'Today' || near == 'Yesterday' ? '$near, $full' : full;
}

/// The day, and what went out (and came in) that day. Wraps under itself on narrow phones.
class _DayHeading extends StatelessWidget {
  final String date;
  final List<Expense> records;
  const _DayHeading({required this.date, required this.records});

  @override
  Widget build(BuildContext context) {
    final k = KiraColors.of(context);
    var out = 0.0, inn = 0.0;
    for (final e in records) {
      e.direction == Direction.moneyIn ? inn += e.amount : out += e.amount;
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 26, 4, 8),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.end,
        spacing: 12,
        children: [
          Semantics(header: true, child: Text(dayHeading(date), style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: k.ink))),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (inn > 0) ...[
                  Text(
                    '+ ${plainMoney(money(inn))}',
                    style: amountStyle(17, color: k.moneyIn),
                  ),
                  const SizedBox(width: 10),
                ],
                if (out > 0 || inn == 0)
                  Text(
                    plainMoney(money(out)),
                    style: amountStyle(17, color: k.muted),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One saved record: a neutral category tile, what and how it was paid (a bolt when Kira
/// read it from a notification), the amount without "RM". Tap to edit, swipe to delete.
class LedgerRow extends StatelessWidget {
  final Expense e;
  const LedgerRow(this.e, {super.key});

  @override
  Widget build(BuildContext context) {
    final cat = categoryOf(e.category);
    final c = Theme.of(context).colorScheme;
    final k = KiraColors.of(context);
    final isIn = e.direction == Direction.moneyIn;
    final auto = e.source == Source.notification;
    final amount = '${isIn ? '+ ' : ''}${plainMoney(money(e.amount))}';
    return Dismissible(
      key: ValueKey(e.id),
      direction: DismissDirection.endToStart,
      background: Container(
        color: c.errorContainer,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: Icon(Icons.delete_outline, color: c.onErrorContainer),
      ),
      onDismissed: (_) {
        final s = AppScope.read(context);
        final messenger = ScaffoldMessenger.of(context);
        s.deleteExpense(e);
        messenger.showSnackBar(
          SnackBar(
            content: Text('Deleted ${e.item}'),
            action: SnackBarAction(label: 'Undo', onPressed: () => s.restoreExpense(e)),
          ),
        );
      },
      // Swiping back towards the previous tab still turns the page; only swipe to delete stays with the row.
      child: PassBackSwipe(
        child: Semantics(
          label:
              '${e.item}, ${cat.label}, ${paymentLabel(e.payment)}${auto ? ', read from ${e.app ?? 'a notification'}' : ''}, '
              '${isIn ? 'in ' : ''}${money(e.amount)}',
          excludeSemantics: true,
          button: true,
          child: InkWell(
            onTap: () => showExpenseSheet(context, existing: e),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 62),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: LayoutBuilder(
                  builder: (context, box) => Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: isIn ? k.tileIn : k.tile,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(cat.icon, size: 20, color: isIn ? k.moneyIn : k.tileIcon),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              e.item,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 17, color: k.ink),
                            ),
                            const SizedBox(height: 2),
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    paymentLabel(e.payment),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 15, color: k.muted),
                                  ),
                                ),
                                if (auto) ...[const SizedBox(width: 5), Icon(Icons.bolt, size: 14, color: k.muted)],
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      // Never more than about half the row, so the name always shows.
                      ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: box.maxWidth * 0.45),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Text(amount, maxLines: 1, style: amountStyle(17, color: isIn ? k.moneyIn : k.ink)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
