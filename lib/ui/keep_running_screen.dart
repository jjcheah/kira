import 'package:flutter/material.dart';

import 'app_scope.dart';

/// Steps that stop the phone from pausing Kira in the background, by phone maker.
/// Paths are as they appear in English; menus differ a little between versions.
List<String> keepRunningSteps(String brand) {
  final b = brand.toLowerCase();
  if (b.contains('honor') || b.contains('huawei')) {
    return [
      'Settings → Apps → App launch → Kira.',
      'Switch off "Manage automatically".',
      'Turn on Auto-launch, Secondary launch and Run in background.',
    ];
  }
  if (b.contains('xiaomi') || b.contains('redmi') || b.contains('poco')) {
    return [
      'Settings → Apps → Manage apps → Kira.',
      'Turn on Autostart.',
      'Battery saver → No restrictions.',
    ];
  }
  if (b.contains('oppo') || b.contains('realme') || b.contains('oneplus')) {
    return [
      'Settings → Apps → App management → Kira → Battery usage.',
      'Turn on Allow background activity and Allow auto launch.',
    ];
  }
  if (b.contains('vivo') || b.contains('iqoo')) {
    return [
      'Settings → Battery → Background power consumption management → Kira → Allow.',
      'Settings → Apps → Autostart → turn on Kira.',
    ];
  }
  if (b.contains('samsung')) {
    return [
      'Settings → Apps → Kira → Battery → Unrestricted.',
      'Settings → Battery → Background usage limits: make sure Kira is not in Sleeping apps or Deep sleeping apps.',
    ];
  }
  return ['Settings → Apps → Kira → Battery → Unrestricted.'];
}

/// Explains why capture can stop and how to keep it going on this phone.
class KeepRunningScreen extends StatefulWidget {
  const KeepRunningScreen({super.key});
  @override
  State<KeepRunningScreen> createState() => _KeepRunningScreenState();
}

class _KeepRunningScreenState extends State<KeepRunningScreen> {
  bool _working = false;

  Future<void> _reconnect() async {
    final s = AppScope.read(context);
    setState(() => _working = true);
    await s.refreshCaptureStatus();
    if (!mounted) return;
    setState(() => _working = false);
    final msg = !s.captureEnabled
        ? 'Notification access is off. Turn it on for Kira first.'
        : s.captureStalled
            ? 'The phone did not let Kira reconnect. Switch Kira\'s notification access off and on.'
            : 'Kira is receiving notifications again.';
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final brand = s.phoneBrand.trim();
    final steps = keepRunningSteps(brand);

    Widget step(int n, String text) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 12,
                backgroundColor: c.primaryContainer,
                child: Text('$n', style: t.labelMedium?.copyWith(color: c.onPrimaryContainer)),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(text, style: t.bodyLarge)),
            ],
          ),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Keep Kira running')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Card(
            color: s.captureStalled ? c.errorContainer : c.primaryContainer,
            child: ListTile(
              leading: Icon(
                s.captureStalled ? Icons.notifications_paused_outlined : Icons.notifications_active,
                color: s.captureStalled ? c.onErrorContainer : c.onPrimaryContainer,
              ),
              title: Text(
                !s.captureEnabled
                    ? 'Notification access is off'
                    : s.captureStalled
                        ? 'Not receiving notifications'
                        : 'Receiving notifications',
                style: TextStyle(color: s.captureStalled ? c.onErrorContainer : c.onPrimaryContainer),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Some phones pause apps in the background to save battery. When that happens '
            'Kira stops seeing payment notifications until you open it again.',
            style: t.bodyMedium?.copyWith(color: c.onSurfaceVariant),
          ),
          const SizedBox(height: 20),
          Text(brand.isEmpty ? 'On this phone' : 'On your $brand phone', style: t.titleMedium),
          const SizedBox(height: 12),
          for (var i = 0; i < steps.length; i++) step(i + 1, steps[i]),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: s.capture.openBackgroundSettings,
            icon: const Icon(Icons.open_in_new),
            label: const Text('Open phone settings'),
          ),
          const SizedBox(height: 24),
          Text('If it still stops', style: t.titleMedium),
          const SizedBox(height: 8),
          Text(
            'Tap Reconnect now. If that does not help, switch Kira\'s notification access off and on again.',
            style: t.bodyMedium?.copyWith(color: c.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _working ? null : _reconnect,
            icon: const Icon(Icons.sync),
            label: const Text('Reconnect now'),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: s.capture.openSettings,
            child: const Text('Open notification access'),
          ),
        ],
      ),
    );
  }
}
