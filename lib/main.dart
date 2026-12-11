import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'state/app_state.dart';
import 'ui/app_scope.dart';
import 'ui/expenses_screen.dart';
import 'ui/home_screen.dart';
import 'ui/kira_theme.dart';
import 'ui/motion.dart';
import 'ui/onboarding_screen.dart';
import 'ui/settings_screen.dart';
import 'ui/stats_screen.dart';
import 'ui/tab_pager.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final state = await AppState.load();
  runApp(KiraApp(state: state));
}

class KiraApp extends StatelessWidget {
  final AppState state;
  const KiraApp({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    return AppScope(
      notifier: state,
      child: ListenableBuilder(
        listenable: state,
        builder: (context, _) => MaterialApp(
          title: 'Kira',
          debugShowCheckedModeBanner: false,
          theme: kiraTheme(Brightness.light),
          darkTheme: kiraTheme(Brightness.dark),
          themeMode: state.themeMode,
          home: const _Gate(),
        ),
      ),
    );
  }
}

class _Gate extends StatelessWidget {
  const _Gate();
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return s.onboarded ? const RootShell() : const OnboardingScreen();
  }
}

class RootShell extends StatefulWidget {
  const RootShell({super.key});
  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> with WidgetsBindingObserver, TickerProviderStateMixin {
  int _tab = 0;

  /// How often each tab has been opened; its bars grow again on each visit.
  final _visits = [0, 0, 0, 0];

  /// The tabs sit side by side: swipe sideways to move between them.
  final _pages = PageController();

  /// One per tab, so tapping the open tab again can scroll it back to the top.
  final _scrolls = List.generate(4, (_) => ScrollController());

  /// A tab further than next door fades in over the last one instead of sliding past the ones between.
  late final AnimationController _fade = AnimationController(vsync: this, value: 1);

  /// Glides the tab bar's pill across the tabs between on a jump like that, since the pages don't.
  late final AnimationController _glide = AnimationController(vsync: this);
  late final CurvedAnimation _glideCurve = CurvedAnimation(parent: _glide, curve: Curves.easeOutCubic);
  double _glideFrom = 0, _glideTo = 0;

  /// Where the tab bar's pill is: the pages' own position, so it follows a swipe under the finger.
  double _pillAt() {
    if (_glide.isAnimating) return lerpDouble(_glideFrom, _glideTo, _glideCurve.value)!;
    if (_pages.hasClients && _pages.position.haveDimensions) return _pages.page ?? _tab.toDouble();
    return _tab.toDouble();
  }

  /// How far through its move the pill is, so it stretches most halfway between tabs.
  double _pillStretch() {
    if (_glide.isAnimating) return _glideCurve.value;
    final p = _pillAt();
    return p - p.floor();
  }

  /// Makes [i] the open tab: a tick, the keyboard put away, its bars grown again.
  void _select(int i) {
    if (i == _tab) return;
    HapticFeedback.selectionClick();
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _tab = i;
      _visits[i]++;
    });
  }

  /// Opens tab [i] from the tab bar or a link. The tab next door slides in; one further away
  /// fades in. The open tab tapped again scrolls back to its top.
  void _open(int i) {
    if (i == _tab) {
      final sc = _scrolls[i];
      if (sc.hasClients && sc.offset > 0) {
        final d = Motion.of(context, Motion.medium);
        d == Duration.zero ? sc.jumpTo(0) : sc.animateTo(0, duration: d * 1.5, curve: Curves.easeOutCubic);
      }
      return;
    }
    final next = (i - _tab).abs() == 1;
    _select(i);
    if (!_pages.hasClients) return;
    final d = Motion.of(context, Motion.medium);
    if (d == Duration.zero) {
      _pages.jumpToPage(i);
    } else if (next) {
      _pages.animateToPage(i, duration: d, curve: Curves.easeOutCubic);
    } else {
      _glideFrom = _pillAt();
      _glideTo = i.toDouble();
      _glide.duration = d * 1.4;
      _glide.forward(from: 0);
      _pages.jumpToPage(i);
      _fade.duration = Motion.of(context, Motion.quick);
      _fade.forward(from: 0);
    }
  }

  /// Changed to open Stats afresh on this month, from the Record tab's forecast line.
  int _statsKey = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pages.dispose();
    for (final sc in _scrolls) {
      sc.dispose();
    }
    _fade.dispose();
    _glideCurve.dispose();
    _glide.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _sync();
  }

  Future<void> _sync() async {
    final s = AppScope.read(context);
    await s.refreshCaptureStatus();
    await s.pollCaptures();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    // Back from another tab returns to Record; back on Record leaves the app.
    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _open(0);
      },
      child: Scaffold(
      // The tab bar floats over the pages, which scroll on underneath it.
      extendBody: true,
      body: FadeTransition(
        opacity: CurvedAnimation(parent: _fade, curve: Curves.easeOut),
        child: TabPager(
          controller: _pages,
          child: PageView(
            controller: _pages,
            onPageChanged: _select,
            children: [
              for (final (i, tab) in [
                HomeScreen(
                  onOpenHistory: () => _open(1),
                  onOpenForecast: () {
                    _statsKey++;
                    _open(2);
                  },
                ),
                const ExpensesScreen(),
                StatsScreen(key: ValueKey(_statsKey)),
                const SettingsScreen(),
              ].indexed)
                _KeepAlive(
                  child: PrimaryScrollController(
                    controller: _scrolls[i],
                    // Android lists don't pick this up by themselves; each tab's main list should.
                    automaticallyInheritForPlatforms: TargetPlatform.values.toSet(),
                    child: TabVisit(visits: _visits[i], child: tab),
                  ),
                ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: _FloatingTabBar(
        child: SlidingTabIndicator(
        listenable: Listenable.merge([_pages, _glide]),
        position: _pillAt,
        stretch: _pillStretch,
        color: NavigationBarTheme.of(context).indicatorColor ?? Colors.transparent,
        // No ripple or press flash on the tabs: the sliding pill is the only feedback.
        child: Theme(
        data: Theme.of(context).copyWith(splashFactory: NoSplash.splashFactory),
        child: NavigationBar(
        // The sliding pill underneath stands in for the bar's own highlight.
        indicatorColor: Colors.transparent,
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        selectedIndex: _tab,
        onDestinationSelected: _open,
        destinations: [
          NavigationDestination(
            icon: PopOnIncrease(
              count: s.pending.length,
              child: Badge(
                isLabelVisible: s.pending.isNotEmpty,
                label: Text('${s.pending.length}'),
                child: const Icon(Icons.bolt),
              ),
            ),
            selectedIcon: const Icon(Icons.bolt),
            label: 'Record',
          ),
          const NavigationDestination(
            icon: Icon(Icons.receipt_long),
            selectedIcon: Icon(Icons.receipt_long),
            label: 'History',
          ),
          const NavigationDestination(
            icon: Icon(Icons.bar_chart),
            selectedIcon: Icon(Icons.bar_chart),
            label: 'Stats',
          ),
          const NavigationDestination(
            icon: Icon(Icons.settings),
            selectedIcon: Icon(Icons.settings),
            label: 'Settings',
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

/// Keeps a tab's place, typing and scroll while another tab is open.
class _KeepAlive extends StatefulWidget {
  final Widget child;
  const _KeepAlive({required this.child});
  @override
  State<_KeepAlive> createState() => _KeepAliveState();
}

class _KeepAliveState extends State<_KeepAlive> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

/// The tab bar as a capsule of frosted glass floating above the bottom edge. Hidden while the
/// keyboard is open, so it never sits on top of what is being typed.
class _FloatingTabBar extends StatelessWidget {
  final Widget child;
  const _FloatingTabBar({required this.child});

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.viewInsetsOf(context).bottom > 0) return const SizedBox.shrink();
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, bottom + 10),
      child: Glass(
        radius: 32,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: MediaQuery.removePadding(context: context, removeBottom: true, child: child),
        ),
      ),
    );
  }
}
