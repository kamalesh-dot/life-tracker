import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../db/repo.dart';
import '../../services/finance.dart';
import '../../theme.dart';
import '../../util/dates.dart';
import '../../widgets/common.dart';
import '../../widgets/habit_tile.dart';
import '../../widgets/task_tile.dart';
import '../finance/tx_edit.dart';
import '../today/task_edit.dart';

class _DayData {
  _DayData(this.record, this.tasks, this.habits, this.logs, this.txs, this.cats);
  final DayRecord? record;
  final List<Task> tasks;
  final List<Habit> habits;
  final Map<int, HabitLog> logs;
  final List<MoneyTx> txs;
  final Map<int, TxCategory> cats;
}

/// Everything for one date: tasks, habits, expenses and the day's note.
class DayScreen extends StatelessWidget {
  const DayScreen({super.key, required this.day});
  final int day;

  Future<_DayData> _load() async {
    final logs = await db.habitLogsForDay(day);
    final habits = (await db.habitList()).where((h) => habitDueOn(h, day) || (logs[h.id]?.done ?? false)).toList();
    final cats = {for (final c in await db.allCategories()) c.id: c};
    return _DayData(await db.dayRecord(day), await db.tasksForDay(day), habits, logs, await db.txForRange(day, day), cats);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(fmtDay(day, 'EEEE, d MMM yyyy'))),
      floatingActionButton: FloatingActionButton(
        onPressed: () => go(context, TaskEditScreen(initialDay: day)),
        child: const Icon(Icons.add_task),
      ),
      body: Live<_DayData>(
        load: _load,
        builder: (context, d) {
          final score = d.record?.score ?? 0;
          final spent = d.txs.where((t) => !t.income).fold<double>(0, (a, t) => a + t.amount);
          final note = d.record?.note ?? '';
          return ListView(padding: const EdgeInsets.fromLTRB(14, 0, 14, 90), children: [
            AppCard(
              child: Row(children: [
                ScoreRing(value: score / 100, label: '${score.round()}%', color: scoreColor(score, threshold: Prefs.I.threshold)),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${d.record?.doneCount ?? 0} of ${d.record?.dueCount ?? 0} done', style: const TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(spent > 0 ? 'Spent ${money(spent)}' : 'No spending logged', style: const TextStyle(color: kMuted, fontSize: 12)),
                  ]),
                ),
              ]),
            ),
            SectionHeader('Tasks · ${d.tasks.where((t) => t.status == 2).length}/${d.tasks.length}', icon: '📝'),
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              child: d.tasks.isEmpty ? const EmptyState('No tasks on this day. Tap + to add one.', icon: '🗒️') : Column(children: [for (final t in d.tasks) TaskTile(t)]),
            ),
            if (d.habits.isNotEmpty) ...[
              SectionHeader('Habits · ${d.habits.where((h) => d.logs[h.id]?.done ?? false).length}/${d.habits.length}', icon: '✅'),
              AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                child: Column(children: [for (final h in d.habits) HabitCheckTile(habit: h, day: day, log: d.logs[h.id])]),
              ),
            ],
            SectionHeader('Money', icon: '💸', trailing: TextButton(onPressed: () => go(context, TxEditScreen(initialDay: day)), child: const Text('Add'))),
            AppCard(
              child: d.txs.isEmpty
                  ? const Text('Nothing logged.', style: TextStyle(color: kMuted))
                  : Column(children: [
                      for (final t in d.txs)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Text(d.cats[t.categoryId]?.icon ?? '📦', style: const TextStyle(fontSize: 20)),
                          title: Text(t.note.isEmpty ? (d.cats[t.categoryId]?.name ?? '') : t.note),
                          subtitle: Text('${d.cats[t.categoryId]?.name ?? ''} · ${t.method}'),
                          trailing: Text(money(t.income ? t.amount : -t.amount, sign: true), style: TextStyle(color: t.income ? kGreen : kText, fontWeight: FontWeight.w600)),
                          onTap: () => go(context, TxEditScreen(tx: t)),
                        ),
                    ]),
            ),
            const SectionHeader('Note', icon: '🗒️'),
            AppCard(
              onTap: () async {
                final t = await promptText(context, 'Note · ${fmtDay(day)}', initial: note, multiline: true);
                if (t != null) await db.setDayNote(day, t);
              },
              child: Text(note.isEmpty ? 'Tap to add a note…' : note, style: TextStyle(color: note.isEmpty ? kMuted : kText, height: 1.4)),
            ),
          ]);
        },
      ),
    );
  }
}
