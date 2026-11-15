import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import 'app_scope.dart';

/// Shows every notification the capture service handed over and what Kira did
/// with it. Useful for checking that your bank's alerts are being read, and
/// for collecting real notification samples to improve the parser.
class CaptureLogScreen extends StatefulWidget {
  const CaptureLogScreen({super.key});
  @override
  State<CaptureLogScreen> createState() => _CaptureLogScreenState();
}

class _CaptureLogScreenState extends State<CaptureLogScreen> {
  late Future<List<CaptureLogEntry>> _log;

  /// Called on first build and whenever new notifications are processed,
  /// so the list stays current when you come back to the app.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reload();
  }

  void _reload() => _log = AppScope.read(context).db.log();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final muted = s.mutedApps;
    final fmt = DateFormat('d MMM, h:mm a');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Capture log'),
        actions: [
          IconButton(
            tooltip: 'Check for new payments',
            icon: const Icon(Icons.refresh),
            onPressed: () async {
              await s.pollCaptures();
              setState(_reload);
            },
          ),
          IconButton(
            tooltip: 'Clear log',
            icon: const Icon(Icons.delete_sweep_outlined),
            onPressed: () async {
              await s.db.clearLog();
              setState(_reload);
            },
          ),
        ],
      ),
      body: FutureBuilder<List<CaptureLogEntry>>(
        future: _log,
        builder: (context, snap) {
          final log = snap.data;
          if (log == null) return const Center(child: CircularProgressIndicator());
          if (log.isEmpty) {
            return Padding(
              padding: const EdgeInsets.all(32),
              child: Text(
                s.captureEnabled
                    ? 'Nothing yet. Make a payment with your bank or e-wallet app and its notification will appear here.'
                    : 'Automatic capture is off. Turn it on in Settings to start reading payment notifications.',
                textAlign: TextAlign.center,
                style: t.bodyMedium?.copyWith(color: c.onSurfaceVariant),
              ),
            );
          }
          final apps = <String, String>{for (final e in log) e.package: e.app};
          return ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text('Apps seen', style: t.titleSmall?.copyWith(color: c.primary)),
              ),
              for (final a in apps.entries)
                SwitchListTile(
                  dense: true,
                  title: Text(a.value),
                  subtitle: Text(a.key, style: t.bodySmall),
                  value: !muted.contains(a.key),
                  onChanged: (on) => s.setMuted(a.key, !on),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                child: Text('Latest notifications', style: t.titleSmall?.copyWith(color: c.primary)),
              ),
              for (final e in log)
                ListTile(
                  isThreeLine: true,
                  title: Row(
                    children: [
                      Expanded(child: Text(e.app, overflow: TextOverflow.ellipsis)),
                      _OutcomeChip(e.outcome),
                    ],
                  ),
                  subtitle: Text(
                    '${fmt.format(DateTime.fromMillisecondsSinceEpoch(e.postedAt))}\n${e.text}',
                    maxLines: 5,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _OutcomeChip extends StatelessWidget {
  final String outcome;
  const _OutcomeChip(this.outcome);
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final good = outcome.startsWith('captured');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: good ? c.primaryContainer : c.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        outcome,
        style: TextStyle(fontSize: 11, color: good ? c.onPrimaryContainer : c.onSurfaceVariant),
      ),
    );
  }
}
