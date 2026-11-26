import 'dart:math';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../state/forecast.dart';
import '../state/month_totals.dart';
import '../util.dart';
import 'app_scope.dart';
import 'kira_theme.dart';
import 'motion.dart';

/// Top of the Record tab, on Kira teal: this month's In / Out / Left as bars, what is left in
/// large figures, where the month is likely to end (tap to open Stats), and what was spent today
/// (tap to open History).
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
    const white = Colors.white;
    final soft = white.withValues(alpha: 0.82);

    return Material(
      color: k.header,
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: white),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
              child: Row(
                children: [
                  const Text(
                    'Kira',
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: white),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: s.captureEnabled && !s.captureStalled
                        ? Align(
                            alignment: Alignment.centerRight,
                            child: FittedBox(fit: BoxFit.scaleDown, child: _CapturePill(bolt: k.mint)),
                          )
                        : const SizedBox(),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (!noIn) ...[
                    _Bars(moneyIn: totals.moneyIn, moneyOut: totals.moneyOut, left: totals.left),
                    const SizedBox(width: 22),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          noIn ? 'Spent in $month' : over ? 'Overspent in $month' : 'Left in $month',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: soft),
                        ),
                        const SizedBox(height: 4),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: CountTo(
                            noIn ? totals.moneyOut : totals.left.abs(),
                            builder: (context, v) => _BigAmount(
                              v,
                              key: const ValueKey('left-amount'),
                              color: over ? k.coral : white,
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
                                  backgroundColor: k.mint,
                                  foregroundColor: const Color(0xFF0F3B2E),
                                  minimumSize: const Size(0, 44),
                                  padding: const EdgeInsets.fromLTRB(14, 0, 18, 0),
                                  textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                                ),
                              ),
                              Text(
                                'to see what is left this month',
                                style: TextStyle(fontSize: 13, height: 1.3, color: soft),
                              ),
                            ],
                          )
                        else
                          _InOut(moneyIn: totals.moneyIn, moneyOut: totals.moneyOut, mint: k.mint),
                        const SizedBox(height: 22),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (!f.learning)
              DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: white.withValues(alpha: 0.2))),
                ),
                child: InkWell(
                  key: const ValueKey('forecast-line'),
                  onTap: onOpenForecast,
                  child: Semantics(
                    hint: 'Opens Stats',
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 13, 14, 13),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text.rich(
                              TextSpan(children: [
                                TextSpan(text: 'By ${f.lastDay}\u00a0${DateFormat('MMM').format(now)}: '),
                                if (!f.hasMoneyIn)
                                  TextSpan(text: 'likely to spend about ${aboutMoney(f.expectedOut)}')
                                else if (f.short)
                                  TextSpan(
                                    text: 'about ${aboutMoney(f.left)} short',
                                    style: TextStyle(color: k.coral, fontWeight: FontWeight.w600),
                                  )
                                else
                                  TextSpan(text: 'about ${aboutMoney(f.left)} left'),
                              ]),
                              style: const TextStyle(fontSize: 15, color: white),
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(Icons.chevron_right, color: white, size: 22),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            if (s.expenses.isNotEmpty || waitingToday >= 0.005)
              DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: white.withValues(alpha: 0.2))),
                ),
                child: InkWell(
                  key: const ValueKey('spent-today'),
                  onTap: onOpenHistory,
                  child: Semantics(
                    hint: 'Opens History',
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 13, 14, 13),
                      child: LayoutBuilder(builder: (context, box) => Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Spent today', style: TextStyle(fontSize: 15, color: white)),
                                if (waitingToday >= 0.005)
                                  FadeIn(
                                    child: Text(
                                      '${plainMoney(money(waitingToday))} more to confirm',
                                      key: const ValueKey('waiting-today'),
                                      style: TextStyle(fontSize: 13, color: soft),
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
                                builder: (context, v) => Text(money(v), style: amountStyle(19, color: white)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(Icons.chevron_right, color: white, size: 22),
                        ],
                      )),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A small "⚡ Auto on" next to the name: capture is working. The bolt is the same one that
/// marks records read from a notification, so it teaches what that bolt means.
class _CapturePill extends StatelessWidget {
  final Color bolt;
  const _CapturePill({required this.bolt});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Kira is reading payment notifications',
      child: Semantics(
        key: const ValueKey('capture-pill'),
        label: 'Automatic capture on. Kira is reading payment notifications.',
        excludeSemantics: true,
        child: Container(
          padding: const EdgeInsets.fromLTRB(8, 5, 10, 5),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.bolt, size: 15, color: bolt),
              const SizedBox(width: 3),
              Text(
                'Auto on',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white.withValues(alpha: 0.92)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "RM 1,240.50" with the sen set smaller, like a price tag.
class _BigAmount extends StatelessWidget {
  final double amount;
  final Color color;
  const _BigAmount(this.amount, {super.key, required this.color});

  @override
  Widget build(BuildContext context) {
    final text = money(amount).replaceFirst('RM ', '');
    final dot = text.lastIndexOf('.');
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: 'RM ',
            style: amountStyle(19, color: color),
          ),
          TextSpan(
            text: text.substring(0, dot),
            style: amountStyle(58, color: color).copyWith(height: 1),
          ),
          TextSpan(
            text: text.substring(dot),
            style: amountStyle(28, color: color),
          ),
        ],
      ),
      maxLines: 1,
    );
  }
}

class _InOut extends StatelessWidget {
  final double moneyIn, moneyOut;
  final Color mint;
  const _InOut({required this.moneyIn, required this.moneyOut, required this.mint});

  @override
  Widget build(BuildContext context) {
    final label = TextStyle(fontSize: 14, color: Colors.white.withValues(alpha: 0.82));
    Widget row(String name, double value, String sign, Color color) => Row(
      children: [
        Text(name, style: label),
        const SizedBox(width: 12),
        Expanded(
          child: CountTo(
            value,
            builder: (context, v) => Text(
              '$sign${plainMoney(money(v))}',
              textAlign: TextAlign.right,
              style: amountStyle(17, color: color, weight: FontWeight.w600),
            ),
          ),
        ),
      ],
    );
    return Column(
      children: [
        row('In', moneyIn, '+ ', mint),
        const SizedBox(height: 2),
        row('Out', moneyOut, '', Colors.white),
      ],
    );
  }
}

/// In (mint), Out (white) and Left (kunyit) as bars on one baseline. A negative Left hangs
/// below the baseline in coral.
class _Bars extends StatelessWidget {
  final double moneyIn, moneyOut, left;
  const _Bars({required this.moneyIn, required this.moneyOut, required this.left});

  static const _max = 120.0, _below = 18.0;

  @override
  Widget build(BuildContext context) {
    final k = KiraColors.of(context);
    final top = [moneyIn, moneyOut, left.abs()].reduce(max);
    double h(double v, double cap) => v < 0.005 || top < 0.005 ? 0 : max(6, min(cap, _max * v / top));

    Widget bar(String label, Color color, double up, {double down = 0, Color? downColor}) => SizedBox(
      width: 34,
      child: Column(
        children: [
          SizedBox(
            height: _max,
            child: Align(alignment: Alignment.bottomCenter, child: _pill(up, color)),
          ),
          Container(height: 2, color: Colors.white.withValues(alpha: 0.35)),
          SizedBox(
            height: _below,
            child: Align(alignment: Alignment.topCenter, child: _pill(down, downColor ?? color)),
          ),
          // Side padding keeps the labels apart when large text shrinks each to its bar's width.
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );

    return Semantics(
      key: const ValueKey('header-bars'),
      label: 'This month: in ${money(moneyIn)}, out ${money(moneyOut)}, left ${leftText(left)}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 22),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            bar('In', k.mint, h(moneyIn, _max)),
            bar('Out', Colors.white, h(moneyOut, _max)),
            left >= 0
                ? bar('Left', k.kunyit, h(left, _max))
                : bar('Left', k.kunyit, 0, down: h(-left, _below), downColor: k.coral),
          ],
        ),
      ),
    );
  }

  /// A bar that grows from the baseline when the tab opens, and moves to each new height.
  Widget _pill(double height, Color color) => GrowTo(
        height,
        builder: (context, h) => h <= 0.5
            ? const SizedBox.shrink()
            : Container(
                width: 22,
                height: h,
                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(min(11, h / 2))),
              ),
      );
}
