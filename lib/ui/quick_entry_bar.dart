import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'app_scope.dart';

/// The text box at the top of the Record screen: type or speak an expense.
class QuickEntryBar extends StatefulWidget {
  const QuickEntryBar({super.key});
  @override
  State<QuickEntryBar> createState() => _QuickEntryBarState();
}

class _QuickEntryBarState extends State<QuickEntryBar> {
  final _ctl = TextEditingController();
  final _focus = FocusNode();
  final _speech = SpeechToText();
  bool _speechReady = false;
  bool _listening = false;
  int? _startedAt;

  static const _examples = [
    'nasi lemak 5',
    'Grab 18 ke office tng',
    'kopi 4.50, roti canai 2',
    'semalam petrol 50 kad',
  ];

  @override
  void dispose() {
    _ctl.dispose();
    _focus.dispose();
    _speech.cancel();
    super.dispose();
  }

  Future<void> _submit() async {
    final text = _ctl.text.trim();
    if (text.isEmpty) return;
    // Close the keyboard so the new items in "To confirm" are visible.
    _focus.unfocus();
    final s = AppScope.read(context);
    final started = _startedAt;
    _startedAt = null;
    _ctl.clear();
    final msg = await s.quickEntry(text, startedAt: started);
    if (!mounted) return;
    if (msg != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  Future<void> _toggleMic() async {
    if (_listening) {
      await _speech.stop();
      return;
    }
    _startedAt ??= DateTime.now().millisecondsSinceEpoch;
    if (!_speechReady) {
      _speechReady = await _speech.initialize(
        onStatus: (st) {
          if (!mounted) return;
          final on = st == SpeechToText.listeningStatus;
          if (on != _listening) setState(() => _listening = on);
        },
        onError: (e) {
          if (!mounted) return;
          setState(() => _listening = false);
          if (e.permanent) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text("Didn't catch that. Try again or type it.")),
            );
          }
        },
      );
      if (!_speechReady) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Voice input is not available. Allow the microphone or type instead.')),
        );
        return;
      }
    }
    if (!mounted) return;
    final locale = AppScope.read(context).prefs.getString('voiceLocale');
    setState(() => _listening = true);
    await _speech.listen(
      onResult: _onSpeech,
      listenOptions: SpeechListenOptions(
        partialResults: true,
        localeId: (locale == null || locale.isEmpty) ? null : locale,
        pauseFor: const Duration(seconds: 2),
        listenFor: const Duration(seconds: 20),
      ),
    );
  }

  void _onSpeech(SpeechRecognitionResult r) {
    _ctl.text = r.recognizedWords;
    _ctl.selection = TextSelection.collapsed(offset: _ctl.text.length);
    if (r.finalResult && r.recognizedWords.trim().isNotEmpty) _submit();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('What did you spend?', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _ctl,
                    focusNode: _focus,
                    textInputAction: TextInputAction.done,
                    style: const TextStyle(fontSize: 18),
                    decoration: InputDecoration(
                      hintText: _listening ? 'Listening…' : 'nasi lemak 5',
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                    ),
                    onChanged: (v) {
                      if (v.isNotEmpty) _startedAt ??= DateTime.now().millisecondsSinceEpoch;
                    },
                    onSubmitted: (_) => _submit(),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  tooltip: _listening ? 'Stop listening' : 'Speak your expense',
                  isSelected: _listening,
                  onPressed: _toggleMic,
                  icon: const Icon(Icons.mic_none),
                  selectedIcon: const Icon(Icons.mic),
                  style: IconButton.styleFrom(minimumSize: const Size(52, 52)),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: s.reading ? null : _submit,
                  style: FilledButton.styleFrom(minimumSize: const Size(64, 52)),
                  child: s.reading
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Text('Add'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final ex in _examples)
                  ActionChip(
                    label: Text(ex),
                    visualDensity: VisualDensity.compact,
                    onPressed: () {
                      _startedAt = DateTime.now().millisecondsSinceEpoch;
                      _ctl.text = ex;
                      _submit();
                    },
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Several at once? Separate with commas.',
              style: TextStyle(fontSize: 12, color: c.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}
