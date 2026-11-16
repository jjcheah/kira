import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../state/month_totals.dart';
import '../util.dart';
import 'app_scope.dart';

/// Top of the Record tab: spent today and what is left this month. Tap to open History.
/// Hidden until something has been recorded.
class TodayStrip extends StatelessWidget {
  final VoidCallback? onTap;
  const TodayStrip({super.key, this.onTap});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    if (s.expenses.isEmpty) return const SizedBox.shrink();
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final now = DateTime.now();
    final today = isoDay(now);
    final spent = monthTotals(s.expenses.where((e) => e.date == today)).moneyOut;
    final left = monthTotals(s.expensesIn(monthKey(now))).left;

    Widget figure(String label, String amount, {Color? color}) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: t.labelMedium?.copyWith(color: c.onPrimaryContainer)),
            Text(
              amount,
              style: t.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: color ?? c.onPrimaryContainer,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        );

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: c.primaryContainer,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Semantics(
            hint: 'Opens History',
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              // Wrap: with large text the second figure moves under the first.
              child: Wrap(
                spacing: 32,
                runSpacing: 8,
                children: [
                  figure('Spent today', money(spent)),
                  figure(
                    'Left in ${DateFormat('MMMM').format(now)}',
                    leftText(left),
                    color: left <= -0.005 ? c.error : null,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
