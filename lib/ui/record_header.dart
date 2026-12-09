import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../state/forecast.dart';
import '../state/month_totals.dart';
import '../util.dart';
import 'app_scope.dart';
import 'kira_theme.dart';
import 'motion.dart';

/// Top of the Record tab: a large title, then this month in one card: what is left
/// in large figures, the month's money in as one bar split into out and left, where the month
/// is likely to end (tap to open Stats), and what was spent today (tap to open History).
class RecordHeader extends StatelessWidget {
  final VoidCallback? onOpenHistory;
  final VoidCallback? onOpenForecast;

  /// Starts typing money in; the "Add money in" button calls it before any money in is recorded.
  final VoidCallback? onAddMoneyIn;
  const RecordHeader({super.key, this.onOpenHistory, this.onOpenForecast, this.onAddMoneyIn});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final k = KiraColors.of(context);
    final now = DateTime.now();
    final month = DateFormat('MMMM').format(now);
    final totals = monthTotals(s.expensesIn(monthKey(now)));
    final spentToday = monthTotals(s.expenses.where((e) => e.date == isoDay(now))).moneyOut;
    // Payments from today still waiting in To confirm: not counted yet, but worth showing.
    final waitingToday = s.pending
        .where((p) => p.flag == Flag.none && p.direction == Direction.moneyOut && p.date == isoDay(now))
        .fold(0.0, (sum, p) => sum + (p.amount ?? 0));
    // Before any money in is recorded there is nothing to be over: show what was spent instead.
    final noIn = totals.moneyIn < 0.005;
    final over = !noIn && totals.left <= -0.005;
    final f = forecast(s.expenses, now);

    Widget row({required Key key, required String hint, required VoidCallback? onTap, required Widget child}) => InkWell(
          key: key,
          onTap: onTap,
          child: Semantics(
            hint: hint,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 50),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 10, 14, 10),
                child: Row(
                  children: [
                    Expanded(child: child),
                    const SizedBox(width: 6),
                    Icon(Icons.chevron_right, color: k.chevron, size: 24),
                  ],
                ),
              ),
            ),
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: Semantics(header: true, child: Text('Kira', style: largeTitle.copyWith(color: k.ink)))),
              if (s.captureEnabled && !s.captureStalled)
                Padding(
                  padding: const EdgeInsets.only(left: 12),
                  child: FittedBox(fit: BoxFit.scaleDown, child: _CapturePill(k)),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Material(
            color: k.sheet,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        noIn ? 'Spent in $month' : over ? 'Overspent in $month' : 'Left in $month',
                        style: TextStyle(fontSize: 15, color: k.muted),
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: CountTo(
                          noIn ? totals.moneyOut : totals.left.abs(),
                          builder: (context, v) => _BigAmount(
                            v,
                            key: const ValueKey('left-amount'),
                            color: over ? k.cili : k.ink,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (noIn)
                        Wrap(
                          spacing: 12,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            FilledButton.icon(
                              key: const ValueKey('add-money-in'),
                              onPressed: onAddMoneyIn,
                              icon: const Icon(Icons.add, size: 18),
                              label: const Text('Add money in'),
                              style: FilledButton.styleFrom(
                                backgroundColor: k.accentSoft,
                                foregroundColor: k.accentInk,
                                padding: const EdgeInsets.fromLTRB(14, 0, 18, 0),
                                textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                              ),
                            ),
                            Text('to see what is left this month', style: TextStyle(fontSize: 13, height: 1.3, color: k.muted)),
                          ],
                        )
                      else ...[
                        _MonthBar(moneyIn: totals.moneyIn, moneyOut: totals.moneyOut, left: totals.left),
                        const SizedBox(height: 12),
                        _Legend(moneyIn: totals.moneyIn, moneyOut: totals.moneyOut, left: totals.left),
                      ],
                    ],
                  ),
                ),
                if (!f.learning) ...[
                  Divider(height: 1, indent: 18, color: k.rule),
                  row(
                    key: const ValueKey('forecast-line'),
                    hint: 'Opens Stats',
                    onTap: onOpenForecast,
                    child: Text.rich(
                      TextSpan(children: [
                        TextSpan(text: 'By ${f.lastDay} ${DateFormat('MMM').format(now)}: '),
                        if (!f.hasMoneyIn)
                          TextSpan(text: 'likely to spend about ${aboutMoney(f.expectedOut)}', style: TextStyle(color: k.muted))
                        else if (f.short)
                          TextSpan(
                            text: 'about ${aboutMoney(f.left)} short',
                            style: TextStyle(color: k.cili, fontWeight: FontWeight.w600),
                          )
                        else
                          TextSpan(text: 'about ${aboutMoney(f.left)} left', style: TextStyle(color: k.muted)),
                      ]),
                      style: TextStyle(fontSize: 17, color: k.ink),
                    ),
                  ),
                ],
                if (s.expenses.isNotEmpty || waitingToday >= 0.005) ...[
                  Divider(height: 1, indent: 18, color: k.rule),
                  row(
                    key: const ValueKey('spent-today'),
                    hint: 'Opens History',
                    onTap: onOpenHistory,
                    child: LayoutBuilder(
                      builder: (context, box) => Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Spent today', style: TextStyle(fontSize: 17, color: k.ink)),
                                if (waitingToday >= 0.005)
                                  FadeIn(
                                    child: Text(
                                      '${plainMoney(money(waitingToday))} more to confirm',
                                      key: const ValueKey('waiting-today'),
                                      style: TextStyle(fontSize: 13, color: k.muted),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          ConstrainedBox(
                            constraints: BoxConstraints(maxWidth: box.maxWidth * 0.5),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: CountTo(
                                spentToday,
                                builder: (context, v) => Text(money(v), style: amountStyle(17, color: k.muted, weight: FontWeight.w500)),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// A small "⚡ Auto on" beside the title: capture is working. The bolt is the same one that
/// marks records read from a notification, so it teaches what that bolt means.
class _CapturePill extends StatelessWidget {
  final KiraColors k;
  const _CapturePill(this.k);

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Kira is reading payment notifications',
      child: Semantics(
        key: const ValueKey('capture-pill'),
        label: 'Automatic capture on. Kira is reading payment notifications.',
        excludeSemantics: true,
        child: Container(
          height: 30,
          padding: const EdgeInsets.fromLTRB(9, 0, 12, 0),
          decoration: BoxDecoration(color: k.accentSoft, borderRadius: BorderRadius.circular(15)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.bolt, size: 15, color: k.accentInk),
              const SizedBox(width: 3),
              Text('Auto on', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: k.accentInk)),
            ],
          ),
        ),
      ),
    );
  }
}

/// "RM 1,240.50" in large figures, with "RM" set smaller.
class _BigAmount extends StatelessWidget {
  final double amount;
  final Color color;
  const _BigAmount(this.amount, {super.key, required this.color});

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: 'RM ', style: amountStyle(22, color: color)),
          TextSpan(text: plainMoney(money(amount)), style: amountStyle(44, color: color, weight: FontWeight.w700)),
        ],
      ),
      maxLines: 1,
    );
  }
}

/// The month's money in as one bar: the ink part went out, the kunyit part is left. Over budget,
/// what came in is all ink and the overspend runs on in cili.
class _MonthBar extends StatelessWidget {
  final double moneyIn, moneyOut, left;
  const _MonthBar({required this.moneyIn, required this.moneyOut, required this.left});

  @override
  Widget build(BuildContext context) {
    final k = KiraColors.of(context);
    final over = left <= -0.005;
    final whole = over ? moneyOut : moneyIn;
    final first = whole < 0.005 ? 0.0 : ((over ? moneyIn : moneyOut) / whole).clamp(0.0, 1.0);
    return Semantics(
      key: const ValueKey('header-bars'),
      container: true,
      label: 'This month: in ${money(moneyIn)}, out ${money(moneyOut)}, left ${leftText(left)}',
      excludeSemantics: true,
      child: GrowTo(
        first,
        builder: (context, v) => SplitBar(value: v, first: k.ink, rest: over ? k.cili : k.kunyit, gap: 2),
      ),
    );
  }
}

/// In, Out and Left (or Over) under the bar, each with the dot of its colour.
class _Legend extends StatelessWidget {
  final double moneyIn, moneyOut, left;
  const _Legend({required this.moneyIn, required this.moneyOut, required this.left});

  @override
  Widget build(BuildContext context) {
    final k = KiraColors.of(context);
    final over = left <= -0.005;
    Widget item(String name, double value, String sign, Color dot, Color color) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(width: 8, height: 8, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
                  const SizedBox(width: 6),
                  Flexible(child: Text(name, style: TextStyle(fontSize: 13, color: k.muted))),
                ],
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: CountTo(
                  value,
                  builder: (context, v) => Text('$sign${plainMoney(money(v))}', maxLines: 1, style: amountStyle(17, color: color)),
                ),
              ),
            ],
          ),
        );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        item('In', moneyIn, '+ ', k.moneyIn, k.moneyIn),
        const SizedBox(width: 8),
        item('Out', moneyOut, '', k.ink, k.ink),
        const SizedBox(width: 8),
        over ? item('Over', -left, '− ', k.cili, k.cili) : item('Left', left, '', k.kunyit, k.ink),
      ],
    );
  }
}
