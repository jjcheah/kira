// The small motion helpers: numbers roll, bars grow, and the phone's "Remove animations" stops both.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/ui/motion.dart';

void main() {
  Widget count(double v, {bool still = false}) => MediaQuery(
        data: MediaQueryData(disableAnimations: still),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: CountTo(v, builder: (_, x) => Text(x.toStringAsFixed(0))),
        ),
      );

  testWidgets('a number shows as is at first, then rolls to its new value', (tester) async {
    await tester.pumpWidget(count(10));
    expect(find.text('10'), findsOneWidget);
    await tester.pumpWidget(count(110));
    await tester.pump(const Duration(milliseconds: 100));
    final mid = double.parse(tester.widget<Text>(find.byType(Text)).data!);
    expect(mid, greaterThan(10));
    expect(mid, lessThan(110));
    await tester.pumpAndSettle();
    expect(find.text('110'), findsOneWidget);
  });

  testWidgets('with Remove animations on, a number jumps straight to its value', (tester) async {
    await tester.pumpWidget(count(10, still: true));
    await tester.pumpWidget(count(110, still: true));
    await tester.pump();
    expect(find.text('110'), findsOneWidget);
  });

  Widget grow(double v, int visits) => MediaQuery(
        data: const MediaQueryData(),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: TabVisit(visits: visits, child: GrowTo(v, builder: (_, x) => Text(x.toStringAsFixed(0)))),
        ),
      );

  testWidgets('a bar grows from nothing, and again each time its tab opens', (tester) async {
    await tester.pumpWidget(grow(100, 0));
    expect(find.text('0'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('100'), findsOneWidget);
    await tester.pumpWidget(grow(100, 1));
    expect(find.text('0'), findsOneWidget, reason: 'the tab was opened again');
    await tester.pumpAndSettle();
    expect(find.text('100'), findsOneWidget);
  });
}
