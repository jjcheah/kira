import 'package:flutter/material.dart';

import 'app_scope.dart';

/// First launch: explains what Kira does and asks for notification access.
/// The notification text doubles as the "prominent disclosure" Google Play
/// requires before an app reads other apps' notifications.
class OnboardingScreen extends StatelessWidget {
  const OnboardingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final s = AppScope.of(context);

    Widget point(IconData icon, String title, String body) => Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                backgroundColor: c.primaryContainer,
                foregroundColor: c.onPrimaryContainer,
                child: Icon(icon, size: 20),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: t.titleSmall),
                    const SizedBox(height: 2),
                    Text(body, style: t.bodyMedium?.copyWith(color: c.onSurfaceVariant)),
                  ],
                ),
              ),
            ],
          ),
        );

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
          children: [
            Text('Kira', style: t.displaySmall?.copyWith(fontWeight: FontWeight.w700, color: c.primary)),
            const SizedBox(height: 8),
            Text('Record every ringgit in seconds.', style: t.titleLarge),
            const SizedBox(height: 28),
            point(Icons.notifications_active_outlined, 'Payments record themselves',
                'When your bank or e-wallet app sends a payment or money-received notification, Kira reads the amount for you.'),
            point(Icons.mic_none, 'Cash takes 2 seconds',
                'Type or say "nasi lemak 5". Malay, English or both.'),
            point(Icons.check_circle_outline, 'You confirm with one tap',
                'Nothing counts until you approve it. Top-ups and duplicate alerts are flagged so totals stay right.'),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Icon(Icons.lock_outline, size: 18, color: c.primary),
                      const SizedBox(width: 8),
                      Expanded(child: Text('How Kira uses notification access', style: t.titleSmall)),
                    ]),
                    const SizedBox(height: 8),
                    Text(
                      'Kira reads notifications from the apps on your phone to find payments and money received. '
                      'It keeps only notifications that mention an amount in RM, and ignores the rest. '
                      'Everything stays on this phone: nothing is uploaded, and Kira never asks for '
                      'your banking passwords. You can turn this off at any time in Android settings.',
                      style: t.bodyMedium,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: () async {
                await s.capture.openSettings();
                await s.completeOnboarding();
              },
              icon: const Icon(Icons.notifications_outlined),
              label: const Text('Turn on automatic capture'),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: s.completeOnboarding,
              style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              child: const Text('Not now, I will type my expenses'),
            ),
            const SizedBox(height: 8),
            Text(
              'On the next screen, find Kira in the list and switch it on.',
              textAlign: TextAlign.center,
              style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}
