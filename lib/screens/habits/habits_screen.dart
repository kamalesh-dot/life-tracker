import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../db/repo.dart';
import '../../theme.dart';
import '../../util/dates.dart';
import '../../widgets/common.dart';
import '../../widgets/habit_tile.dart';
import 'habit_detail.dart';
import 'habit_edit.dart';

const kindTitles = {'habit': 'Habits', 'selfcare': 'Selfcare', 'sunday': 'Sunday routine'};

class HabitsData {
  HabitsData(this.habits, this.logs, this.streaks, this.weekLogs);
  final List<Habit> habits;
  final Map<int, HabitLog> logs;
  final Map<int, HabitStreak> streaks;
  final List<HabitLog> weekLogs;
}

class HabitsScreen extends StatelessWidget {
  const HabitsScreen({super.key, this.kind = 'habit'});
  final String kind;

  Future<HabitsData> _load() async {
    final today = todayKey();
    final habits = await db.habitList(kind: kind);
    final streaks = <int, HabitStreak>{};
    for (final h in habits) {
      streaks[h.id] = computeHabitStreak(h, await db.habitDoneDays(h.id));
    }
    return HabitsData(habits, await db.habitLogsForDay(today), streaks, await db.habitLogsRange(weekStart(today), today));
  }

  @override
  Widget build(BuildContext context) {
    final today = todayKey();
    return Scaffold(
      appBar: AppBar(
        title: Text(kindTitles[kind] ?? 'Habits'),
        actions: [
          IconButton(
            tooltip: 'Archived',
            icon: const Icon(Icons.inventory_2_outlined),
            onPressed: () => go(context, ArchivedHabitsScreen(kind: kind)),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => go(context, HabitEditScreen(kind: kind)),
        child: const Icon(Icons.add),
      ),
      body: Live<HabitsData>(
        load: _load,
        builder: (context, d) {
          if (d.habits.isEmpty) return const EmptyState('No habits yet. Tap + to create one.', icon: '🌱');
          final dueToday = d.habits.where((h) => habitDueOn(h, today) || h.schedule == 'weekly').toList();
          final other = d.habits.where((h) => !dueToday.contains(h)).toList();
          return ListView(padding: const EdgeInsets.fromLTRB(14, 0, 14, 90), children: [
            if (dueToday.isNotEmpty) ...[
              const SectionHeader('Today'),
              AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                child: Column(children: [
                  for (final h in dueToday)
                    HabitCheckTile(
                      habit: h,
                      day: today,
                      log: d.logs[h.id],
                      streak: d.streaks[h.id]?.current,
                      onOpen: () => go(context, HabitDetailScreen(habitId: h.id)),
                    ),
                ]),
              ),
            ],
            if (other.isNotEmpty) ...[
              const SectionHeader('Not scheduled today'),
              for (final h in other)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: AppCard(
                    onTap: () => go(context, HabitDetailScreen(habitId: h.id)),
                    child: Row(children: [
                      Text(h.icon, style: const TextStyle(fontSize: 22)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(h.name, style: const TextStyle(fontWeight: FontWeight.w500)),
                          Text(habitScheduleLabel(h), style: const TextStyle(color: kMuted, fontSize: 12)),
                        ]),
                      ),
                      Text('🔥 ${d.streaks[h.id]?.current ?? 0}', style: const TextStyle(color: kMuted)),
                    ]),
                  ),
                ),
            ],
            const SectionHeader('This week'),
            AppCard(child: _WeekGrid(habits: d.habits, logs: d.weekLogs)),
          ]);
        },
      ),
    );
  }
}

class _WeekGrid extends StatelessWidget {
  const _WeekGrid({required this.habits, required this.logs});
  final List<Habit> habits;
  final List<HabitLog> logs;

  @override
  Widget build(BuildContext context) {
    final ws = weekStart(todayKey());
    final done = {for (final l in logs.where((l) => l.done)) '${l.habitId}_${l.day}'};
    return Column(children: [
      Row(children: [
        const SizedBox(width: 110),
        for (var i = 0; i < 7; i++)
          Expanded(child: Center(child: Text(weekdayLetter[i], style: const TextStyle(color: kMuted, fontSize: 12)))),
      ]),
      const SizedBox(height: 6),
      for (final h in habits)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            SizedBox(width: 110, child: Text('${h.icon} ${h.name}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12))),
            for (var i = 0; i < 7; i++)
              Expanded(
                child: Center(
                  child: Builder(builder: (_) {
                    final day = addDays(ws, i);
                    final isDone = done.contains('${h.id}_$day');
                    final due = habitDueOn(h, day);
                    return Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(5),
                        color: isDone ? Color(h.color) : (due ? kBorder : Colors.transparent),
                        border: due || isDone ? null : Border.all(color: kBorder),
                      ),
                    );
                  }),
                ),
              ),
          ]),
        ),
    ]);
  }
}

class ArchivedHabitsScreen extends StatelessWidget {
  const ArchivedHabitsScreen({super.key, required this.kind});
  final String kind;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Archived')),
      body: Live<List<Habit>>(
        load: () async => (await db.habitList(kind: kind, includeArchived: true)).where((h) => h.archived).toList(),
        builder: (context, list) => list.isEmpty
            ? const EmptyState('Nothing archived.')
            : ListView(children: [
                for (final h in list)
                  ListTile(
                    leading: Text(h.icon, style: const TextStyle(fontSize: 22)),
                    title: Text(h.name),
                    onTap: () => go(context, HabitDetailScreen(habitId: h.id)),
                  ),
              ]),
      ),
    );
  }
}
