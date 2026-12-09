import 'package:flutter/material.dart';

import '../parsing/ai_parser.dart';
import 'app_scope.dart';
import 'capture_log_screen.dart';
import 'keep_running_screen.dart';
import 'kira_theme.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = Theme.of(context).colorScheme;
    final k = KiraColors.of(context);

    Widget header(String text) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 8),
          child: Semantics(
            header: true,
            child: Text(text, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: k.muted)),
          ),
        );
    Widget footer(String text) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
          child: Text(text, style: TextStyle(fontSize: 13, height: 1.35, color: k.muted)),
        );
    // A small rounded tile in Kira teal for each row's symbol, as in a phone's settings.
    Widget tile(IconData icon, {Color? color}) => Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(color: color ?? c.primary, borderRadius: BorderRadius.circular(8)),
          child: Icon(icon, size: 18, color: Colors.white),
        );
    final chevron = Icon(Icons.chevron_right, color: k.chevron);

    final voice = s.prefs.getString('voiceLocale') ?? '';

    return Scaffold(
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 16, 16, 24 + MediaQuery.paddingOf(context).bottom),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 20, 4, 0),
            child: Semantics(header: true, child: Text('Settings', style: largeTitle.copyWith(color: k.ink))),
          ),
          header('Payment notifications'),
          Grouped(
            indent: 58,
            children: [
              ListTile(
                leading: tile(s.captureEnabled ? Icons.notifications_active : Icons.notifications_off),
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
                leading: tile(
                  s.captureStalled ? Icons.notifications_paused : Icons.battery_saver,
                  color: s.captureStalled ? c.error : null,
                ),
                title: const Text('Keep Kira running'),
                subtitle: Text(s.captureStalled
                    ? 'Not receiving notifications. Tap to fix.'
                    : 'Stop your phone from pausing Kira in the background'),
                trailing: chevron,
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const KeepRunningScreen())),
              ),
              ListTile(
                leading: tile(Icons.list_alt),
                title: const Text('Capture log'),
                subtitle: const Text('See what Kira read, and mute apps that are not payments'),
                trailing: chevron,
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CaptureLogScreen())),
              ),
            ],
          ),

          header('AI reading (optional)'),
          Grouped(
            indent: 58,
            children: [
              SwitchListTile(
                secondary: tile(Icons.auto_awesome),
                title: const Text('Use AI for notes Kira can\'t read'),
                subtitle: Text(s.apiKey == null
                    ? 'Needs a Claude API key'
                    : 'Only the note you typed or spoke is sent to Claude (${AiParser.model}).'),
                value: s.aiSwitch && s.apiKey != null,
                onChanged: s.apiKey == null ? null : s.setAiSwitch,
              ),
              ListTile(
                leading: tile(Icons.key),
                title: const Text('Claude API key'),
                subtitle: Text(s.apiKey == null ? 'Not set' : 'Saved on this phone, ending ${_tail(s.apiKey!)}'),
                trailing: chevron,
                onTap: () => _editKey(context),
              ),
            ],
          ),

          header('Voice input'),
          Grouped(
            indent: 58,
            children: [
              ListTile(
                leading: tile(Icons.record_voice_over),
                title: const Text('Language'),
                trailing: ConstrainedBox(
                  // At most about half the row, so the name keeps its room with large text.
                  constraints: const BoxConstraints(maxWidth: 150),
                  child: DropdownButton<String>(
                  isExpanded: true,
                  value: voice,
                  underline: const SizedBox(),
                  style: TextStyle(fontSize: 17, color: k.muted),
                  borderRadius: BorderRadius.circular(14),
                  items: const [
                    DropdownMenuItem(value: '', child: Text('Phone default', overflow: TextOverflow.ellipsis)),
                    DropdownMenuItem(value: 'en_MY', child: Text('English (Malaysia)', overflow: TextOverflow.ellipsis)),
                    DropdownMenuItem(value: 'ms_MY', child: Text('Bahasa Melayu', overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (v) => s.setVoiceLocale(v ?? ''),
                ),
                ),
              ),
            ],
          ),

          header('Appearance'),
          Grouped(
            indent: 58,
            children: [
              ListTile(
                leading: tile(Icons.contrast),
                title: const Text('Theme'),
                trailing: ConstrainedBox(
                  // At most about half the row, so the name keeps its room with large text.
                  constraints: const BoxConstraints(maxWidth: 150),
                  child: DropdownButton<ThemeMode>(
                  isExpanded: true,
                  key: const ValueKey('theme-mode'),
                  value: s.themeMode,
                  underline: const SizedBox(),
                  style: TextStyle(fontSize: 17, color: k.muted),
                  borderRadius: BorderRadius.circular(14),
                  items: const [
                    DropdownMenuItem(value: ThemeMode.system, child: Text('Phone default', overflow: TextOverflow.ellipsis)),
                    DropdownMenuItem(value: ThemeMode.light, child: Text('Light', overflow: TextOverflow.ellipsis)),
                    DropdownMenuItem(value: ThemeMode.dark, child: Text('Dark', overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (v) => s.setThemeMode(v ?? ThemeMode.system),
                ),
                ),
              ),
            ],
          ),

          header('Your data'),
          Grouped(
            children: [
              ListTile(
                title: Text('Export this month as CSV', style: TextStyle(color: c.primary)),
                onTap: () => s.exportCsv(onlyMonth: s.month),
              ),
              ListTile(
                title: Text('Export everything as CSV', style: TextStyle(color: c.primary)),
                onTap: () => s.exportCsv(),
              ),
              ListTile(
                title: Text('Forget learned categories', style: TextStyle(color: s.learned.isEmpty ? k.muted : k.cili)),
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
                              FilledButton(
                                onPressed: () => Navigator.pop(d, true),
                                style: FilledButton.styleFrom(backgroundColor: k.cili, foregroundColor: Colors.white),
                                child: const Text('Forget'),
                              ),
                            ],
                          ),
                        );
                        if (ok == true) await s.resetLearned();
                      },
              ),
            ],
          ),
          footer('${s.learned.length} word${s.learned.length == 1 ? '' : 's'} learned from your corrections'),

          header('Privacy'),
          footer(
            'Your expenses, captured notifications and learned words are stored only on this phone. '
            'Kira never asks for banking passwords. If you add a Claude API key, only the text of a '
            'quick-entry note that the built-in reader can\'t place is sent to Anthropic. '
            'Notification text is never sent.',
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
