import 'package:flutter/material.dart';

import '../parsing/ai_parser.dart';
import 'app_scope.dart';
import 'capture_log_screen.dart';
import 'keep_running_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;

    Widget header(String text) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
          child: Text(text, style: t.titleSmall?.copyWith(color: c.primary)),
        );

    final voice = s.prefs.getString('voiceLocale') ?? '';

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          header('Payment notifications'),
          ListTile(
            leading: Icon(
              s.captureEnabled ? Icons.notifications_active : Icons.notifications_off_outlined,
              color: s.captureEnabled ? c.primary : c.onSurfaceVariant,
            ),
            title: Text('Automatic capture: ${s.captureEnabled ? 'On' : 'Off'}'),
            subtitle: Text(s.captureEnabled
                ? 'Kira reads payment and money-received notifications that mention an amount in RM.'
                : 'Allow notification access so payments record themselves.'),
            trailing: TextButton(
              onPressed: s.capture.openSettings,
              child: Text(s.captureEnabled ? 'Change' : 'Turn on'),
            ),
          ),
          ListTile(
            leading: Icon(
              s.captureStalled ? Icons.notifications_paused_outlined : Icons.battery_saver_outlined,
              color: s.captureStalled ? c.error : null,
            ),
            title: const Text('Keep Kira running'),
            subtitle: Text(s.captureStalled
                ? 'Not receiving notifications. Tap to fix.'
                : 'Stop your phone from pausing Kira in the background'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const KeepRunningScreen())),
          ),
          ListTile(
            leading: const Icon(Icons.list_alt),
            title: const Text('Capture log'),
            subtitle: const Text('See what Kira read, and mute apps that are not payments'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CaptureLogScreen())),
          ),

          header('AI reading (optional)'),
          SwitchListTile(
            secondary: const Icon(Icons.auto_awesome_outlined),
            title: const Text('Use AI for notes Kira can\'t read'),
            subtitle: Text(s.apiKey == null
                ? 'Needs a Claude API key'
                : 'Only the note you typed or spoke is sent to Claude (${AiParser.model}).'),
            value: s.aiSwitch && s.apiKey != null,
            onChanged: s.apiKey == null ? null : s.setAiSwitch,
          ),
          ListTile(
            leading: const Icon(Icons.key_outlined),
            title: const Text('Claude API key'),
            subtitle: Text(s.apiKey == null ? 'Not set' : 'Saved on this phone, ending ${_tail(s.apiKey!)}'),
            trailing: const Icon(Icons.edit_outlined),
            onTap: () => _editKey(context),
          ),

          header('Voice input'),
          ListTile(
            leading: const Icon(Icons.record_voice_over_outlined),
            title: const Text('Language'),
            trailing: DropdownButton<String>(
              value: voice,
              underline: const SizedBox(),
              items: const [
                DropdownMenuItem(value: '', child: Text('Phone default')),
                DropdownMenuItem(value: 'en_MY', child: Text('English (Malaysia)')),
                DropdownMenuItem(value: 'ms_MY', child: Text('Bahasa Melayu')),
              ],
              onChanged: (v) => s.setVoiceLocale(v ?? ''),
            ),
          ),

          header('Appearance'),
          ListTile(
            leading: const Icon(Icons.contrast),
            title: const Text('Theme'),
            trailing: DropdownButton<ThemeMode>(
              key: const ValueKey('theme-mode'),
              value: s.themeMode,
              underline: const SizedBox(),
              items: const [
                DropdownMenuItem(value: ThemeMode.system, child: Text('Phone default')),
                DropdownMenuItem(value: ThemeMode.light, child: Text('Light')),
                DropdownMenuItem(value: ThemeMode.dark, child: Text('Dark')),
              ],
              onChanged: (v) => s.setThemeMode(v ?? ThemeMode.system),
            ),
          ),

          header('Your data'),
          ListTile(
            leading: const Icon(Icons.ios_share),
            title: const Text('Export this month as CSV'),
            onTap: () => s.exportCsv(onlyMonth: s.month),
          ),
          ListTile(
            leading: const Icon(Icons.download_outlined),
            title: const Text('Export everything as CSV'),
            onTap: () => s.exportCsv(),
          ),
          ListTile(
            leading: const Icon(Icons.psychology_alt_outlined),
            title: const Text('Forget learned categories'),
            subtitle: Text('${s.learned.length} word${s.learned.length == 1 ? '' : 's'} learned from your corrections'),
            onTap: s.learned.isEmpty
                ? null
                : () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (d) => AlertDialog(
                        title: const Text('Forget learned categories?'),
                        content: const Text('Kira will go back to its built-in guesses. Saved expenses are not changed.'),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
                          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Forget')),
                        ],
                      ),
                    );
                    if (ok == true) await s.resetLearned();
                  },
          ),

          header('Privacy'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'Your expenses, captured notifications and learned words are stored only on this phone. '
              'Kira never asks for banking passwords. If you add a Claude API key, only the text of a '
              'quick-entry note that the built-in reader can\'t place is sent to Anthropic. '
              'Notification text is never sent.',
              style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }

  static String _tail(String k) => k.length <= 4 ? k : k.substring(k.length - 4);

  Future<void> _editKey(BuildContext context) async {
    final s = AppScope.read(context);
    final result = await showDialog<String?>(
      context: context,
      builder: (_) => _ApiKeyDialog(hasKey: s.apiKey != null),
    );
    if (result != null) await s.setApiKey(result);
  }
}

/// Owns its text controller, so it is disposed only after the closing animation.
class _ApiKeyDialog extends StatefulWidget {
  final bool hasKey;
  const _ApiKeyDialog({required this.hasKey});
  @override
  State<_ApiKeyDialog> createState() => _ApiKeyDialogState();
}

class _ApiKeyDialogState extends State<_ApiKeyDialog> {
  final _ctl = TextEditingController();

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Claude API key'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Create a key at console.anthropic.com. Usage is billed to your Anthropic account.'),
              const SizedBox(height: 12),
              TextField(
                controller: _ctl,
                obscureText: true,
                autocorrect: false,
                decoration: const InputDecoration(labelText: 'sk-ant-…'),
              ),
            ],
          ),
        ),
        actions: [
          if (widget.hasKey) TextButton(onPressed: () => Navigator.pop(context, ''), child: const Text('Remove key')),
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, _ctl.text), child: const Text('Save')),
        ],
      );
}
