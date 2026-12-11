import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../state/forecast.dart';
import '../state/spending_stats.dart';
import '../util.dart';
import 'app_scope.dart';
import 'kira_theme.dart';
import 'motion.dart';
import 'sort_other_screen.dart';

/// The Stats tab: how much was spent each month, and on what. Money out only.
/// Until there are two months to compare, it shows each day of the month instead.
/// Category colours are used here and nowhere else.
class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});
  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  int _months = 6;
  String? _selected;

  /// The day picked in the day bars (1-31); null is today, or the last day with spending.
  int? _day;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final k = KiraColors.of(context);
    final current = monthKey(DateTime.now());
    final stats = spendingStats(s.expenses, current, months: _months);
    final f = forecast(s.expenses, DateTime.now());
    final ahead = f.learning ? null : f;
    final selected = stats.months.contains(_selected) ? _selected! : current;

    if (stats.months.isEmpty) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Text(
              'Nothing spent yet. Your spending per month will show here.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, color: k.muted),
            ),
          ),
        ),
      );
    }

    final month = stats.byMonth[selected]!;
    final isCurrent = selected == current;
    final byDay = stats.months.length < 2;
    final outThisMonth = [
      for (final e in s.expenses)
        if (e.direction == Direction.moneyOut && e.date.startsWith(selected)) e,
    ];
    final toSort = outThisMonth.where((e) => e.category == 'other').length;
    // Other last: it is what is left to sort, not a kind of spending to compare.
    final types = [
      ...month.outByType.entries.where((r) => r.key != 'other'),
      ...month.outByType.entries.where((r) => r.key == 'other'),
    ];
    // Bars and ticks share one scale, so a type's bar can be read against its usual amount.
    var scale = 0.0;
    for (final r in month.outByType.entries) {
      final usual = stats.typeAverage[r.key] ?? 0;
      scale = [scale, r.value, usual].reduce((a, b) => a > b ? a : b);
    }

    final card = BorderRadius.circular(26);
    Widget section(Widget child, {Key? key}) => Container(
          key: key,
          margin: const EdgeInsets.only(top: 14),
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
          decoration: BoxDecoration(color: k.sheet, borderRadius: card),
          child: child,
        );

    return Scaffold(
      // Not a lazy list: the page is short, and every part is built so it can be scrolled to.
      body: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 16, 16, 24 + MediaQuery.paddingOf(context).bottom),
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${monthTitle(selected)}${isCurrent ? ' so far' : ''}', style: TextStyle(fontSize: 15, color: k.muted)),
                Semantics(header: true, child: Text('Spending', style: largeTitle.copyWith(color: k.ink))),
              ],
            ),
          ),
          section(
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Spent', style: TextStyle(fontSize: 15, color: k.muted)),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: CountTo(
                    month.moneyOut,
                    builder: (context, v) => Text.rich(
                      TextSpan(children: [
                        TextSpan(text: 'RM ', style: amountStyle(22, color: k.ink)),
                        TextSpan(text: plainMoney(money(v)), style: amountStyle(44, color: k.ink, weight: FontWeight.w700)),
                      ]),
                      maxLines: 1,
                    ),
                  ),
                ),
                if (isCurrent && ahead != null)
                  Text(
                    'Likely about ${aboutMoney(ahead.expectedOut)} by the ${ordinalDay(ahead.lastDay)}',
                    key: const ValueKey('stats-likely'),
                    style: TextStyle(fontSize: 15, color: k.muted),
                  ),
                if (isCurrent && f.learning && f.learningUntil != null)
                  Text(
                    'Kira is still learning your spending. A forecast appears from '
                    '${DateFormat('d\u00a0MMM').format(parseIso(f.learningUntil!))}.',
                    key: const ValueKey('stats-learning'),
                    style: TextStyle(fontSize: 15, height: 1.3, color: k.muted),
                  ),
              ],
            ),
          ),
          section(
            byDay
                ? _DayBars(
                    key: const ValueKey('stats-days'),
                    month: selected,
                    records: outThisMonth,
                    today: isCurrent ? DateTime.now().day : null,
                    picked: _day,
                    onPick: (d) => setState(() => _day = d),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.end,
                        spacing: 12,
                        children: [
                          Text('Spent per month', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: k.ink)),
                          if (stats.average != null)
                            Text('Average ${money(stats.average!)}', style: TextStyle(fontSize: 15, color: k.muted)),
                        ],
                      ),
                      if (stats.hasEarlier)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: () => setState(() => _months += 6),
                            style: TextButton.styleFrom(padding: EdgeInsets.zero, textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                            icon: const Icon(Icons.history, size: 18),
                            label: const Text('Show earlier months'),
                          ),
                        ),
                      const SizedBox(height: 14),
                      _MonthBars(
                        stats: stats,
                        current: current,
                        selected: selected,
                        likely: ahead?.expectedOut,
                        lastDay: f.lastDay,
                        onPick: (m) => setState(() => _selected = m),
                      ),
                    ],
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 26, 4, 0),
            child: Semantics(header: true, child: Text('By type', style: sectionTitle.copyWith(color: k.ink))),
          ),
          section(
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (month.outByType.isEmpty)
                  Text('Nothing spent this month.', style: TextStyle(fontSize: 15, color: k.muted)),
                for (final r in types)
                  _TypeRow(
                    key: ValueKey('stats-type-${r.key}'),
                    category: r.key,
                    amount: r.value,
                    // A type with no spending in the complete months averages zero.
                    usual: stats.average == null ? null : stats.typeAverage[r.key] ?? 0,
                    scale: scale,
                    current: isCurrent,
                    likely: isCurrent ? ahead?.likelyFor(r.key) : null,
                    lastDay: f.lastDay,
                    toSort: r.key == 'other' ? toSort : 0,
                    onSort: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => SortOtherScreen(month: selected)),
                    ),
                  ),
              ],
            ),
          ),
          if (isCurrent && ahead != null && (ahead.toCome.isNotEmpty || ahead.dailyPace.isNotEmpty))
            section(_ComingUp(ahead, today: DateTime.now().day)),
          if (isCurrent && ahead != null) section(_ByMonthEnd(ahead)),
        ],
        ),
      ),
    );
  }
}

/// Spending per month as upright bars on one baseline, with the average as a dashed line.
/// Up to six months share the width; more scroll sideways, starting at this month.
class _MonthBars extends StatelessWidget {
  final SpendingStats stats;
  final String current;
  final String selected;

  /// Spending this month is likely to reach (no forecast: null), by day [lastDay].
  final double? likely;
  final int lastDay;
  final ValueChanged<String> onPick;
  const _MonthBars({
    required this.stats,
    required this.current,
    required this.selected,
    required this.likely,
    required this.lastDay,
    required this.onPick,
  });

  static const _height = 140.0;

  @override
  Widget build(BuildContext context) {
    final k = KiraColors.of(context);
    final primary = Theme.of(context).colorScheme.primary;
    final top = [...stats.byMonth.values.map((m) => m.moneyOut), likely ?? 0].fold<double>(0, (a, b) => a > b ? a : b);
    final avg = stats.average;

    Widget column(int i, String key) {
      final amount = stats.byMonth[key]!.moneyOut;
      final isSel = key == selected;
      final isCur = key == current;
      final date = parseIso('$key-01');
      final h = amount < 0.005 || top < 0.005 ? 0.0 : (_height * amount / top).clamp(4.0, _height);
      final ahead = isCur && likely != null && likely! > amount + 0.005;
      final hLikely = ahead ? (_height * likely! / top).clamp(h, _height) : h;
      // The year goes under January and the first month, so a long run of months stays clear.
      final sub = isCur ? 'so far' : (date.month == 1 || i == 0 ? '${date.year}' : '');
      return Semantics(
        key: ValueKey('stats-month-$key'),
        label: '${monthTitle(key)}${isCur ? ' so far' : ''}, ${money(amount)}'
            '${isCur && likely != null ? ', likely about ${aboutMoney(likely!)} by the ${ordinalDay(lastDay)}' : ''}',
        selected: isSel,
        button: true,
        excludeSemantics: true,
        child: InkWell(
          onTap: () => onPick(key),
          borderRadius: BorderRadius.circular(12),
          child: Column(
            children: [
              SizedBox(
                height: _height,
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Stack(
                    alignment: Alignment.bottomCenter,
                    children: [
                      // Where this month is likely to end, as a dashed outline above what's spent.
                      if (ahead)
                        CustomPaint(size: Size(28, hLikely), painter: _DashedOutline(k.muted)),
                      // Grows from the baseline each time Stats opens; the colour moves to the picked month.
                      GrowTo(
                        h,
                        builder: (context, gh) => AnimatedContainer(
                          duration: Motion.of(context, Motion.quick),
                          width: 28,
                          height: gh,
                          decoration: BoxDecoration(
                            color: isSel ? primary : k.barIdle,
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Column(
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        DateFormat('MMM').format(date),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: isSel ? FontWeight.w700 : FontWeight.w500,
                          color: isSel ? k.ink : k.muted,
                        ),
                      ),
                    ),
                    if (sub.isNotEmpty)
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(sub, style: TextStyle(fontSize: 11, color: k.muted)),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    final keys = stats.months;
    final dashed = avg == null || top < 0.005
        ? null
        : Positioned(
            left: 0,
            right: 0,
            top: _height - _height * (avg / top).clamp(0.0, 1.0),
            child: ExcludeSemantics(child: CustomPaint(size: const Size(double.infinity, 1.5), painter: _Dashes(k.muted))),
          );

    if (keys.length <= 6) {
      return Stack(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (i, key) in keys.indexed) Expanded(child: column(i, key)),
              // Keep bars the same width when there are fewer than six months.
              for (var i = keys.length; i < 6; i++) const Expanded(child: SizedBox()),
            ],
          ),
          ?dashed,
        ],
      );
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      reverse: true, // start at this month
      child: Stack(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [for (final (i, key) in keys.indexed) SizedBox(width: 56, child: column(i, key))],
          ),
          ?dashed,
        ],
      ),
    );
  }
}

/// Spending on each day of [month] as thin upright bars, for the first month when there is
/// nothing to compare months with. Tap a bar to see that day. Days to come are faint stubs.
class _DayBars extends StatelessWidget {
  final String month;
  final List<Expense> records;

  /// Today's day number when [month] is this month.
  final int? today;
  final int? picked;
  final ValueChanged<int> onPick;
  const _DayBars({
    super.key,
    required this.month,
    required this.records,
    required this.today,
    required this.picked,
    required this.onPick,
  });

  static const _height = 132.0;

  @override
  Widget build(BuildContext context) {
    final k = KiraColors.of(context);
    final primary = Theme.of(context).colorScheme.primary;
    final first = parseIso('$month-01');
    final days = DateTime(first.year, first.month + 1, 0).day;
    final spent = List<double>.filled(days + 1, 0);
    for (final e in records) {
      final d = parseIso(e.date).day;
      if (d <= days) spent[d] += e.amount;
    }
    final counted = today ?? days;
    final total = spent.fold(0.0, (a, b) => a + b);
    final top = spent.fold(0.0, (a, b) => a > b ? a : b);
    var lastSpent = counted;
    while (lastSpent > 1 && spent[lastSpent] < 0.005) {
      lastSpent--;
    }
    final sel = picked != null && picked! <= counted ? picked! : today ?? lastSpent;
    String label(int d) => DateFormat('EEE d MMM').format(DateTime(first.year, first.month, d));

    Widget bar(int d) {
      final future = today != null && d > today!;
      final amount = spent[d];
      final isSel = d == sel;
      final Color color;
      final double h;
      if (future) {
        color = k.tile;
        h = 3;
      } else if (amount < 0.005) {
        color = k.rule;
        h = 2;
      } else {
        // Today stands out like this month does in the month bars; a picked day turns ink.
        color = isSel && d != today ? k.ink : d == today ? primary : k.barIdle;
        h = (_height * amount / top).clamp(4.0, _height);
      }
      return Expanded(
        child: Semantics(
          label: future ? '${label(d)}, still to come' : '${label(d)}, ${amount < 0.005 ? 'nothing spent' : money(amount)}',
          selected: isSel,
          button: !future,
          excludeSemantics: true,
          child: GestureDetector(
            key: ValueKey('day-$d'),
            behavior: HitTestBehavior.opaque,
            onTap: future ? null : () => onPick(d),
            child: SizedBox(
              height: _height,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 1.5),
                  child: GrowTo(
                    h,
                    builder: (context, gh) => Container(
                      height: gh,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.vertical(top: Radius.circular(h > 6 ? 3 : 1)),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    final marks = {1, 8, 15, 22, days};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.end,
          spacing: 12,
          children: [
            Text('Each day', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: k.ink)),
            Text('Average day ${money(total / counted)}', style: TextStyle(fontSize: 15, color: k.muted)),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          key: const ValueKey('stats-day-picked'),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(color: k.paper, borderRadius: BorderRadius.circular(12)),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  sel == today ? 'Today, ${label(sel)}' : label(sel),
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: k.ink),
                ),
              ),
              const SizedBox(width: 8),
              // Shrinks rather than overflows with very large text on a narrow phone.
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: spent[sel] < 0.005
                      ? Text('Nothing spent', style: TextStyle(fontSize: 15, color: k.muted))
                      : Text(money(spent[sel]), style: amountStyle(17, color: k.ink)),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [for (var d = 1; d <= days; d++) bar(d)]),
        const SizedBox(height: 6),
        ExcludeSemantics(
          child: SizedBox(
            height: 16,
            child: Row(
              children: [
                for (var d = 1; d <= days; d++)
                  Expanded(
                    child: marks.contains(d)
                        ? OverflowBox(
                            maxWidth: 40,
                            child: Text(
                              '$d',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 11, color: k.muted),
                            ),
                          )
                        : const SizedBox(),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'Tap a day to see it. Months show here once you have two.',
          style: TextStyle(fontSize: 13, color: k.muted),
        ),
      ],
    );
  }
}


class _Dashes extends CustomPainter {
  final Color color;
  _Dashes(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = size.height;
    for (var x = 0.0; x < size.width; x += 8) {
      canvas.drawLine(Offset(x, 0), Offset((x + 4).clamp(0, size.width), 0), paint);
    }
  }

  @override
  bool shouldRepaint(_Dashes old) => old.color != color;
}

/// What this month still expects: repeating payments and money in by date, then the everyday
/// pace per type. Each line is part of the forecast, so the forecast can be explained.
class _ComingUp extends StatelessWidget {
  final Forecast f;
  final int today;
  const _ComingUp(this.f, {required this.today});

  @override
  Widget build(BuildContext context) {
    final k = KiraColors.of(context);
    // Types under RM 1 a day share one row, so every part of the forecast is listed.
    final pace = f.dailyPace.entries.where((e) => e.value >= 1).toList();
    final small = f.dailyPace.entries.where((e) => e.value < 1).toList();
    final smallSum = small.fold(0.0, (a, e) => a + e.value);
    if (f.toCome.isEmpty && f.dailyPace.isEmpty) return const SizedBox.shrink();
    final month = DateFormat('MMM').format(parseIso('${f.month}-01'));
    // With large text the date goes on its own line, so name and amount keep the width.
    final scaler = MediaQuery.textScalerOf(context);
    final stacked = scaler.scale(10) > 13;
    final labelWidth = scaler.scale(76);

    Widget row(String when, String what, String? sub, String amount, Color color) {
      final whenText = Text(when, style: TextStyle(fontSize: 14, color: k.muted));
      final main = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!stacked) ...[SizedBox(width: labelWidth, child: whenText), const SizedBox(width: 8)],
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(what, style: TextStyle(fontSize: 15, color: k.ink)),
                if (sub != null) Text(sub, style: TextStyle(fontSize: 12.5, color: k.muted)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 2,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.topRight,
              child: Text(amount, style: amountStyle(16, color: color)),
            ),
          ),
        ],
      );
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: stacked
            ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [whenText, main])
            : main,
      );
    }

    return Padding(
      key: const ValueKey('coming-up'),
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Coming up', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: k.ink)),
          const SizedBox(height: 10),
          for (final e in f.toCome)
            e.direction == Direction.moneyIn
                ? row('${e.day}\u00a0$month', e.name, e.day < today ? 'not seen yet' : 'every month',
                    '+ ~${roughMoney(e.amount)}', k.moneyIn)
                : row('${e.day}\u00a0$month', e.name, e.day < today ? 'not seen yet' : 'every month',
                    '~${roughMoney(e.amount)}', k.ink),
          for (final e in pace) row('Every day', categoryOf(e.key).label, null, '~${roughMoney(e.value)}', k.ink),
          if (small.isNotEmpty)
            row('Every day', small.length == 1 ? categoryOf(small.single.key).label : 'Other types', null,
                smallSum < 0.5 ? 'under RM 1' : '~${roughMoney(smallSum)}', k.ink),
        ],
      ),
    );
  }
}

/// Where this month ends: money in and out expected, and what is left or short. Without any money
/// in ever recorded, only the spending is shown.
class _ByMonthEnd extends StatelessWidget {
  final Forecast f;
  const _ByMonthEnd(this.f);

  @override
  Widget build(BuildContext context) {
    final k = KiraColors.of(context);
    final month = DateFormat('MMM').format(parseIso('${f.month}-01'));
    final short = f.short;

    Widget row(String label, String amount, Color color, {bool strong = false}) => Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            children: [
              Expanded(
                flex: 2,
                child: Text(label,
                    style: TextStyle(fontSize: 15, fontWeight: strong ? FontWeight.w600 : FontWeight.w400, color: k.ink)),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 3,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(amount, style: amountStyle(strong ? 18 : 16, color: color)),
                ),
              ),
            ],
          ),
        );

    return Padding(
      key: const ValueKey('forecast-by'),
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('By ${f.lastDay}\u00a0$month', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: k.ink)),
          const SizedBox(height: 10),
          if (f.hasMoneyIn) row('In', '~${aboutMoney(f.expectedIn)}', k.moneyIn),
          row('Out', '~${aboutMoney(f.expectedOut)}', k.ink),
          if (f.hasMoneyIn)
            row(short ? 'Short' : 'Left', 'about ${aboutMoney(f.left)}', short ? k.cili : k.ink, strong: true),
        ],
      ),
    );
  }
}

/// A rounded bar outline drawn in dashes: where this month's spending is likely to end.
class _DashedOutline extends CustomPainter {
  final Color color;
  _DashedOutline(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final r = Radius.circular(size.width / 2);
    final path = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, r).deflate(0.75));
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 7) {
        canvas.drawPath(m.extractPath(d, (d + 4).clamp(0, m.length)), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedOutline old) => old.color != color;
}

/// One spending type in the chosen month: its share as a bar in the type's colour, a tick at
/// its usual amount, and a note on how it compares.
class _TypeRow extends StatelessWidget {
  final String category;
  final double amount;
  final double? usual;
  final double scale;
  final bool current;

  /// What this type is likely to reach by day [lastDay] (this month with a forecast only).
  final double? likely;
  final int lastDay;

  /// Records of this type to sort into a real type (Other only), and what opens the sorting.
  final int toSort;
  final VoidCallback? onSort;
  const _TypeRow({
    super.key,
    required this.category,
    required this.amount,
    required this.usual,
    required this.scale,
    required this.current,
    required this.likely,
    required this.lastDay,
    this.toSort = 0,
    this.onSort,
  });

  @override
  Widget build(BuildContext context) {
    final k = KiraColors.of(context);
    final cat = categoryOf(category);
    final note = typeNote(amount, usual, current: current, likely: likely, lastDay: lastDay);
    double share(double v) => scale < 0.005 ? 0 : (v / scale).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Text(cat.label, style: TextStyle(fontSize: 17, color: k.ink)),
              ),
              const SizedBox(width: 12),
              Text(plainMoney(money(amount)), style: amountStyle(17, color: k.ink)),
            ],
          ),
          const SizedBox(height: 5),
          ExcludeSemantics(
            child: SizedBox(
              height: 12,
              child: LayoutBuilder(
                builder: (context, box) => Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 3,
                      child: Container(
                        height: 6,
                        decoration: BoxDecoration(color: k.fill, borderRadius: BorderRadius.circular(3)),
                      ),
                    ),
                    Positioned(
                      left: 0,
                      top: 3,
                      child: GrowTo(
                        box.maxWidth * share(amount),
                        builder: (context, w) => Container(
                          width: w,
                          height: 6,
                          decoration: BoxDecoration(color: cat.color, borderRadius: BorderRadius.circular(3)),
                        ),
                      ),
                    ),
                    if ((usual ?? 0) > 0.005)
                      Positioned(
                        left: (box.maxWidth * share(usual!) - 1).clamp(0.0, box.maxWidth - 2),
                        top: 0,
                        child: Container(width: 2, height: 12, color: k.ink),
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (note != null) ...[
            const SizedBox(height: 5),
            Text(note.text, style: TextStyle(fontSize: 13, color: note.more ? k.cili : k.muted)),
          ],
          if (toSort > 0 && onSort != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const ValueKey('sort-other'),
                onPressed: onSort,
                style: TextButton.styleFrom(padding: EdgeInsets.zero, textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                icon: const Icon(Icons.sell_outlined, size: 17),
                label: Text('Sort $toSort record${toSort == 1 ? '' : 's'}'),
              ),
            ),
        ],
      ),
    );
  }
}
