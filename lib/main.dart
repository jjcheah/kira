import 'package:flutter/material.dart';

import 'state/app_state.dart';
import 'ui/app_scope.dart';
import 'ui/expenses_screen.dart';
import 'ui/home_screen.dart';
import 'ui/kira_theme.dart';
import 'ui/motion.dart';
import 'ui/onboarding_screen.dart';
import 'ui/settings_screen.dart';
import 'ui/stats_screen.dart';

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

class _RootShellState extends State<RootShell> with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  int _tab = 0;

  /// How often each tab has been opened; its bars grow again on each visit.
  final _visits = [0, 0, 0, 0];

  /// The opened tab fades in over the last one.
  late final AnimationController _fade = AnimationController(vsync: this, value: 1);

  void _open(int i) {
    if (i == _tab) return;
    setState(() {
      _tab = i;
      _visits[i]++;
    });
    final d = Motion.of(context, Motion.quick);
    if (d > Duration.zero) {
      _fade.duration = d;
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
    _fade.dispose();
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
    return Scaffold(
      // The tab bar floats over the pages, which scroll on underneath it.
      extendBody: true,
      body: FadeTransition(
        opacity: CurvedAnimation(parent: _fade, curve: Curves.easeOut),
        child: IndexedStack(
          index: _tab,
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
              TabVisit(visits: _visits[i], child: tab),
          ],
        ),
      ),
      bottomNavigationBar: _FloatingTabBar(
        child: NavigationBar(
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
    );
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
