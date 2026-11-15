import 'package:flutter/material.dart';

import '../models.dart';
import '../state/app_state.dart';
import '../util.dart';
import 'app_scope.dart';

/// One item in the confirm inbox: everything pre-filled, one tap to save.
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

  PendingItem get p => widget.item;

  @override
  void initState() {
    super.initState();
    _amount = TextEditingController(text: p.amount?.toStringAsFixed(2) ?? '');
    _item = TextEditingController(text: p.item);
  }

  @override
  void dispose() {
    _amount.dispose();
    _item.dispose();
    super.dispose();
  }

  void _changed() => AppScope.read(context).persistPending(p);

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
    final t = entrySeconds(p);
    final secs = t != null && t > 0 ? ' · ${t.toStringAsFixed(1)} s' : '';
    messenger.showSnackBar(SnackBar(
      content: Text('Saved ${money(p.amount!)}$secs'),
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
    final flagged = p.flag != Flag.none;
    final border = flagged ? c.tertiary : c.primary;

    final source = switch (p.source) {
      Source.notification => 'From ${p.app ?? 'a'} notification',
      Source.ai => 'Read by AI',
      Source.quick => 'Read instantly',
    };

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border, width: 1.5),
      ),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (flagged) ...[
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: c.tertiaryContainer,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(p.flag == Flag.transfer ? Icons.swap_horiz : Icons.copy_all,
                      size: 18, color: c.onTertiaryContainer),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      p.flag == Flag.transfer
                          ? 'Looks like a top-up or a transfer to your own account. It is not spending, so it is not counted unless you save it.'
                          : 'The same amount was recorded a few minutes ago. This may be the same payment notified twice.',
                      style: t.bodySmall?.copyWith(color: c.onTertiaryContainer),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
          Row(
            children: [
              SizedBox(
                width: 128,
                child: TextField(
                  controller: _amount,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
                  decoration: const InputDecoration(prefixText: 'RM ', hintText: '0.00', labelText: 'Amount'),
                  autofocus: p.amount == null,
                  onChanged: (v) {
                    final n = double.tryParse(v.replaceAll(',', '.'));
                    p.amount = n != null && n > 0 ? n : null;
                    _changed();
                  },
                  onSubmitted: (_) => _save(),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _item,
                  decoration: const InputDecoration(labelText: 'What'),
                  onChanged: (v) {
                    p.item = v;
                    _changed();
                  },
                  onSubmitted: (_) => _save(),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: p.category,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: [
                    for (final cat in categories)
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
                  decoration: const InputDecoration(labelText: 'Paid with'),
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
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: _busy ? null : _discard,
                child: Text(switch (p.flag) {
                  Flag.transfer => 'Not spending',
                  Flag.duplicate => 'Skip duplicate',
                  Flag.none => 'Discard',
                }),
              ),
              FilledButton(
                onPressed: _busy ? null : _save,
                child: Text(flagged ? 'Save anyway' : 'Save'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
