import 'dart:math';

import 'package:flutter/material.dart';

/// Kira's motion: short, and only where money moves. Everything here turns off when the
/// phone's "Remove animations" setting is on.
abstract final class Motion {
  static const quick = Duration(milliseconds: 180);
  static const medium = Duration(milliseconds: 260);
  static const count = Duration(milliseconds: 300);

  /// [d], or no time at all when the phone asks for no animations.
  static Duration of(BuildContext context, Duration d) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false ? Duration.zero : d;
}

/// How many times a tab has been opened, so its bars can grow again each visit.
class TabVisit extends InheritedWidget {
  final int visits;
  const TabVisit({super.key, required this.visits, required super.child});

  static int of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<TabVisit>()?.visits ?? 0;

  @override
  bool updateShouldNotify(TabVisit old) => old.visits != visits;
}

/// A number that rolls to its new value when it changes. Shown as is the first time.
class CountTo extends StatelessWidget {
  final double value;
  final Widget Function(BuildContext context, double value) builder;
  const CountTo(this.value, {super.key, required this.builder});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: value, end: value),
        duration: Motion.of(context, Motion.count),
        curve: Curves.easeOutCubic,
        builder: (context, v, _) => builder(context, v),
      );
}

/// A bar length that grows from nothing when its tab opens, then moves to each new value.
class GrowTo extends StatelessWidget {
  final double value;
  final Widget Function(BuildContext context, double value) builder;
  const GrowTo(this.value, {super.key, required this.builder});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        key: ValueKey(TabVisit.of(context)),
        tween: Tween(begin: 0, end: value),
        duration: Motion.of(context, Motion.medium),
        curve: Curves.easeOutCubic,
        builder: (context, v, _) => builder(context, v),
      );
}

/// Slides and opens into place when first built with [enter], and folds away when [leaving]
/// turns true, then calls [onGone]. Sideways for a slip being put away, down from above for
/// a new one.
class SlipMotion extends StatefulWidget {
  final bool enter;
  final bool leaving;
  final VoidCallback? onGone;
  final Widget child;
  const SlipMotion({super.key, this.enter = false, this.leaving = false, this.onGone, required this.child});

  @override
  State<SlipMotion> createState() => _SlipMotionState();
}

class _SlipMotionState extends State<SlipMotion> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, value: widget.enter ? 0 : 1);
  late final CurvedAnimation _curve = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _c.duration = Motion.of(context, Motion.medium);
    if (widget.enter && _c.value == 0 && !_c.isAnimating) _c.forward();
  }

  @override
  void didUpdateWidget(SlipMotion old) {
    super.didUpdateWidget(old);
    if (widget.leaving && !old.leaving) {
      _c.reverse().whenCompleteOrCancel(() {
        if (mounted) widget.onGone?.call();
      });
    }
  }

  @override
  void dispose() {
    _curve.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final from = widget.leaving ? const Offset(0.35, 0) : const Offset(0, -0.15);
    return IgnorePointer(
      ignoring: widget.leaving,
      child: SizeTransition(
        sizeFactor: _curve,
        alignment: Alignment.topCenter,
        child: FadeTransition(
          opacity: _curve,
          child: SlideTransition(
            position: _curve.drive(Tween(begin: from, end: Offset.zero)),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// Fades in when first built.
class FadeIn extends StatelessWidget {
  final Widget child;
  const FadeIn({super.key, required this.child});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: Motion.of(context, Motion.medium),
        curve: Curves.easeOut,
        builder: (context, v, child) => Opacity(opacity: v, child: child),
        child: child,
      );
}

/// A short swell, 1 → [peak] → 1, each time [count] goes up.
class PopOnIncrease extends StatefulWidget {
  final int count;
  final double peak;
  final Widget child;
  const PopOnIncrease({super.key, required this.count, this.peak = 1.25, required this.child});

  @override
  State<PopOnIncrease> createState() => _PopOnIncreaseState();
}

class _PopOnIncreaseState extends State<PopOnIncrease> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this);

  @override
  void didUpdateWidget(PopOnIncrease old) {
    super.didUpdateWidget(old);
    final d = Motion.of(context, Motion.medium);
    if (widget.count > old.count && d > Duration.zero) {
      _c.duration = d;
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (context, child) =>
            Transform.scale(scale: 1 + (widget.peak - 1) * sin(pi * _c.value), child: child),
        child: widget.child,
      );
}
