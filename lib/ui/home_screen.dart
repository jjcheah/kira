import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models.dart';
import 'app_scope.dart';
import 'confirm_card.dart';
import 'keep_running_screen.dart';
import 'kira_theme.dart';
import 'quick_entry_bar.dart';
import 'record_header.dart';

/// The Record tab: this month at a glance, payments to confirm, and quick entry docked at the bottom.
class HomeScreen extends StatelessWidget {
  /// Opens the History tab; the top strip calls it.
  final VoidCallback? onOpenHistory;

  /// Opens the Stats tab on this month; the forecast line calls it.
  final VoidCallback? onOpenForecast;
  const HomeScreen({super.key, this.onOpenHistory, this.onOpenForecast});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    // Newest captures first, typed entries (no flag) before flagged ones.
    final pending = s.pending.reversed.toList();
    final ready = pending.where((p) => p.flag == Flag.none && (p.amount ?? 0) > 0).toList();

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
                    onOpenHistory: onOpenHistory,
                    onOpenForecast: onOpenForecast,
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
                          for (final p in pending) ...[
                            ConfirmCard(key: ValueKey(p.id), item: p),
                            const SizedBox(height: 10),
                          ],
                        ],
                        if (pending.isEmpty) _NothingToConfirm(captureOn: s.captureEnabled && !s.captureStalled),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const QuickEntryBar(),
        ],
      ),
    );
  }
}

class _NothingToConfirm extends StatelessWidget {
  final bool captureOn;
  const _NothingToConfirm({required this.captureOn});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Nothing to confirm', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(
            captureOn
                ? 'Payments from your bank and e-wallet apps show up here for you to check.'
                : 'Type what you spent below, like "nasi lemak 5".',
            style: t.bodyMedium?.copyWith(color: KiraColors.of(context).muted),
          ),
        ],
      ),
    );
  }
}
