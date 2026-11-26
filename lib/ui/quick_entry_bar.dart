import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../models.dart';
import '../state/again.dart';
import '../util.dart';
import 'app_scope.dart';
import 'kira_theme.dart';

/// Lets the Record header put the quick entry bar into money-in mode ("Add money in").
class QuickEntryMode extends ChangeNotifier {
  bool _moneyIn = false;
  bool get moneyIn => _moneyIn;

  void startMoneyIn() {
    _moneyIn = true;
    notifyListeners();
  }

  void stopMoneyIn() {
    if (!_moneyIn) return;
    _moneyIn = false;
    notifyListeners();
  }
}

/// The text box docked at the bottom of the Record screen: type or speak an expense.
/// Above it, examples for a new person; after that, the three things bought most often
/// ("Again"), one tap each. In money-in mode, the kinds of money in instead.
class QuickEntryBar extends StatefulWidget {
  final QuickEntryMode? mode;
  const QuickEntryBar({super.key, this.mode});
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

  /// Money-in kinds offered by "Add money in", and the word each puts in the box.
  static const _moneyInKinds = [('Salary', 'salary '), ('Side income', 'side income '), ('Refund', 'refund ')];

  bool get _moneyIn => widget.mode?.moneyIn ?? false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    FocusManager.instance.addListener(_relayout);
    _focus.addListener(_leftBox);
    widget.mode?.addListener(_modeChanged);
  }

  @override
  void didUpdateWidget(QuickEntryBar old) {
    super.didUpdateWidget(old);
    if (old.mode != widget.mode) {
      old.mode?.removeListener(_modeChanged);
      widget.mode?.addListener(_modeChanged);
    }
  }

  /// "Add money in" was tapped: start the box with the most common kind, ready for the amount.
  void _modeChanged() {
    if (!mounted) return;
    if (_moneyIn) _fill(_moneyInKinds.first.$2);
    setState(() {});
  }

  void _fill(String text) {
    _startedAt ??= DateTime.now().millisecondsSinceEpoch;
    _ctl.text = text;
    _ctl.selection = TextSelection.collapsed(offset: text.length);
    _focus.requestFocus();
  }

  /// Leaving the box with only a kind word in it (or nothing) ends money-in mode.
  void _leftBox() {
    if (_focus.hasFocus || !_moneyIn) return;
    final words = _ctl.text.trim().toLowerCase();
    if (words.isEmpty || _moneyInKinds.any((k) => k.$2.trim() == words)) {
      _ctl.clear();
      _startedAt = null;
      widget.mode?.stopMoneyIn();
    }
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
    widget.mode?.removeListener(_modeChanged);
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
    widget.mode?.stopMoneyIn();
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
    // Examples help at the start; after a few records, what is bought most often is more use.
    final showExamples = !_moneyIn && s.expenses.length < 5;
    final again = _moneyIn || showExamples ? const <Expense>[] : againChoices(s.expenses, DateTime.now());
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
              if (_moneyIn)
                _ChipLine(
                  key: const ValueKey('money-in-kinds'),
                  label: 'Money in',
                  labelColor: k.moneyIn,
                  chips: [
                    for (final (name, word) in _moneyInKinds)
                      _LineChip(
                        selected: _ctl.text.toLowerCase().startsWith(word),
                        selectedFill: k.tileIn,
                        selectedEdge: k.moneyIn,
                        onTap: () => setState(() => _fill(word)),
                        children: [Text(name)],
                      ),
                  ],
                )
              else if (again.isNotEmpty)
                _ChipLine(
                  key: const ValueKey('again'),
                  label: 'Again',
                  labelColor: k.muted,
                  chips: [
                    for (final e in again)
                      _LineChip(
                        tooltip: 'Add ${e.item}, ${money(e.amount)}, to confirm',
                        onTap: () => s.again(e),
                        children: [
                          Text(e.item),
                          const SizedBox(width: 6),
                          Text(plainMoney(money(e.amount)), style: amountStyle(15, color: k.ink)),
                        ],
                      ),
                  ],
                ),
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
              if (_moneyIn)
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                  child: Text.rich(
                    TextSpan(children: [
                      const TextSpan(text: 'Now the amount, like '),
                      TextSpan(text: 'salary 4600', style: TextStyle(fontWeight: FontWeight.w600, color: k.ink)),
                    ]),
                    style: TextStyle(fontSize: 13, color: k.muted),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A short label and a line of chips that scrolls sideways, above the quick entry box.
class _ChipLine extends StatelessWidget {
  final String label;
  final Color labelColor;
  final List<Widget> chips;
  const _ChipLine({super.key, required this.label, required this.labelColor, required this.chips});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 10, 0),
              child: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: labelColor)),
            ),
            for (final c in chips) Padding(padding: const EdgeInsets.only(right: 6), child: c),
          ],
        ),
      ),
    );
  }
}

/// A pill to tap in a [_ChipLine], 40 high so it is easy to hit.
class _LineChip extends StatelessWidget {
  final List<Widget> children;
  final VoidCallback onTap;
  final bool selected;
  final Color? selectedFill, selectedEdge;
  final String? tooltip;
  const _LineChip({
    required this.children,
    required this.onTap,
    this.selected = false,
    this.selectedFill,
    this.selectedEdge,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    final k = KiraColors.of(context);
    final chip = Material(
      color: selected ? selectedFill : k.tile,
      shape: StadiumBorder(side: BorderSide(color: selected ? selectedEdge ?? k.ink : k.rule)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 40),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: DefaultTextStyle.merge(
              style: TextStyle(fontSize: 14, color: k.ink, fontWeight: selected ? FontWeight.w600 : FontWeight.w400),
              child: Row(mainAxisSize: MainAxisSize.min, children: children),
            ),
          ),
        ),
      ),
    );
    return Semantics(
      button: true,
      selected: selected,
      child: tooltip == null ? chip : Tooltip(message: tooltip!, child: chip),
    );
  }
}
