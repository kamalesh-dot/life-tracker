import 'package:drift/drift.dart' show Value;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../db/repo.dart';
import '../../services/csv_export.dart';
import '../../services/finance.dart';
import '../../theme.dart';
import '../../util/dates.dart';
import '../../widgets/common.dart';
import 'tx_edit.dart';

class _FinData {
  _FinData(this.txs, this.cats, this.cur, this.prev, this.trend);
  final List<MoneyTx> txs;
  final Map<int, TxCategory> cats;
  final MonthFin cur;
  final MonthFin prev;
  final List<(int, MonthFin)> trend; // last 6 months, oldest first
}

class FinanceScreen extends StatefulWidget {
  const FinanceScreen({super.key});

  @override
  State<FinanceScreen> createState() => _FinanceScreenState();
}

class _FinanceScreenState extends State<FinanceScreen> {
  int _month = currentMonthKey();

  Future<_FinData> _load() async {
    final cats = {for (final c in await db.allCategories()) c.id: c};
    final txs = await db.txForMonth(_month);
    final trend = <(int, MonthFin)>[];
    for (var i = 5; i >= 0; i--) {
      final m = addMonths(_month, -i);
      trend.add((m, i == 0 ? summarize(txs) : await db.monthFin(m)));
    }
    return _FinData(txs, cats, summarize(txs), await db.monthFin(addMonths(_month, -1)), trend);
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Finance'),
          actions: [
            MonthSwitcher(month: _month, onChanged: (m) => setState(() => _month = m)),
            PopupMenuButton<String>(
              onSelected: (v) {
                if (v == 'month') exportTransactionsCsv(month: _month);
                if (v == 'all') exportTransactionsCsv();
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'month', child: Text('Export this month (CSV)')),
                PopupMenuItem(value: 'all', child: Text('Export everything (CSV)')),
              ],
            ),
          ],
          bottom: const TabBar(
            indicatorColor: kOrange,
            labelColor: kOrange,
            unselectedLabelColor: kMuted,
            tabs: [Tab(text: 'Transactions'), Tab(text: 'Reports'), Tab(text: 'Budgets')],
          ),
        ),
        floatingActionButton: FloatingActionButton(
          onPressed: () => go(context, TxEditScreen(initialDay: _month == currentMonthKey() ? todayKey() : monthFirstDay(_month))),
          child: const Icon(Icons.add),
        ),
        body: Live<_FinData>(
          deps: _month,
          load: _load,
          builder: (context, d) => TabBarView(children: [
            _TxTab(d, _month),
            _ReportsTab(d, _month),
            _BudgetsTab(d),
          ]),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------ transactions --

class _TxTab extends StatelessWidget {
  const _TxTab(this.d, this.month);
  final _FinData d;
  final int month;

  @override
  Widget build(BuildContext context) {
    final byDay = <int, List<MoneyTx>>{};
    for (final t in d.txs) {
      byDay.putIfAbsent(t.day, () => []).add(t);
    }
    final days = byDay.keys.toList()..sort((a, b) => b.compareTo(a));
    return ListView(padding: const EdgeInsets.fromLTRB(14, 6, 14, 100), children: [
      Row(children: [
        Expanded(child: StatTile(label: 'Income', value: money(d.cur.income), color: kGreen)),
        const SizedBox(width: 8),
        Expanded(child: StatTile(label: 'Spent', value: money(d.cur.expense))),
        const SizedBox(width: 8),
        Expanded(child: StatTile(label: 'Balance', value: money(d.cur.net), color: d.cur.net >= 0 ? kGreen : kRed)),
      ]),
      if (d.txs.isEmpty) const EmptyState('No transactions this month. Tap + to add one.', icon: '💸'),
      for (final day in days) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
          child: Row(children: [
            Text(relDay(day), style: const TextStyle(color: kMuted, fontWeight: FontWeight.w600, fontSize: 12)),
            const Spacer(),
            Text(money(byDay[day]!.where((t) => !t.income).fold<double>(0, (a, t) => a + t.amount)), style: const TextStyle(color: kMuted, fontSize: 12)),
          ]),
        ),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Column(children: [
            for (final t in byDay[day]!)
              ListTile(
                dense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                leading: CircleAvatar(
                  backgroundColor: Color(d.cats[t.categoryId]?.color ?? 0xFF9E9E9E).withOpacity(0.2),
                  child: Text(d.cats[t.categoryId]?.icon ?? '📦'),
                ),
                title: Text(t.note.isEmpty ? (d.cats[t.categoryId]?.name ?? 'Other') : t.note),
                subtitle: Text('${d.cats[t.categoryId]?.name ?? ''} · ${t.method}'),
                trailing: Text(money(t.income ? t.amount : -t.amount, sign: true),
                    style: TextStyle(fontWeight: FontWeight.w700, color: t.income ? kGreen : kText)),
                onTap: () => go(context, TxEditScreen(tx: t)),
              ),
          ]),
        ),
      ],
    ]);
  }
}

// ----------------------------------------------------------------- reports --

class _ReportsTab extends StatelessWidget {
  const _ReportsTab(this.d, this.month);
  final _FinData d;
  final int month;

  @override
  Widget build(BuildContext context) {
    final split = d.cur.byCategory.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final insights = financeInsights(d.cur, d.prev, d.cats);
    final top = d.txs.where((t) => !t.income).toList()..sort((a, b) => b.amount.compareTo(a.amount));
    final maxTrend = d.trend.fold<double>(1, (a, e) => [a, e.$2.expense, e.$2.income].reduce((x, y) => x > y ? x : y));
    return ListView(padding: const EdgeInsets.fromLTRB(14, 6, 14, 100), children: [
      Row(children: [
        Expanded(child: StatTile(label: 'Savings rate', value: d.cur.income == 0 ? '–' : '${d.cur.savingsRate.round()}%', color: d.cur.savingsRate >= 20 ? kGreen : kText)),
        const SizedBox(width: 8),
        Expanded(child: StatTile(label: 'Avg / day', value: money(d.cur.expense / (month == currentMonthKey() ? DateTime.now().day : daysInMonth(month))))),
      ]),
      const SectionHeader('Smart insights', icon: '💡'),
      AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final s in insights) Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Text(s)),
        ]),
      ),
      const SectionHeader('Spending by category', icon: '🥧'),
      AppCard(
        child: split.isEmpty
            ? const Text('No expenses yet.', style: TextStyle(color: kMuted))
            : Column(children: [
                SizedBox(
                  height: 190,
                  child: PieChart(PieChartData(
                    sectionsSpace: 2,
                    centerSpaceRadius: 46,
                    sections: [
                      for (final e in split)
                        PieChartSectionData(
                          value: e.value,
                          color: Color(d.cats[e.key]?.color ?? 0xFF9E9E9E),
                          radius: 38,
                          title: e.value / d.cur.expense >= 0.08 ? '${(e.value / d.cur.expense * 100).round()}%' : '',
                          titleStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.black),
                        ),
                    ],
                  )),
                ),
                const SizedBox(height: 8),
                for (final e in split)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(children: [
                      Container(width: 10, height: 10, decoration: BoxDecoration(color: Color(d.cats[e.key]?.color ?? 0xFF9E9E9E), shape: BoxShape.circle)),
                      const SizedBox(width: 8),
                      Expanded(child: Text('${d.cats[e.key]?.icon ?? ''} ${d.cats[e.key]?.name ?? 'Other'}')),
                      Text(money(e.value), style: const TextStyle(fontWeight: FontWeight.w600)),
                    ]),
                  ),
              ]),
      ),
      const SectionHeader('Monthly trend', icon: '📊'),
      AppCard(
        child: Column(children: [
          SizedBox(
            height: 180,
            child: BarChart(BarChartData(
              maxY: maxTrend * 1.15,
              gridData: const FlGridData(show: true, drawVerticalLine: false),
              borderData: FlBorderData(show: false),
              barTouchData: BarTouchData(enabled: false),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    getTitlesWidget: (v, m) => Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(fmtMonth(d.trend[v.toInt()].$1, 'MMM'), style: const TextStyle(color: kMuted, fontSize: 11)),
                    ),
                  ),
                ),
              ),
              barGroups: [
                for (var i = 0; i < d.trend.length; i++)
                  BarChartGroupData(x: i, barsSpace: 3, barRods: [
                    BarChartRodData(toY: d.trend[i].$2.income, color: kGreen, width: 9, borderRadius: BorderRadius.circular(3)),
                    BarChartRodData(toY: d.trend[i].$2.expense, color: kOrange, width: 9, borderRadius: BorderRadius.circular(3)),
                  ]),
              ],
            )),
          ),
          const SizedBox(height: 8),
          const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.circle, size: 10, color: kGreen),
            SizedBox(width: 4),
            Text('Income', style: TextStyle(color: kMuted, fontSize: 12)),
            SizedBox(width: 16),
            Icon(Icons.circle, size: 10, color: kOrange),
            SizedBox(width: 4),
            Text('Spent', style: TextStyle(color: kMuted, fontSize: 12)),
          ]),
        ]),
      ),
      const SectionHeader('This month vs last month', icon: '⚖️'),
      AppCard(
        child: Column(children: [
          _cmp('Spent', d.cur.expense, d.prev.expense, upIsBad: true),
          _cmp('Income', d.cur.income, d.prev.income, upIsBad: false),
          _cmp('Saved', d.cur.net, d.prev.net, upIsBad: false),
        ]),
      ),
      const SectionHeader('Top spending', icon: '🔝'),
      AppCard(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: top.isEmpty
            ? const Padding(padding: EdgeInsets.all(8), child: Text('Nothing yet.', style: TextStyle(color: kMuted)))
            : Column(children: [
                for (final t in top.take(5))
                  ListTile(
                    dense: true,
                    leading: Text(d.cats[t.categoryId]?.icon ?? '📦', style: const TextStyle(fontSize: 20)),
                    title: Text(t.note.isEmpty ? (d.cats[t.categoryId]?.name ?? '') : t.note),
                    subtitle: Text(fmtDay(t.day)),
                    trailing: Text(money(t.amount), style: const TextStyle(fontWeight: FontWeight.w700)),
                    onTap: () => go(context, TxEditScreen(tx: t)),
                  ),
              ]),
      ),
    ]);
  }

  Widget _cmp(String label, double cur, double prev, {required bool upIsBad}) {
    final diff = cur - prev;
    final good = diff == 0 ? null : (diff > 0) != upIsBad;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        Expanded(child: Text(label)),
        Text(money(prev), style: const TextStyle(color: kMuted)),
        const Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: Icon(Icons.arrow_forward, size: 14, color: kMuted)),
        Text(money(cur), style: const TextStyle(fontWeight: FontWeight.w700)),
        SizedBox(
          width: 70,
          child: Text(
            prev == 0 ? '' : '${diff >= 0 ? '+' : ''}${(diff / prev.abs() * 100).round()}%',
            textAlign: TextAlign.right,
            style: TextStyle(color: good == null ? kMuted : (good ? kGreen : kRed), fontWeight: FontWeight.w600),
          ),
        ),
      ]),
    );
  }
}

// ----------------------------------------------------------------- budgets --

class _BudgetsTab extends StatelessWidget {
  const _BudgetsTab(this.d);
  final _FinData d;

  @override
  Widget build(BuildContext context) {
    final expenseCats = d.cats.values.where((c) => !c.income && !c.archived).toList();
    final incomeCats = d.cats.values.where((c) => c.income && !c.archived).toList();
    final totalBudget = expenseCats.fold<double>(0, (a, c) => a + c.budget);
    return ListView(padding: const EdgeInsets.fromLTRB(14, 6, 14, 100), children: [
      if (totalBudget > 0)
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Total budget ${money(totalBudget)}', style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Bar(d.cur.expense / totalBudget, color: d.cur.expense > totalBudget ? kRed : kOrange, height: 8),
            const SizedBox(height: 6),
            Text(
              d.cur.expense > totalBudget ? 'Over by ${money(d.cur.expense - totalBudget)}' : '${money(totalBudget - d.cur.expense)} left',
              style: TextStyle(color: d.cur.expense > totalBudget ? kRed : kMuted, fontSize: 12),
            ),
          ]),
        ),
      SectionHeader('Expense categories',
          trailing: TextButton.icon(
              onPressed: () => _editCategory(context, null, income: false), icon: const Icon(Icons.add), label: const Text('Add'))),
      for (final c in expenseCats)
        Builder(builder: (_) {
          final spent = d.cur.byCategory[c.id] ?? 0;
          final over = c.budget > 0 && spent > c.budget;
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: AppCard(
              onTap: () => _editCategory(context, c, income: false),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Text(c.icon, style: const TextStyle(fontSize: 20)),
                  const SizedBox(width: 10),
                  Expanded(child: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w600))),
                  Text(c.budget > 0 ? '${money(spent)} / ${money(c.budget)}' : '${money(spent)} · no budget',
                      style: TextStyle(color: over ? kRed : kMuted, fontSize: 12, fontWeight: over ? FontWeight.w700 : FontWeight.w400)),
                ]),
                if (c.budget > 0) ...[
                  const SizedBox(height: 8),
                  Bar(spent / c.budget, color: over ? kRed : (spent / c.budget > 0.8 ? kYellow : Color(c.color))),
                ],
              ]),
            ),
          );
        }),
      SectionHeader('Income categories',
          trailing: TextButton.icon(
              onPressed: () => _editCategory(context, null, income: true), icon: const Icon(Icons.add), label: const Text('Add'))),
      for (final c in incomeCats)
        ListTile(
          leading: Text(c.icon, style: const TextStyle(fontSize: 20)),
          title: Text(c.name),
          onTap: () => _editCategory(context, c, income: true),
        ),
    ]);
  }
}

Future<void> _editCategory(BuildContext context, TxCategory? c, {required bool income}) async {
  final name = TextEditingController(text: c?.name ?? '');
  final budget = TextEditingController(text: c != null && c.budget > 0 ? c.budget.toStringAsFixed(0) : '');
  var icon = c?.icon ?? (income ? '💰' : '📦');
  final r = await showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => AlertDialog(
        title: Text(c == null ? 'New category' : 'Edit category'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            InkWell(
              onTap: () async {
                final e = await pickEmoji(ctx);
                if (e != null) setS(() => icon = e);
              },
              child: Padding(padding: const EdgeInsets.all(8), child: Text(icon, style: const TextStyle(fontSize: 28))),
            ),
            Expanded(child: TextField(controller: name, autofocus: c == null, decoration: const InputDecoration(hintText: 'Name'))),
          ]),
          if (!income) ...[
            const SizedBox(height: 10),
            TextField(
              controller: budget,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: 'Monthly budget (${Prefs.I.currency})', hintText: 'Leave empty for none'),
            ),
          ],
        ]),
        actions: [
          if (c != null) TextButton(onPressed: () => Navigator.pop(ctx, 'archive'), child: const Text('Archive', style: TextStyle(color: kRed))),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, 'save'), child: const Text('Save')),
        ],
      ),
    ),
  );
  if (r == 'archive' && c != null) {
    await (db.update(db.categories)..where((x) => x.id.equals(c.id))).write(const CategoriesCompanion(archived: Value(true)));
  } else if (r == 'save' && name.text.trim().isNotEmpty) {
    final comp = CategoriesCompanion(
      name: Value(name.text.trim()),
      icon: Value(icon),
      income: Value(income),
      budget: Value(double.tryParse(budget.text) ?? 0),
    );
    if (c == null) {
      await db.into(db.categories).insert(comp);
    } else {
      await (db.update(db.categories)..where((x) => x.id.equals(c.id))).write(comp);
    }
  }
}
