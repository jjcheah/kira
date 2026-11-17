import 'package:flutter/material.dart';

import '../models.dart';
import '../util.dart';
import 'app_scope.dart';
import 'confirm_card.dart';
import 'keep_running_screen.dart';
import 'month_summary.dart';
import 'quick_entry_bar.dart';
import 'today_strip.dart';

/// The Record tab: quick entry, the confirm inbox and this month's summary.
class HomeScreen extends StatelessWidget {
  /// Opens the History tab; the top strip calls it.
  final VoidCallback? onOpenHistory;
  const HomeScreen({super.key, this.onOpenHistory});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    // Newest captures first, typed entries (no flag) before flagged ones.
    final pending = s.pending.reversed.toList();
    final ready = pending.where((p) => p.flag == Flag.none && (p.amount ?? 0) > 0).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text('Kira', style: TextStyle(fontWeight: FontWeight.w700, color: c.primary)),
        actions: [
          if (s.captureEnabled && !s.captureStalled)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              // Capped so large text shortens the label instead of overflowing the bar.
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.6),
                child: Chip(
                  avatar: Icon(Icons.notifications_active, size: 16, color: c.primary),
                  label: const Text('Auto-capture on', overflow: TextOverflow.ellipsis),
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await s.refreshCaptureStatus();
          final n = await s.pollCaptures();
          if (!context.mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(n == 0 ? 'No new payments' : '$n new payment${n == 1 ? '' : 's'} to confirm'),
            duration: const Duration(seconds: 2),
          ));
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            TodayStrip(key: const ValueKey('today-strip'), onTap: onOpenHistory),
            const QuickEntryBar(),
            if (!s.captureEnabled) ...[
              const SizedBox(height: 12),
              Card(
                color: c.secondaryContainer,
                child: ListTile(
                  leading: Icon(Icons.notifications_off_outlined, color: c.onSecondaryContainer),
                  title: const Text('Automatic capture is off'),
                  subtitle: const Text('Let Kira read payment notifications from your bank and e-wallet apps.'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: s.capture.openSettings,
                ),
              ),
            ],
            if (s.captureStalled) ...[
              const SizedBox(height: 12),
              Card(
                color: c.errorContainer,
                child: ListTile(
                  leading: Icon(Icons.notifications_paused_outlined, color: c.onErrorContainer),
                  title: Text('Kira stopped receiving notifications', style: TextStyle(color: c.onErrorContainer)),
                  subtitle: Text(
                    'Your phone paused Kira in the background. Tap to fix it.',
                    style: TextStyle(color: c.onErrorContainer),
                  ),
                  trailing: Icon(Icons.chevron_right, color: c.onErrorContainer),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const KeepRunningScreen())),
                ),
              ),
            ],
            if (pending.isNotEmpty) ...[
              const SizedBox(height: 20),
              Row(
                children: [
                  Text('To confirm', style: t.titleMedium),
                  const SizedBox(width: 8),
                  Badge(label: Text('${pending.length}')),
                  const Spacer(),
                  if (ready.length > 1)
                    TextButton(
                      onPressed: () async {
                        var saved = 0;
                        for (final p in ready) {
                          if (await s.confirm(p) == null) saved++;
                        }
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Saved $saved record${saved == 1 ? '' : 's'}')),
                        );
                      },
                      child: Text('Save all ${ready.length}'),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              for (final p in pending) ...[
                ConfirmCard(key: ValueKey(p.id), item: p),
                const SizedBox(height: 10),
              ],
            ],
            const SizedBox(height: 20),
            MonthSummary(month: monthKey(DateTime.now())),
          ],
        ),
      ),
    );
  }
}
