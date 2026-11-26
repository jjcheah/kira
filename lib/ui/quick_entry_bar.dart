import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'app_scope.dart';
import 'kira_theme.dart';

/// The text box docked at the bottom of the Record screen: type or speak an expense.
class QuickEntryBar extends StatefulWidget {
  const QuickEntryBar({super.key});
  @override
  State<QuickEntryBar> createState() => _QuickEntryBarState();
}

class _QuickEntryBarState extends State<QuickEntryBar> with WidgetsBindingObserver {
  final _ctl = TextEditingController();
  final _focus = FocusNode();
  final _speech = SpeechToText();
  bool _speechReady = false;
  bool _listening = false;
  int? _startedAt;

  static const _examples = ['nasi lemak 5', 'Grab 18 ke office tng', 'kopi 4.50, roti canai 2', 'gaji 4500'];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    FocusManager.instance.addListener(_relayout);
  }

  void _relayout() {
    if (mounted) setState(() {});
  }

  // The keyboard opening or closing.
  @override
  void didChangeMetrics() => _relayout();

  /// Typing in another box, such as a payment card being edited: step aside so the keyboard
  /// leaves room for that card's fields and its Save button.
  bool get _otherBoxTyping {
    final f = FocusManager.instance.primaryFocus;
    if (f == null || f == _focus || View.of(context).viewInsets.bottom <= 0) return false;
    return f.context?.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    FocusManager.instance.removeListener(_relayout);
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
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(const SnackBar(content: Text("Didn't catch that. Try again or type it.")));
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
    if (_otherBoxTyping) return const SizedBox.shrink(key: ValueKey('quick-entry-hidden'));
    final k = KiraColors.of(context);
    final c = Theme.of(context).colorScheme;
    // Examples help at the start; after a few records they only take space.
    final showExamples = s.expenses.length < 5;
    final pill = OutlineInputBorder(
      borderRadius: BorderRadius.circular(24),
      borderSide: BorderSide(color: k.rule, width: 1.5),
    );
    return Material(
      color: k.sheet,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: k.rule)),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (showExamples) ...[
                // One line that scrolls sideways, so the composer stays short.
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final ex in _examples)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ActionChip(
                            label: Text(ex),
                            visualDensity: VisualDensity.compact,
                            onPressed: () {
                              _startedAt = DateTime.now().millisecondsSinceEpoch;
                              _ctl.text = ex;
                              _submit();
                            },
                          ),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 6, 4, 8),
                  child: Text('Several at once? Separate with commas.', style: TextStyle(fontSize: 12, color: k.muted)),
                ),
              ],
              Row(
                children: [
                  Expanded(
                    child: Semantics(
                      label: 'What did you spend or earn?',
                      child: TextField(
                        controller: _ctl,
                        focusNode: _focus,
                        textInputAction: TextInputAction.done,
                        style: const TextStyle(fontSize: 17),
                        decoration: InputDecoration(
                          hintText: _listening ? 'Listening…' : 'nasi lemak 5',
                          isDense: true,
                          filled: true,
                          fillColor: k.sheet,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                          border: pill,
                          enabledBorder: pill,
                          focusedBorder: pill.copyWith(borderSide: BorderSide(color: c.primary, width: 2)),
                        ),
                        onChanged: (v) {
                          if (v.isNotEmpty) _startedAt ??= DateTime.now().millisecondsSinceEpoch;
                        },
                        onSubmitted: (_) => _submit(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: _listening ? 'Stop listening' : 'Speak your expense',
                    isSelected: _listening,
                    onPressed: _toggleMic,
                    icon: const Icon(Icons.mic_none),
                    selectedIcon: const Icon(Icons.mic),
                    style: IconButton.styleFrom(
                      fixedSize: const Size(48, 48),
                      backgroundColor: _listening ? c.primary : c.secondaryContainer.withValues(alpha: 0.6),
                      foregroundColor: _listening ? c.onPrimary : c.primary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: s.reading ? null : _submit,
                    style: FilledButton.styleFrom(minimumSize: const Size(64, 48)),
                    child: s.reading
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Text('Add', style: TextStyle(fontSize: 16)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
