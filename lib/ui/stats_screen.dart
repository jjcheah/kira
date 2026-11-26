import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../state/forecast.dart';
import '../state/spending_stats.dart';
import '../util.dart';
import 'app_scope.dart';
import 'kira_theme.dart';
import 'motion.dart';

/// The Stats tab: how much was spent each month, and on what. Money out only.
/// Category colours are used here and nowhere else.
class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});
  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  int _months = 6;
  String? _selected;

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
        appBar: AppBar(title: const Text('Spending')),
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
    // Bars and ticks share one scale, so a type's bar can be read against its usual amount.
    var scale = 0.0;
    for (final r in month.outByType.entries) {
      final usual = stats.typeAverage[r.key] ?? 0;
      scale = [scale, r.value, usual].reduce((a, b) => a > b ? a : b);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Spending')),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.end,
                    spacing: 12,
                    children: [
                      Text('Spent per month', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: k.ink)),
                      if (stats.average != null)
                        Text('Average ${money(stats.average!)}', style: TextStyle(fontSize: 13, color: k.muted)),
                    ],
                  ),
                  if (stats.hasEarlier)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () => setState(() => _months += 6),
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
          ),
          SliverFillRemaining(
            hasScrollBody: false,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: k.sheet,
                border: Border(top: BorderSide(color: k.rule)),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '${monthTitle(selected)}${isCurrent ? ' so far' : ''}',
                      style: TextStyle(fontSize: 15, color: k.muted),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: CountTo(
                        month.moneyOut,
                        builder: (context, v) => Text(money(v), style: amountStyle(36, color: k.ink)),
                      ),
                    ),
                    if (isCurrent && ahead != null)
                      Text(
                        'Likely about ${aboutMoney(ahead.expectedOut)} by the ${ordinalDay(ahead.lastDay)}',
                        key: const ValueKey('stats-likely'),
                        style: TextStyle(fontSize: 13, color: k.muted),
                      ),
                    if (isCurrent && f.learning && f.learningUntil != null)
                      Text(
                        'Kira is still learning your spending. A forecast appears from '
                        '${DateFormat('d\u00a0MMM').format(parseIso(f.learningUntil!))}.',
                        key: const ValueKey('stats-learning'),
                        style: TextStyle(fontSize: 13, color: k.muted),
                      ),
                    const SizedBox(height: 14),
                    if (month.outByType.isEmpty)
                      Text('Nothing spent this month.', style: TextStyle(fontSize: 15, color: k.muted)),
                    for (final r in month.outByType.entries)
                      _TypeRow(
                        category: r.key,
                        amount: r.value,
                        // A type with no spending in the complete months averages zero.
                        usual: stats.average == null ? null : stats.typeAverage[r.key] ?? 0,
                        scale: scale,
                        current: isCurrent,
                        likely: isCurrent ? ahead?.likelyFor(r.key) : null,
                        lastDay: f.lastDay,
                      ),
                    if (isCurrent && ahead != null) ...[
                      _ComingUp(ahead, today: DateTime.now().day),
                      _ByMonthEnd(ahead),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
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
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Coming up', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: k.ink)),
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
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('By ${f.lastDay}\u00a0$month', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: k.ink)),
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
  const _TypeRow({
    required this.category,
    required this.amount,
    required this.usual,
    required this.scale,
    required this.current,
    required this.likely,
    required this.lastDay,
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
                child: Text(cat.label, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: k.ink)),
              ),
              const SizedBox(width: 12),
              Text(plainMoney(money(amount)), style: amountStyle(18, color: k.ink)),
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
                        decoration: BoxDecoration(color: k.tile, borderRadius: BorderRadius.circular(3)),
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
            Text(note.text, style: TextStyle(fontSize: 12.5, color: note.more ? k.cili : k.muted)),
          ],
        ],
      ),
    );
  }
}
