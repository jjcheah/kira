import 'package:flutter/material.dart';

import '../models.dart';
import '../util.dart';
import 'app_scope.dart';
import 'expense_sheet.dart';
import 'month_summary.dart';

/// The Expenses tab: every saved expense for a month, grouped by day.
class ExpensesScreen extends StatefulWidget {
  const ExpensesScreen({super.key});
  @override
  State<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends State<ExpensesScreen> {
  String _query = '';
  bool _searching = false;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final q = _query.toLowerCase();
    final list = s.expensesIn(s.month).where((e) {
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

    return Scaffold(
      appBar: AppBar(
        title: _searching
            ? TextField(
                autofocus: true,
                decoration: const InputDecoration(hintText: 'Search expenses', border: InputBorder.none),
                onChanged: (v) => setState(() => _query = v),
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Previous month',
                    onPressed: () => s.shiftMonth(-1),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Flexible(child: Text(monthTitle(s.month), overflow: TextOverflow.ellipsis)),
                  IconButton(
                    tooltip: 'Next month',
                    onPressed: () => s.shiftMonth(1),
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
        actions: [
          IconButton(
            tooltip: _searching ? 'Close search' : 'Search',
            icon: Icon(_searching ? Icons.close : Icons.search),
            onPressed: () => setState(() {
              _searching = !_searching;
              _query = '';
            }),
          ),
          IconButton(
            tooltip: 'Add expense',
            icon: const Icon(Icons.add),
            onPressed: () => showExpenseSheet(context),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          if (!_searching) ...[
            MonthSummary(month: s.month),
            const SizedBox(height: 16),
          ],
          if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Text(
                _query.isEmpty
                    ? 'Nothing recorded for ${monthTitle(s.month)}.'
                    : 'No expenses match "$_query".',
                textAlign: TextAlign.center,
                style: t.bodyMedium?.copyWith(color: c.onSurfaceVariant),
              ),
            ),
          for (final g in groups.entries) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
              child: Row(
                children: [
                  Text(dayTitle(g.key).toUpperCase(),
                      style: t.labelSmall?.copyWith(color: c.onSurfaceVariant, letterSpacing: 0.6)),
                  const Spacer(),
                  Text(money(g.value.fold<double>(0, (a, e) => a + e.amount)),
                      style: t.labelSmall?.copyWith(color: c.onSurfaceVariant)),
                ],
              ),
            ),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (final e in g.value) _ExpenseTile(e),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ExpenseTile extends StatelessWidget {
  final Expense e;
  const _ExpenseTile(this.e);

  @override
  Widget build(BuildContext context) {
    final cat = categoryOf(e.category);
    final c = Theme.of(context).colorScheme;
    final sub = [
      cat.label,
      paymentLabel(e.payment),
      if (e.source == Source.notification && e.app != null) 'auto from ${e.app}',
    ].join(' · ');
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
        messenger.showSnackBar(SnackBar(
          content: Text('Deleted ${e.item}'),
          action: SnackBarAction(label: 'Undo', onPressed: () => s.restoreExpense(e)),
        ));
      },
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: cat.color.withValues(alpha: 0.15),
          foregroundColor: cat.color,
          child: Icon(cat.icon, size: 20),
        ),
        title: Text(e.item, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: Text(
          money(e.amount),
          style: const TextStyle(fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()]),
        ),
        onTap: () => showExpenseSheet(context, existing: e),
      ),
    );
  }
}
