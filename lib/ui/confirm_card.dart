import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../state/app_state.dart';
import '../util.dart';
import 'app_scope.dart';
import 'kira_theme.dart';
import 'motion.dart';

/// One item in the confirm inbox: everything pre-filled, one tap to save.
/// Short by default; tap it to open the full form. Opens as the form when there is no amount.
class ConfirmCard extends StatefulWidget {
  final PendingItem item;
  const ConfirmCard({super.key, required this.item});
  @override
  State<ConfirmCard> createState() => _ConfirmCardState();
}

class _ConfirmCardState extends State<ConfirmCard> {
  late final TextEditingController _amount;
  late final TextEditingController _item;
  bool _showRaw = false;
  bool _busy = false;
  late bool _editing;

  PendingItem get p => widget.item;

  @override
  void initState() {
    super.initState();
    _amount = TextEditingController(text: p.amount?.toStringAsFixed(2) ?? '');
    _item = TextEditingController(text: p.item);
    _editing = p.amount == null;
  }

  @override
  void dispose() {
    _amount.dispose();
    _item.dispose();
    super.dispose();
  }

  void _changed() => AppScope.read(context).persistPending(p);

  bool get _isIn => p.direction == Direction.moneyIn;

  void _setDirection(Direction d) {
    if (d == p.direction) return;
    final guess = AppScope.read(context).parser.guessCategory('${p.item} ${p.raw ?? ''}', direction: d);
    setState(() => p.switchDirection(d, guess));
    _changed();
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() => _busy = true);
    final s = AppScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    final err = await s.confirm(p);
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) {
      messenger.showSnackBar(SnackBar(content: Text(err)));
      return;
    }
    HapticFeedback.lightImpact();
    final t = entrySeconds(p);
    final secs = t != null && t > 0 ? ' in ${t.toStringAsFixed(1)} s' : '';
    messenger.showSnackBar(SnackBar(
      content: Text('Saved ${_isIn ? '+ ' : ''}${money(p.amount!)}$secs'),
      duration: const Duration(seconds: 2),
    ));
  }

  Future<void> _discard() => AppScope.read(context).discard(p);

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: parseIso(p.date),
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked != null) {
      setState(() => p.date = isoDay(picked));
      _changed();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final k = KiraColors.of(context);
    final flagged = p.flag != Flag.none;

    final source = switch (p.source) {
      Source.notification => 'From ${p.app ?? 'a'} notification',
      Source.ai => 'Read by AI',
      Source.quick => 'Read instantly',
    };

    // A check-this note, in kunyit: why this one is not counted unless saved.
    final note = !flagged
        ? null
        : Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(color: k.note, borderRadius: BorderRadius.circular(14)),
            child: Text(
              switch (p.flag) {
                Flag.transfer when _isIn =>
                  'Looks like money moved from your own account. It is not income, so it is not counted unless you save it.',
                Flag.transfer =>
                  'Looks like a top-up or a transfer to your own account. It is not spending, so it is not counted unless you save it.',
                _ => 'The same amount was recorded a few minutes ago. This may be the same payment notified twice.',
              },
              style: TextStyle(fontSize: 14, height: 1.4, color: k.onNote),
            ),
          );

    // On a flagged slip, the likely answer (not counting it) is the filled button.
    final notCounted = switch (p.flag) {
      Flag.transfer => _isIn ? 'Not income' : 'Not spending',
      Flag.duplicate => 'Skip duplicate',
      Flag.none => 'Discard',
    };
    final quiet = TextButton.styleFrom(foregroundColor: k.muted, textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500));
    final buttons = Wrap(
      alignment: WrapAlignment.end,
      spacing: 8,
      runSpacing: 8,
      children: flagged
          ? [
              TextButton(onPressed: _busy ? null : _save, style: quiet, child: const Text('Save anyway')),
              FilledButton(onPressed: _busy ? null : _discard, child: Text(notCounted)),
            ]
          : [
              TextButton(onPressed: _busy ? null : _discard, style: quiet, child: Text(notCounted)),
              FilledButton(
                onPressed: _busy ? null : _save,
                style: FilledButton.styleFrom(minimumSize: const Size(104, 44), textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                child: const Text('Save'),
              ),
            ],
    );

    return Container(
      decoration: BoxDecoration(
        color: k.sheet,
        borderRadius: BorderRadius.circular(26),
        border: _editing ? Border.all(color: c.primary, width: 1.5) : null,
      ),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
      child: _body(c, t, source, note, buttons, k),
    );
  }

  /// Where it came from: "From Touch 'n Go, 9:41 am", or the day for a typed entry.
  String _origin() {
    if (p.source == Source.notification && p.app != null) {
      final at = DateTime.fromMillisecondsSinceEpoch(p.capturedAt);
      final time = DateFormat('h:mm a').format(at).toLowerCase();
      return p.date == isoDay(DateTime.now()) ? 'From ${p.app}, $time' : 'From ${p.app}, ${dayTitle(p.date)}';
    }
    return dayTitle(p.date);
  }

  /// The slip: what and how much, the category and payment as tags, where it came from,
  /// the note, the buttons. Tap the top to edit.
  /// The short card or the form. Opening and closing the form, the card grows or shrinks
  /// smoothly as the content fades across; with Remove animations on, it simply swaps (an
  /// AnimatedSize with no duration trips over itself in layout).
  Widget _body(ColorScheme c, TextTheme t, String source, Widget? note, Widget buttons, KiraColors k) {
    final body = _editing
        ? KeyedSubtree(key: const ValueKey('form'), child: _form(c, t, source, note, buttons))
        : KeyedSubtree(key: const ValueKey('short'), child: _short(k, note, buttons));
    final grow = Motion.of(context, Motion.medium);
    if (grow == Duration.zero) return body;
    return AnimatedSize(
      duration: grow,
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: Motion.quick,
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.topCenter,
          children: [...previous.map((w) => Positioned(left: 0, right: 0, top: 0, child: w)), ?current],
        ),
        child: body,
      ),
    );
  }

  Widget _short(KiraColors k, Widget? note, Widget buttons) {
    final cat = categoryOf(p.category);
    final amount = p.amount == null
        ? Text('No amount', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: k.cili))
        : Text(
            '${_isIn ? '+ ' : ''}${money(p.amount!)}',
            maxLines: 1,
            style: amountStyle(22, color: _isIn ? k.moneyIn : k.ink),
          );
    Widget tag(String label, {IconData? icon}) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(color: k.tile, borderRadius: BorderRadius.circular(8)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[Icon(icon, size: 14, color: k.tileIcon), const SizedBox(width: 5)],
              Flexible(child: Text(label, style: TextStyle(fontSize: 13, color: k.ink))),
            ],
          ),
        );
    final fromNotification = p.source == Source.notification;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          hint: 'Edit',
          child: InkWell(
            onTap: () => setState(() => _editing = true),
            borderRadius: BorderRadius.circular(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LayoutBuilder(builder: (context, box) => Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(p.item, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: k.ink)),
                      ),
                    ),
                    const SizedBox(width: 12),
                    // At most about half the slip, so the name always shows.
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: box.maxWidth * 0.55),
                      child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: amount),
                    ),
                  ],
                )),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    tag(cat.label, icon: cat.icon),
                    tag(paymentLabel(p.payment)),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (fromNotification) ...[
                          Icon(Icons.bolt, size: 14, color: k.muted),
                          const SizedBox(width: 3),
                        ],
                        Flexible(child: Text(_origin(), style: TextStyle(fontSize: 13, color: k.muted))),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (note != null) ...[const SizedBox(height: 10), note],
        const SizedBox(height: 6),
        buttons,
      ],
    );
  }

  /// The full form: every field can be changed.
  Widget _form(ColorScheme c, TextTheme t, String source, Widget? note, Widget buttons) {
    return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (note != null) ...[note, const SizedBox(height: 10)],
          Align(
            alignment: Alignment.centerLeft,
            child: SegmentedButton<Direction>(
              segments: const [
                ButtonSegment(value: Direction.moneyOut, label: Text('Out'), icon: Icon(Icons.remove, size: 16)),
                ButtonSegment(value: Direction.moneyIn, label: Text('In'), icon: Icon(Icons.add, size: 16)),
              ],
              selected: {p.direction},
              showSelectedIcon: false,
              style: const ButtonStyle(visualDensity: VisualDensity.compact),
              onSelectionChanged: (s) => _setDirection(s.first),
            ),
          ),
          const SizedBox(height: 8),
          LayoutBuilder(builder: (context, box) {
            final amount = TextField(
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 16,
                color: _isIn ? KiraColors.of(context).moneyIn : null,
              ),
              decoration: InputDecoration(
                // No "+" here: it would push large amounts out of the box. Green says "in".
                prefixText: 'RM ',
                prefixStyle: _isIn ? TextStyle(color: KiraColors.of(context).moneyIn) : null,
                hintText: '0.00',
                labelText: 'Amount',
              ),
              autofocus: p.amount == null,
              onChanged: (v) {
                final n = double.tryParse(v.replaceAll(',', '.'));
                p.amount = n != null && n > 0 ? n : null;
                _changed();
              },
              onSubmitted: (_) => _save(),
            );
            final what = TextField(
              controller: _item,
              decoration: const InputDecoration(labelText: 'What'),
              onChanged: (v) {
                p.item = v;
                _changed();
              },
              onSubmitted: (_) => _save(),
            );
            // The amount box grows with the text size; when it would take half the card,
            // it gets its own row so amounts are never cut off.
            // Measured at the amount's 16 px: Android scales large sizes less than small ones.
            final amountWidth = 128 * MediaQuery.textScalerOf(context).scale(16) / 16;
            if (amountWidth > box.maxWidth / 2) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [amount, const SizedBox(height: 8), what],
              );
            }
            return Row(
              children: [
                SizedBox(width: amountWidth, child: amount),
                const SizedBox(width: 8),
                Expanded(child: what),
              ],
            );
          }),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  // Rebuilt when the direction flips, so the list and value always match.
                  key: ValueKey(p.direction),
                  initialValue: p.category,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: [
                    for (final cat in categoriesFor(p.direction))
                      DropdownMenuItem(value: cat.key, child: Text(cat.label, overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (v) {
                    if (v == null) return;
                    setState(() => p.category = v);
                    _changed();
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: p.payment,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: _isIn ? 'Received in' : 'Paid with'),
                  items: [
                    for (final pm in paymentMethods)
                      DropdownMenuItem(value: pm.key, child: Text(pm.label, overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (v) {
                    if (v == null) return;
                    setState(() => p.payment = v);
                    _changed();
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          // Wrap, not Row: moves to a second line on narrow phones or large text.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton.icon(
                onPressed: _pickDate,
                icon: const Icon(Icons.event, size: 18),
                label: Text(dayTitle(p.date)),
              ),
              if (p.raw != null)
                TextButton(
                  onPressed: () => setState(() => _showRaw = !_showRaw),
                  child: Text(_showRaw ? 'Hide notification' : 'Show notification'),
                )
              else
                Text(source, style: t.labelSmall?.copyWith(color: c.onSurfaceVariant)),
            ],
          ),
          if (_showRaw && p.raw != null)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: c.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text('$source\n\n${p.raw}', style: t.bodySmall),
            ),
          buttons,
          Center(
            child: TextButton.icon(
              onPressed: () {
                FocusScope.of(context).unfocus();
                setState(() => _editing = false);
              },
              icon: const Icon(Icons.expand_less, size: 18),
              label: const Text('Done editing'),
            ),
          ),
        ],
    );
  }
}
