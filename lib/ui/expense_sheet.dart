import 'package:flutter/material.dart';

import '../models.dart';
import '../util.dart';
import 'app_scope.dart';
import 'kira_theme.dart';

/// Bottom sheet to edit a saved record, or add one with every field by hand.
Future<void> showExpenseSheet(BuildContext context, {Expense? existing}) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ExpenseSheet(existing: existing),
    );

class _ExpenseSheet extends StatefulWidget {
  final Expense? existing;
  const _ExpenseSheet({this.existing});
  @override
  State<_ExpenseSheet> createState() => _ExpenseSheetState();
}

class _ExpenseSheetState extends State<_ExpenseSheet> {
  late final TextEditingController _amount;
  late final TextEditingController _item;
  late Direction _direction;
  late String _category;
  late String _payment;
  late String _date;
  String? _error;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _amount = TextEditingController(text: e?.amount.toStringAsFixed(2) ?? '');
    _item = TextEditingController(text: e?.item ?? '');
    _direction = e?.direction ?? Direction.moneyOut;
    _category = e?.category ?? 'food';
    _payment = e?.payment ?? 'cash';
    _date = e?.date ?? isoDay(DateTime.now());
  }

  @override
  void dispose() {
    _amount.dispose();
    _item.dispose();
    super.dispose();
  }

  /// Flips In/Out; the type becomes the saved one if it fits, else the guess, else Other.
  void _setDirection(Direction d) {
    if (d == _direction) return;
    final saved = widget.existing?.category;
    final guess = AppScope.read(context).parser.guessCategory(_item.text, direction: d);
    setState(() {
      _direction = d;
      _category = saved != null && directionOfCategory(saved) == d
          ? saved
          : directionOfCategory(guess) == d
              ? guess
              : otherFor(d);
    });
  }

  Future<void> _save() async {
    final amount = double.tryParse(_amount.text.replaceAll(',', '.'));
    if (amount == null || amount <= 0) {
      setState(() => _error = 'Enter an amount above RM 0.');
      return;
    }
    final s = AppScope.read(context);
    final item = _item.text.trim().isEmpty ? categoryOf(_category).label : _item.text.trim();
    final e = widget.existing;
    if (e != null) {
      await s.updateExpense(e.copyWith(
        amount: (amount * 100).round() / 100,
        item: item,
        category: _category,
        payment: _payment,
        date: _date,
        direction: _direction,
      ));
    } else {
      await s.restoreExpense(Expense(
        id: newId(),
        amount: (amount * 100).round() / 100,
        item: item,
        category: _category,
        payment: _payment,
        date: _date,
        createdAt: DateTime.now().millisecondsSinceEpoch,
        direction: _direction,
      ));
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.existing;
    final isIn = _direction == Direction.moneyIn;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            e == null ? 'Add record' : 'Edit record',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
          ),
          if (e?.source == Source.notification && e?.app != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Captured from ${e!.app}',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 15, color: KiraColors.of(context).muted),
              ),
            ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<Direction>(
              segments: const [
                ButtonSegment(value: Direction.moneyOut, label: Text('Out'), icon: Icon(Icons.remove, size: 16)),
                ButtonSegment(value: Direction.moneyIn, label: Text('In'), icon: Icon(Icons.add, size: 16)),
              ],
              selected: {_direction},
              showSelectedIcon: false,
              onSelectionChanged: (s) => _setDirection(s.first),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _amount,
            autofocus: e == null,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: amountStyle(28, color: isIn ? KiraColors.of(context).moneyIn : KiraColors.of(context).ink),
            decoration: InputDecoration(prefixText: isIn ? '+ RM ' : 'RM ', labelText: 'Amount', errorText: _error),
          ),
          const SizedBox(height: 12),
          TextField(controller: _item, decoration: const InputDecoration(labelText: 'What')),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            // Rebuilt when the direction flips, so the list and value always match.
            key: ValueKey(_direction),
            initialValue: _category,
            // Expanded: long names like "Insurance / takaful" otherwise overflow on narrow phones.
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Category'),
            items: [for (final c in categoriesFor(_direction)) DropdownMenuItem(value: c.key, child: Text(c.label))],
            onChanged: (v) => setState(() => _category = v ?? _category),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _payment,
            isExpanded: true,
            decoration: InputDecoration(labelText: isIn ? 'Received in' : 'Paid with'),
            items: [for (final p in paymentMethods) DropdownMenuItem(value: p.key, child: Text(p.label))],
            onChanged: (v) => setState(() => _payment = v ?? _payment),
          ),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.event, size: 18),
              label: Text(dayTitle(_date)),
              onPressed: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: parseIso(_date),
                  firstDate: DateTime(2020),
                  lastDate: DateTime.now().add(const Duration(days: 1)),
                );
                if (picked != null) setState(() => _date = isoDay(picked));
              },
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              if (e != null)
                TextButton.icon(
                  onPressed: () async {
                    await AppScope.read(context).deleteExpense(e);
                    if (context.mounted) Navigator.pop(context);
                  },
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Delete'),
                  style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
                ),
              const Spacer(),
              FilledButton(
                onPressed: _save,
                style: FilledButton.styleFrom(minimumSize: const Size(120, 48)),
                child: const Text('Save'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
