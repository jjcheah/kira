import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../state/month_totals.dart';
import '../util.dart';
import 'app_scope.dart';
import 'kira_theme.dart';

/// In, out and what is left for one month, then spending by type and money in by type.
class MonthSummary extends StatelessWidget {
  final String month;
  const MonthSummary({super.key, required this.month});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final list = s.expensesIn(month).toList();
    final totals = monthTotals(list);
    final parts = month.split('-').map(int.parse).toList();
    final prev = DateTime(parts[0], parts[1] - 1);
    final comparison = spendingComparison(
      totals,
      monthTotals(s.expensesIn(monthKey(prev))),
      DateFormat('MMMM').format(prev),
    );
    final timed = list.where((e) => e.secs != null && e.secs! > 0 && e.secs! < 120).toList();
    final avg = timed.isEmpty ? null : timed.fold<double>(0, (a, e) => a + e.secs!) / timed.length;
    final figures = t.bodyLarge?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    final small = t.bodySmall?.copyWith(color: c.onSurfaceVariant);
    final maxOut = totals.outByType.isEmpty ? 1.0 : totals.outByType.values.first;

    Widget line(String label, String amount, {Color? color, bool bold = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            children: [
              Expanded(child: Text(label, style: bold ? t.titleMedium : t.bodyLarge)),
              Text(
                amount,
                style: (bold ? t.titleLarge : figures)?.copyWith(
                  color: color,
                  fontWeight: bold ? FontWeight.w600 : null,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(monthTitle(month), style: t.titleSmall?.copyWith(color: c.onSurfaceVariant)),
            const SizedBox(height: 8),
            if (totals.isEmpty)
              Text('Nothing recorded yet', style: small)
            else ...[
              line('In', '+ ${money(totals.moneyIn)}', color: KiraColors.of(context).moneyIn),
              line('Out', '− ${money(totals.moneyOut)}'),
              const Divider(height: 12),
              line('Left', leftText(totals.left), color: totals.left < 0 ? c.error : null, bold: true),
              const SizedBox(height: 6),
              Text(
                '${totals.outCount} expense${totals.outCount == 1 ? '' : 's'} · ${totals.inCount} money in'
                '${avg != null ? ' · average entry ${avg.toStringAsFixed(1)} s' : ''}',
                style: small,
              ),
              if (comparison != null) Text(comparison, style: small),
            ],
            if (totals.outByType.isNotEmpty) const SizedBox(height: 14),
            for (final r in totals.outByType.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    SizedBox(
                      width: 110,
                      child: Text(categoryOf(r.key).label, style: t.bodySmall, overflow: TextOverflow.ellipsis),
                    ),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: (r.value / maxOut).clamp(0.02, 1.0),
                          minHeight: 8,
                          color: categoryOf(r.key).color,
                          backgroundColor: c.surfaceContainerHighest,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 92,
                      child: Text(
                        money(r.value),
                        textAlign: TextAlign.right,
                        style: t.bodySmall?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                      ),
                    ),
                  ],
                ),
              ),
            if (totals.inByType.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('Money in', style: t.labelMedium?.copyWith(color: c.onSurfaceVariant)),
              const SizedBox(height: 4),
              for (final r in totals.inByType.entries)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    children: [
                      Icon(categoryOf(r.key).icon, size: 16, color: categoryOf(r.key).color),
                      const SizedBox(width: 8),
                      Expanded(child: Text(categoryOf(r.key).label, style: t.bodySmall)),
                      Text(
                        '+ ${money(r.value)}',
                        style: t.bodySmall?.copyWith(
                          color: KiraColors.of(context).moneyIn,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
