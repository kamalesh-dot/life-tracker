import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../db/repo.dart';
import '../../theme.dart';
import '../../util/dates.dart';
import '../../widgets/common.dart';

class GoalsScreen extends StatefulWidget {
  const GoalsScreen({super.key, this.month});
  final int? month;

  @override
  State<GoalsScreen> createState() => _GoalsScreenState();
}

class _GoalsScreenState extends State<GoalsScreen> {
  late int _month = widget.month ?? currentMonthKey();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Monthly goals'),
        actions: [
          IconButton(
            tooltip: 'New-month template',
            icon: const Icon(Icons.copy_all_outlined),
            onPressed: () => go(context, const MonthTemplateScreen()),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () async {
          final t = await promptText(context, 'New goal', hint: 'e.g. Garden clean');
          if (t != null && t.isNotEmpty) await db.addGoal(_month, t);
        },
        child: const Icon(Icons.add),
      ),
      body: Column(children: [
        MonthSwitcher(month: _month, onChanged: (m) => setState(() => _month = m)),
        Expanded(
          child: Live<List<Goal>>(
            deps: _month,
            load: () => db.goalsFor(_month),
            builder: (context, goals) {
              final done = goals.where((g) => g.done).length;
              return ListView(padding: const EdgeInsets.fromLTRB(14, 0, 14, 90), children: [
                AppCard(
                  child: Row(children: [
                    ScoreRing(value: goals.isEmpty ? 0 : done / goals.length, label: '$done/${goals.length}', size: 56),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        goals.isEmpty ? 'No goals for ${monthName(_month)} yet.' : '${(done * 100 / goals.length).round()}% of ${monthName(_month)} goals done',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ]),
                ),
                const SizedBox(height: 10),
                for (final g in goals)
                  Dismissible(
                    key: ValueKey(g.id),
                    direction: DismissDirection.endToStart,
                    background: Container(
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.only(right: 20),
                      color: kRed.withOpacity(0.3),
                      child: const Icon(Icons.delete_outline),
                    ),
                    onDismissed: (_) => (db.delete(db.goals)..where((x) => x.id.equals(g.id))).go(),
                    child: CheckboxListTile(
                      controlAffinity: ListTileControlAffinity.leading,
                      value: g.done,
                      title: Text(g.title),
                      subtitle: g.carriedFrom != null ? Text('Carried over from ${monthName(g.carriedFrom!)}', style: const TextStyle(fontSize: 12)) : null,
                      secondary: IconButton(
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        onPressed: () async {
                          final t = await promptText(context, 'Edit goal', initial: g.title);
                          if (t != null && t.isNotEmpty) {
                            await (db.update(db.goals)..where((x) => x.id.equals(g.id))).write(GoalsCompanion(title: Value(t)));
                          }
                        },
                      ),
                      onChanged: (v) => (db.update(db.goals)..where((x) => x.id.equals(g.id))).write(GoalsCompanion(done: Value(v ?? false))),
                    ),
                  ),
              ]);
            },
          ),
        ),
      ]),
    );
  }
}

/// The "New Month" template: goals auto-added on the 1st of each month.
class MonthTemplateScreen extends StatefulWidget {
  const MonthTemplateScreen({super.key});

  @override
  State<MonthTemplateScreen> createState() => _MonthTemplateScreenState();
}

class _MonthTemplateScreenState extends State<MonthTemplateScreen> {
  late List<String> _items = [...Prefs.I.monthTemplate];

  Future<void> _save() => Prefs.I.set('month_template', jsonEncode(_items));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('New-month template')),
      floatingActionButton: FloatingActionButton(
        onPressed: () async {
          final t = await promptText(context, 'Template goal');
          if (t != null && t.isNotEmpty) {
            setState(() => _items = [..._items, t]);
            await _save();
          }
        },
        child: const Icon(Icons.add),
      ),
      body: ListView(padding: const EdgeInsets.all(14), children: [
        const Text('These goals are added automatically to every new month page. Unfinished goals from last month are offered for carry-over on the 1st.',
            style: TextStyle(color: kMuted)),
        const SizedBox(height: 12),
        for (var i = 0; i < _items.length; i++)
          ListTile(
            leading: const Icon(Icons.flag_outlined),
            title: Text(_items[i]),
            trailing: IconButton(
              icon: const Icon(Icons.close),
              onPressed: () async {
                setState(() => _items = [..._items]..removeAt(i));
                await _save();
              },
            ),
          ),
      ]),
    );
  }
}
