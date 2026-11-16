import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../state/spending_stats.dart';
import '../util.dart';
import 'app_scope.dart';

/// The Stats tab: how much was spent each month, and on what. Money out only.
class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});
  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  int _months = 6;
  String? _selected;

  static String _short(String key) {
    final p = key.split('-').map(int.parse).toList();
    return DateFormat('MMM yyyy').format(DateTime(p[0], p[1]));
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final current = monthKey(DateTime.now());
    final stats = spendingStats(s.expenses, current, months: _months);
    final selected = stats.months.contains(_selected) ? _selected! : current;
    final small = t.bodySmall?.copyWith(color: c.onSurfaceVariant);
    final figures = t.bodyMedium?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

    Widget body;
    if (stats.months.isEmpty) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            'Nothing spent yet. Your spending per month will show here.',
            textAlign: TextAlign.center,
            style: small,
          ),
        ),
      );
    } else {
      final maxOut = stats.byMonth.values.map((m) => m.moneyOut).fold<double>(0, (a, b) => a > b ? a : b);
      final month = stats.byMonth[selected]!;
      body = ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Full width so the average sits at the right; it wraps under the title with large text.
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    children: [
                      Text('Spent per month', style: t.titleMedium),
                      if (stats.average != null) Text('avg ${money(stats.average!)}', style: small),
                    ],
                  ),
                  if (stats.hasEarlier)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () => setState(() => _months += 6),
                        icon: const Icon(Icons.expand_less, size: 18),
                        label: const Text('Show earlier months'),
                      ),
                    ),
                  const SizedBox(height: 8),
                  for (final k in stats.months)
                    _MonthRow(
                      key: ValueKey('stats-month-$k'),
                      label: k == current ? '${_short(k)} · so far' : _short(k),
                      amount: stats.byMonth[k]!.moneyOut,
                      share: maxOut == 0 ? 0 : stats.byMonth[k]!.moneyOut / maxOut,
                      selected: k == selected,
                      onTap: () => setState(() => _selected = k),
                    ),
                  if (stats.months.length > 1)
                    Padding(
                      padding: const EdgeInsets.only(top: 4, bottom: 8),
                      child: Text('Tap a month to see what it went on.', style: small),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${monthTitle(selected)}${selected == current ? ' so far' : ''}',
                    style: t.titleSmall?.copyWith(color: c.onSurfaceVariant),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    money(month.moneyOut),
                    style: t.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (month.outByType.isEmpty) Text('Nothing spent this month.', style: small),
                  for (final r in month.outByType.entries)
                    _TypeRow(
                      category: r.key,
                      amount: r.value,
                      // A type with no spending in the complete months averages zero.
                      vs: typeNote(
                        r.value,
                        stats.average == null ? null : stats.typeAverage[r.key] ?? 0,
                        current: selected == current,
                      ),
                      figures: figures,
                      small: small,
                    ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    return Scaffold(appBar: AppBar(title: const Text('Spending')), body: body);
  }
}

/// One month: name and total on top, a bar under it, so large text never squeezes the bar.
class _MonthRow extends StatelessWidget {
  final String label;
  final double amount;
  final double share;
  final bool selected;
  final VoidCallback onTap;
  const _MonthRow({
    super.key,
    required this.label,
    required this.amount,
    required this.share,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final style = (selected ? t.bodyMedium?.copyWith(fontWeight: FontWeight.w600) : t.bodyMedium)
        ?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          margin: const EdgeInsets.only(bottom: 4),
          decoration: BoxDecoration(
            color: selected ? c.secondaryContainer : null,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: Text(label, style: style)),
                  Text(money(amount), style: style),
                ],
              ),
              const SizedBox(height: 4),
              // The bar is only a picture of the total; a screen reader reads the total.
              ExcludeSemantics(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: amount == 0 ? 0 : share.clamp(0.02, 1.0),
                    minHeight: 10,
                    color: selected ? c.primary : c.primary.withValues(alpha: 0.55),
                    backgroundColor: c.surfaceContainerHighest,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One spending type in the chosen month, with how it compares to the average month.
class _TypeRow extends StatelessWidget {
  final String category;
  final double amount;
  final String? vs;
  final TextStyle? figures;
  final TextStyle? small;
  const _TypeRow({
    required this.category,
    required this.amount,
    required this.vs,
    required this.figures,
    required this.small,
  });

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final cat = categoryOf(category);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Icon(cat.icon, size: 20, color: cat.color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(cat.label, style: Theme.of(context).textTheme.bodyMedium),
                if (vs != null)
                  Text(vs!, style: small?.copyWith(color: vs!.startsWith('▲') ? c.error : null)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(money(amount), style: figures),
        ],
      ),
    );
  }
}
