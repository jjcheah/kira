import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models.dart';
import '../util.dart';
import 'app_scope.dart';
import 'confirm_card.dart';
import 'expenses_screen.dart';
import 'keep_running_screen.dart';
import 'kira_theme.dart';
import 'motion.dart';
import 'quick_entry_bar.dart';
import 'record_header.dart';

/// The Record tab: this month at a glance, payments to confirm, what was saved today,
/// and quick entry docked at the bottom.
class HomeScreen extends StatefulWidget {
  /// Opens the History tab; the top strip calls it.
  final VoidCallback? onOpenHistory;

  /// Opens the Stats tab on this month; the forecast line calls it.
  final VoidCallback? onOpenForecast;
  const HomeScreen({super.key, this.onOpenHistory, this.onOpenForecast});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  /// "Add money in" in the header switches the quick entry bar to money in.
  final _entryMode = QuickEntryMode();

  @override
  void dispose() {
    _entryMode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    // Newest captures first, typed entries (no flag) before flagged ones.
    final pending = s.pending.reversed.toList();
    final ready = pending.where((p) => p.flag == Flag.none && (p.amount ?? 0) > 0).toList();
    final today = isoDay(DateTime.now());
    final saved = s.expenses.where((e) => e.date == today).toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    return Scaffold(
      // The shell's Scaffold already lifts the body above the keyboard.
      resizeToAvoidBottomInset: false,
      body: Column(
        children: [
          // Teal behind the status bar; the header itself scrolls with the list.
          AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle.light,
            child: Container(height: MediaQuery.paddingOf(context).top, color: KiraColors.of(context).header),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async {
                await s.refreshCaptureStatus();
                final n = await s.pollCaptures();
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(n == 0 ? 'No new payments' : '$n new payment${n == 1 ? '' : 's'} to confirm'),
                    duration: const Duration(seconds: 2),
                  ),
                );
              },
              child: ListView(
                padding: const EdgeInsets.only(bottom: 16),
                children: [
                  RecordHeader(
                    key: const ValueKey('record-header'),
                    onOpenHistory: widget.onOpenHistory,
                    onOpenForecast: widget.onOpenForecast,
                    onAddMoneyIn: _entryMode.startMoneyIn,
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (!s.captureEnabled) ...[
                          const SizedBox(height: 8),
                          Card(
                            child: ListTile(
                              leading: Icon(Icons.notifications_off_outlined, color: KiraColors.of(context).tileIcon),
                              title: const Text('Automatic capture is off'),
                              subtitle: const Text(
                                'Let Kira read payment notifications from your bank and e-wallet apps.',
                              ),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: s.capture.openSettings,
                            ),
                          ),
                        ],
                        if (s.captureStalled) ...[
                          const SizedBox(height: 8),
                          Card(
                            color: c.errorContainer,
                            child: ListTile(
                              leading: Icon(Icons.notifications_paused_outlined, color: c.onErrorContainer),
                              title: Text(
                                'Kira stopped receiving notifications',
                                style: TextStyle(color: c.onErrorContainer),
                              ),
                              subtitle: Text(
                                'Your phone paused Kira in the background. Tap to fix it.',
                                style: TextStyle(color: c.onErrorContainer),
                              ),
                              trailing: Icon(Icons.chevron_right, color: c.onErrorContainer),
                              onTap: () =>
                                  Navigator.push(context, MaterialPageRoute(builder: (_) => const KeepRunningScreen())),
                            ),
                          ),
                        ],
                        if (pending.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  'To confirm',
                                  style: t.titleMedium?.copyWith(fontSize: 17, fontWeight: FontWeight.w600),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Badge(
                                label: Text('${pending.length}'),
                                largeSize: 20,
                                padding: const EdgeInsets.symmetric(horizontal: 7),
                              ),
                              const Spacer(),
                              if (ready.length > 1)
                                TextButton(
                                  onPressed: () async {
                                    var saved = 0;
                                    for (final p in ready) {
                                      if (await s.confirm(p) == null) saved++;
                                    }
                                    if (saved > 0) HapticFeedback.lightImpact();
                                    if (!context.mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text('Saved $saved record${saved == 1 ? '' : 's'}')),
                                    );
                                  },
                                  child: Text('Save all ${ready.length}', overflow: TextOverflow.ellipsis),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                        ],
                        _Slips(pending, key: const ValueKey('slips')),
                        if (pending.isEmpty) FadeIn(child: _NothingToConfirm(captureOn: s.captureEnabled && !s.captureStalled)),
                        if (saved.isNotEmpty) _Today(today, saved, key: const ValueKey('today')),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          QuickEntryBar(mode: _entryMode),
        ],
      ),
    );
  }
}

/// The slips to confirm. A new one slides down into place; a saved or discarded one slides
/// away to the side while the rest close the gap. Slips already here when the app opens stay still.
class _Slips extends StatefulWidget {
  final List<PendingItem> items;
  const _Slips(this.items, {super.key});
  @override
  State<_Slips> createState() => _SlipsState();
}

class _SlipsState extends State<_Slips> {
  /// What is on screen, in order: the current slips and any still sliding away.
  late List<({PendingItem item, bool leaving, bool enter})> _shown = [
    for (final p in widget.items) (item: p, leaving: false, enter: false),
  ];

  @override
  void didUpdateWidget(_Slips old) {
    super.didUpdateWidget(old);
    final now = {for (final p in widget.items) p.id};
    final before = {for (final e in _shown) e.item.id};
    final next = [for (final p in widget.items) (item: p, leaving: false, enter: !before.contains(p.id))];
    // Keep each slip that has gone where it was, sliding away.
    for (final (i, e) in _shown.indexed) {
      if (!now.contains(e.item.id)) next.insert(min(i, next.length), (item: e.item, leaving: true, enter: false));
    }
    _shown = next;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final e in _shown)
          SlipMotion(
            key: ValueKey('slip-${e.item.id}'),
            enter: e.enter,
            leaving: e.leaving,
            onGone: () => setState(() => _shown.removeWhere((x) => x.item.id == e.item.id && x.leaving)),
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: ConfirmCard(key: ValueKey(e.item.id), item: e.item),
            ),
          ),
      ],
    );
  }
}

/// Kept short so what was saved today shows without scrolling.
class _NothingToConfirm extends StatelessWidget {
  final bool captureOn;
  const _NothingToConfirm({required this.captureOn});

  @override
  Widget build(BuildContext context) {
    final k = KiraColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(Icons.check_circle_outline, size: 20, color: k.muted),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Nothing to confirm', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: k.ink)),
                const SizedBox(height: 2),
                Text(
                  captureOn
                      ? 'Payments from your bank and e-wallet apps show up here for you to check.'
                      : 'Type what you spent below, like "nasi lemak 5".',
                  style: TextStyle(fontSize: 13, height: 1.35, color: k.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// What was saved today, newest first, as the same rows History shows: tap to fix, swipe to delete.
/// Saving a slip no longer makes it vanish; it lands here.
class _Today extends StatelessWidget {
  final String date;
  final List<Expense> records;
  const _Today(this.date, this.records, {super.key});

  @override
  Widget build(BuildContext context) {
    final k = KiraColors.of(context);
    var out = 0.0, inn = 0.0;
    for (final e in records) {
      e.direction == Direction.moneyIn ? inn += e.amount : out += e.amount;
    }
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.end,
              spacing: 12,
              children: [
                Semantics(
                  header: true,
                  child: Text(dayHeading(date), style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: k.ink)),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (inn > 0) ...[
                        Text('+ ${plainMoney(money(inn))}', style: amountStyle(15, color: k.moneyIn, weight: FontWeight.w600)),
                        const SizedBox(width: 10),
                      ],
                      if (out > 0)
                        Text(plainMoney(money(out)), style: amountStyle(15, color: k.muted, weight: FontWeight.w600)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Material(
            color: k.sheet,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: k.rule),
            ),
            child: Column(
              children: [
                for (final (i, e) in records.indexed) ...[
                  if (i > 0) Divider(height: 1, indent: 74, color: k.rule.withValues(alpha: 0.6)),
                  LedgerRow(e, key: ValueKey('today-${e.id}')),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
