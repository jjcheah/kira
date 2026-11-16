import 'package:flutter/material.dart';

import '../models.dart';
import '../util.dart';
import 'app_scope.dart';

/// Bottom sheet to edit a saved expense, or add one with every field by hand.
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
      ));
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.existing;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(e == null ? 'Add expense' : 'Edit expense', style: Theme.of(context).textTheme.titleLarge),
          if (e?.source == Source.notification && e?.app != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('Captured from ${e!.app}', style: Theme.of(context).textTheme.bodySmall),
            ),
          const SizedBox(height: 16),
          TextField(
            controller: _amount,
            autofocus: e == null,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(prefixText: 'RM ', labelText: 'Amount', errorText: _error),
          ),
          const SizedBox(height: 12),
          TextField(controller: _item, decoration: const InputDecoration(labelText: 'What')),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _category,
            decoration: const InputDecoration(labelText: 'Category'),
            items: [for (final c in spendingCategories) DropdownMenuItem(value: c.key, child: Text(c.label))],
            onChanged: (v) => setState(() => _category = v ?? _category),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _payment,
            decoration: const InputDecoration(labelText: 'Paid with'),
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
              FilledButton(onPressed: _save, child: const Text('Save')),
            ],
          ),
        ],
      ),
    );
  }
}
