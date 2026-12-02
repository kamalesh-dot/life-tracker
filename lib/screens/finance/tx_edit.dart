import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app_state.dart';
import '../../db/repo.dart';
import '../../services/finance.dart';
import '../../theme.dart';
import '../../util/dates.dart';
import '../../widgets/common.dart';

const paymentMethods = ['UPI', 'Cash', 'Card', 'Bank', 'Wallet'];

class TxEditScreen extends StatefulWidget {
  const TxEditScreen({super.key, this.tx, this.initialDay, this.income = false});
  final MoneyTx? tx;
  final int? initialDay;
  final bool income;

  @override
  State<TxEditScreen> createState() => _TxEditScreenState();
}

class _TxEditScreenState extends State<TxEditScreen> {
  late bool _income = widget.tx?.income ?? widget.income;
  late final TextEditingController _amount =
      TextEditingController(text: widget.tx == null ? '' : widget.tx!.amount.toStringAsFixed(widget.tx!.amount % 1 == 0 ? 0 : 2));
  late final TextEditingController _note = TextEditingController(text: widget.tx?.note ?? '');
  late int _day = widget.tx?.day ?? widget.initialDay ?? todayKey();
  late String _method = widget.tx?.method ?? 'UPI';
  int? _cat;
  List<TxCategory> _cats = [];

  @override
  void initState() {
    super.initState();
    _cat = widget.tx?.categoryId;
    db.allCategories(includeArchived: false).then((c) {
      if (mounted) setState(() => _cats = c);
    });
  }

  Future<void> _save() async {
    final amount = double.tryParse(_amount.text);
    if (amount == null || amount <= 0) {
      toast(context, 'Enter an amount');
      return;
    }
    final visible = _cats.where((c) => c.income == _income).toList();
    var cat = _cat;
    if (cat == null || !visible.any((c) => c.id == cat)) {
      if (visible.isEmpty) {
        toast(context, 'Add a category first');
        return;
      }
      cat = visible.first.id;
    }
    final c = TransactionsCompanion(
      amount: Value(amount),
      income: Value(_income),
      categoryId: Value(cat),
      day: Value(_day),
      note: Value(_note.text.trim()),
      method: Value(_method),
    );
    if (widget.tx == null) {
      await db.into(db.transactions).insert(c);
    } else {
      await (db.update(db.transactions)..where((x) => x.id.equals(widget.tx!.id))).write(c);
    }
    if (!_income) await db.checkBudget(cat, _day);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final visible = _cats.where((c) => c.income == _income).toList();
    final selected = visible.any((c) => c.id == _cat) ? _cat : (visible.isEmpty ? null : visible.first.id);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.tx == null ? 'New transaction' : 'Edit transaction'),
        actions: [
          if (widget.tx != null)
            IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                if (await confirm(context, 'Delete this transaction?')) {
                  await (db.delete(db.transactions)..where((x) => x.id.equals(widget.tx!.id))).go();
                  if (mounted) Navigator.pop(context);
                }
              },
            ),
          TextButton(onPressed: _save, child: const Text('Save')),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('Expense'), icon: Icon(Icons.arrow_upward, size: 16)),
            ButtonSegment(value: true, label: Text('Income'), icon: Icon(Icons.arrow_downward, size: 16)),
          ],
          selected: {_income},
          showSelectedIcon: false,
          onSelectionChanged: (s) => setState(() {
            _income = s.first;
            _cat = null;
          }),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _amount,
          autofocus: widget.tx == null,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
          style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: _income ? kGreen : kText),
          decoration: InputDecoration(prefixText: '${Prefs.I.currency} ', hintText: '0'),
        ),
        const FieldLabel('CATEGORY'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final c in visible)
            ChoiceChip(
              avatar: Text(c.icon),
              label: Text(c.name),
              selected: selected == c.id,
              onSelected: (_) => setState(() => _cat = c.id),
            ),
          ActionChip(
            avatar: const Icon(Icons.add, size: 16),
            label: const Text('New'),
            onPressed: () async {
              final n = await promptText(context, 'New category');
              if (n == null || n.isEmpty) return;
              final id = await db.into(db.categories).insert(CategoriesCompanion.insert(name: n, income: Value(_income)));
              _cats = await db.allCategories(includeArchived: false);
              if (mounted) setState(() => _cat = id);
            },
          ),
        ]),
        const FieldLabel('PAYMENT METHOD'),
        Wrap(spacing: 8, children: [
          for (final m in paymentMethods) ChoiceChip(label: Text(m), selected: _method == m, onSelected: (_) => setState(() => _method = m)),
        ]),
        const FieldLabel('DATE'),
        OutlinedButton.icon(
          icon: const Icon(Icons.event, size: 18),
          label: Text(relDay(_day)),
          onPressed: () async {
            final d = await pickDay(context, initial: _day);
            if (d != null) setState(() => _day = d);
          },
        ),
        const FieldLabel('NOTE'),
        TextField(controller: _note, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(hintText: 'What was it for?')),
      ]),
    );
  }
}
