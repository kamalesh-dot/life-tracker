import 'package:drift/drift.dart';

import '../app_state.dart';
import '../db/repo.dart';
import '../util/dates.dart';
import 'notifications.dart';

class MonthFin {
  MonthFin(this.income, this.expense, this.byCategory);
  final double income;
  final double expense;
  final Map<int, double> byCategory; // expense per category id

  double get net => income - expense;
  double get savingsRate => income <= 0 ? 0 : (income - expense) / income * 100;
}

MonthFin summarize(List<MoneyTx> txs) {
  var inc = 0.0, exp = 0.0;
  final by = <int, double>{};
  for (final t in txs) {
    if (t.income) {
      inc += t.amount;
    } else {
      exp += t.amount;
      by[t.categoryId] = (by[t.categoryId] ?? 0) + t.amount;
    }
  }
  return MonthFin(inc, exp, by);
}

extension FinanceRepo on AppDatabase {
  Future<List<TxCategory>> allCategories({bool includeArchived = true}) {
    final q = select(categories);
    if (!includeArchived) q.where((c) => c.archived.equals(false));
    q.orderBy([(c) => OrderingTerm.asc(c.id)]);
    return q.get();
  }

  Future<List<MoneyTx>> txForRange(int from, int to) => (select(transactions)
        ..where((t) => t.day.isBetweenValues(from, to))
        ..orderBy([(t) => OrderingTerm.desc(t.day), (t) => OrderingTerm.desc(t.id)]))
      .get();

  Future<List<MoneyTx>> txForMonth(int m) => txForRange(monthFirstDay(m), monthLastDay(m));

  Future<MonthFin> monthFin(int m) async => summarize(await txForMonth(m));

  /// Fires an overspend notification when a category budget is reached.
  Future<void> checkBudget(int categoryId, int day) async {
    final cat = await (select(categories)..where((c) => c.id.equals(categoryId))).getSingleOrNull();
    if (cat == null || cat.income || cat.budget <= 0) return;
    final m = monthOf(day);
    final spent = (await monthFin(m)).byCategory[categoryId] ?? 0;
    if (spent >= cat.budget) {
      await Notifier.show(
        Notifier.budgetBase + categoryId,
        '${cat.icon} ${cat.name} budget exceeded',
        'You have spent ${money(spent)} of ${money(cat.budget)} this month.',
        channel: 'budget',
        channelName: 'Budget alerts',
      );
    } else if (spent >= cat.budget * 0.8) {
      await Notifier.show(
        Notifier.budgetBase + categoryId,
        '${cat.icon} ${cat.name} budget at ${(spent / cat.budget * 100).round()}%',
        '${money(cat.budget - spent)} left for this month.',
        channel: 'budget',
        channelName: 'Budget alerts',
      );
    }
  }
}

/// Plain-language observations comparing [m] with the previous month.
List<String> financeInsights(MonthFin cur, MonthFin prev, Map<int, TxCategory> cats) {
  final out = <String>[];
  if (cur.expense == 0 && cur.income == 0) return ['Log a few transactions to see insights.'];

  final changes = <(int, double)>[];
  for (final e in cur.byCategory.entries) {
    final before = prev.byCategory[e.key] ?? 0;
    if (before > 0) changes.add((e.key, (e.value - before) / before * 100));
  }
  changes.sort((a, b) => b.$2.abs().compareTo(a.$2.abs()));
  for (final c in changes.take(3)) {
    final name = cats[c.$1]?.name ?? 'Category';
    if (c.$2 >= 15) out.add('📈 $name spending is up ${c.$2.round()}% vs last month');
    if (c.$2 <= -15) out.add('📉 $name spending is down ${(-c.$2).round()}% vs last month');
  }

  if (cur.byCategory.isNotEmpty) {
    final top = cur.byCategory.entries.reduce((a, b) => a.value >= b.value ? a : b);
    out.add('💸 Biggest category: ${cats[top.key]?.name ?? ''} (${(top.value / cur.expense * 100).round()}% of spending)');
  }
  if (cur.income > 0) {
    out.add(cur.savingsRate >= 20
        ? '🌟 Savings rate ${cur.savingsRate.round()}%. Great job.'
        : cur.savingsRate >= 0
            ? '💡 Savings rate is ${cur.savingsRate.round()}%. Aim for 20% or more.'
            : '⚠️ You spent more than you earned this month.');
  }
  if (prev.expense > 0) {
    final d = (cur.expense - prev.expense) / prev.expense * 100;
    if (d.abs() >= 5) out.add(d > 0 ? '🔺 Total spending up ${d.round()}% vs last month' : '🔻 Total spending down ${(-d).round()}% vs last month');
  }
  for (final e in cur.byCategory.entries) {
    final c = cats[e.key];
    if (c != null && c.budget > 0 && e.value > c.budget) {
      out.add('🚨 ${c.name} is over budget by ${money(e.value - c.budget)}');
    }
  }
  return out;
}
