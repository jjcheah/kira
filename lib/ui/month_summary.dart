import 'package:flutter/material.dart';

import '../models.dart';
import '../util.dart';
import 'app_scope.dart';

/// Total, count, average entry time and spending by category for one month.
class MonthSummary extends StatelessWidget {
  final String month;
  const MonthSummary({super.key, required this.month});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final list = s.expensesIn(month);
    final total = list.fold<double>(0, (a, e) => a + e.amount);
    final timed = list.where((e) => e.secs != null && e.secs! > 0 && e.secs! < 120).toList();
    final avg = timed.isEmpty ? null : timed.fold<double>(0, (a, e) => a + e.secs!) / timed.length;

    final byCat = <String, double>{};
    for (final e in list) {
      byCat[e.category] = (byCat[e.category] ?? 0) + e.amount;
    }
    final rows = byCat.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final max = rows.isEmpty ? 1.0 : rows.first.value;

    final meta = list.isEmpty
        ? 'No expenses yet'
        : '${list.length} expense${list.length == 1 ? '' : 's'}'
            '${avg != null ? ' · average entry ${avg.toStringAsFixed(1)} s' : ''}';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(monthTitle(month), style: t.titleSmall?.copyWith(color: c.onSurfaceVariant)),
            const SizedBox(height: 4),
            Text(
              money(total),
              style: t.headlineMedium?.copyWith(
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            Text(meta, style: t.bodySmall?.copyWith(color: c.onSurfaceVariant)),
            if (rows.isNotEmpty) const SizedBox(height: 14),
            for (final r in rows)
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
                          value: (r.value / max).clamp(0.02, 1.0),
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
          ],
        ),
      ),
    );
  }
}
