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
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: _open,
        destinations: [
          NavigationDestination(
            icon: PopOnIncrease(
              count: s.pending.length,
              child: Badge(
                isLabelVisible: s.pending.isNotEmpty,
                label: Text('${s.pending.length}'),
                child: const Icon(Icons.bolt_outlined),
              ),
            ),
            selectedIcon: const Icon(Icons.bolt),
            label: 'Record',
          ),
          const NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long),
            label: 'History',
          ),
          const NavigationDestination(
            icon: Icon(Icons.bar_chart_outlined),
            selectedIcon: Icon(Icons.bar_chart),
            label: 'Stats',
          ),
          const NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}
