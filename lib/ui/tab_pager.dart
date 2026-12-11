import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Gives the pages of the tab pager the controller that turns them, so a row with its own
/// sideways swipe can still hand a swipe the other way over to the pages.
class TabPager extends InheritedWidget {
  final PageController controller;
  const TabPager({super.key, required this.controller, required super.child});

  static PageController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TabPager>()?.controller;

  @override
  bool updateShouldNotify(TabPager old) => old.controller != controller;
}

/// For a row that swipes only towards the start (like swipe to delete): a swipe the other way,
/// towards the previous tab, turns the page instead of being swallowed by the row.
class PassBackSwipe extends StatelessWidget {
  final Widget child;
  const PassBackSwipe({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final pages = TabPager.maybeOf(context);
    if (pages == null) return child;
    final sign = Directionality.of(context) == TextDirection.ltr ? 1.0 : -1.0;
    // The phone's own touch slop, as the row's swipe uses; without it this would wait for Flutter's larger default.
    final settings = MediaQuery.maybeGestureSettingsOf(context);
    return RawGestureDetector(
      gestures: {
        _BackSwipe: GestureRecognizerFactoryWithHandlers<_BackSwipe>(
          () => _BackSwipe(sign),
          (r) {
            r.gestureSettings = settings;
            Drag? drag;
            r.onStart = (d) {
              drag = pages.hasClients ? pages.position.drag(d, () => drag = null) : null;
            };
            r.onUpdate = (d) => drag?.update(d);
            r.onEnd = (d) => drag?.end(d);
            r.onCancel = () => drag?.cancel();
          },
        ),
      },
      child: child,
    );
  }
}

/// A sideways drag that claims the pointer at half the usual distance, and only when it goes
/// mostly towards [sign]. Claiming early lets it win over the row's own swipe, which waits for
/// the full distance before claiming.
class _BackSwipe extends HorizontalDragGestureRecognizer {
  final double sign;
  _BackSwipe(this.sign);

  Offset _moved = Offset.zero;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    _moved = Offset.zero;
    super.addAllowedPointer(event);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerMoveEvent) _moved += event.delta;
    super.handleEvent(event);
  }

  @override
  bool hasSufficientGlobalDistanceToAccept(PointerDeviceKind pointerDeviceKind, double? deviceTouchSlop) =>
      _moved.dx * sign > computeHitSlop(pointerDeviceKind, gestureSettings) / 2 && _moved.dx.abs() > _moved.dy.abs() * 2;
}

/// The tab bar's highlight as one pill that slides under the tabs, following [position]: 0 on
/// the first tab, 1.5 halfway between the second and third, and so on. It stretches a little
/// while moving, and settles back to its size on a tab.
///
/// [child] is a [NavigationBar] whose own indicator is hidden. The pill covers each tab whole,
/// icon and label, a few points in from the tab's edges, measured after layout.
class SlidingTabIndicator extends StatefulWidget {
  final Listenable listenable;
  final double Function() position;

  /// How far through a move the pill is, 0 to 1, for its stretch.
  final double Function() stretch;
  final Color color;
  final Widget child;
  const SlidingTabIndicator({
    super.key,
    required this.listenable,
    required this.position,
    required this.stretch,
    required this.color,
    required this.child,
  });

  @override
  State<SlidingTabIndicator> createState() => _SlidingTabIndicatorState();
}

class _SlidingTabIndicatorState extends State<SlidingTabIndicator> {
  /// How far in from a tab's edges the pill sits.
  static const _inset = 3.0;

  final _stack = GlobalKey();

  /// The pill's place on each tab, in tab order.
  List<Rect> _spots = const [];

  void _measure() {
    if (!mounted) return;
    final box = _stack.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final spots = <Rect>[];
    void visit(Element e) {
      if (e.widget is NavigationDestination) {
        final r = e.findRenderObject() as RenderBox?;
        if (r != null && r.hasSize) {
          spots.add((r.localToGlobal(Offset.zero, ancestor: box) & r.size).deflate(_inset));
        }
        return;
      }
      e.visitChildElements(visit);
    }

    (_stack.currentContext! as Element).visitChildElements(visit);
    spots.sort((a, b) => a.left.compareTo(b.left));
    if (!listEquals(spots, _spots)) setState(() => _spots = spots);
  }

  @override
  Widget build(BuildContext context) {
    // Measure after every layout of the bar: text size, width and labels can all move the tabs.
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    return Stack(
      key: _stack,
      children: [
        if (_spots.length > 1)
          AnimatedBuilder(
            animation: widget.listenable,
            builder: (context, _) {
              final p = widget.position().clamp(0.0, _spots.length - 1.0);
              final i = p.floor().clamp(0, _spots.length - 2);
              final at = Rect.lerp(_spots[i], _spots[i + 1], p - i)!;
              final w = at.width * (1 + 0.2 * sin(pi * widget.stretch().clamp(0.0, 1.0)));
              return Positioned.fromRect(
                rect: Rect.fromCenter(center: at.center, width: w, height: at.height),
                child: DecoratedBox(
                  key: const ValueKey('tab-pill'),
                  decoration: ShapeDecoration(color: widget.color, shape: const StadiumBorder()),
                ),
              );
            },
          ),
        widget.child,
      ],
    );
  }
}
