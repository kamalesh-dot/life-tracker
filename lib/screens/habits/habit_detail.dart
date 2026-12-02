import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../db/repo.dart';
import '../../theme.dart';
import '../../util/dates.dart';
import '../../widgets/common.dart';
import '../../widgets/habit_tile.dart';
import 'habit_edit.dart';

class _Detail {
  _Detail(this.habit, this.logs, this.streak);
  final Habit habit;
  final Map<int, HabitLog> logs;
  final HabitStreak streak;
}

class HabitDetailScreen extends StatelessWidget {
  const HabitDetailScreen({super.key, required this.habitId});
  final int habitId;

  Future<_Detail?> _load() async {
    final h = await (db.select(db.habits)..where((x) => x.id.equals(habitId))).getSingleOrNull();
    if (h == null) return null;
    final logs = await (db.select(db.habitLogs)..where((l) => l.habitId.equals(habitId))).get();
    final map = {for (final l in logs) l.day: l};
    final doneDays = logs.where((l) => l.done).map((l) => l.day).toSet();
    return _Detail(h, map, computeHabitStreak(h, doneDays));
  }

  @override
  Widget build(BuildContext context) {
    return Live<_Detail?>(
      load: _load,
      builder: (context, d) {
        if (d == null) return Scaffold(appBar: AppBar(), body: const EmptyState('Habit not found'));
        final h = d.habit;
        final total = d.logs.values.where((l) => l.done).length;
        final totalValue = d.logs.values.fold<int>(0, (a, l) => a + l.value);
        return Scaffold(
          appBar: AppBar(
            title: Text('${h.icon} ${h.name}'),
            actions: [IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () => go(context, HabitEditScreen(habit: h)))],
          ),
          body: ListView(padding: const EdgeInsets.all(14), children: [
            Text('${habitScheduleLabel(h)}${h.reminder != null ? ' · reminder ${fmtTime(h.reminder)}' : ''}${h.archived ? ' · archived' : ''}',
                style: const TextStyle(color: kMuted)),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: StatTile(label: h.schedule == 'weekly' ? 'Week streak' : 'Current streak', value: '${d.streak.current}', icon: '🔥')),
              const SizedBox(width: 8),
              Expanded(child: StatTile(label: 'Best streak', value: '${d.streak.best}', icon: '🏆')),
              const SizedBox(width: 8),
              Expanded(child: StatTile(label: h.schedule == 'weekly' ? 'Last 4 wks' : 'Last 30 days', value: '${(d.streak.rate * 100).round()}%')),
            ]),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: StatTile(label: 'Total check-ins', value: '$total')),
              const SizedBox(width: 8),
              Expanded(
                child: StatTile(
                  label: h.unit == 'min' ? 'Total time' : (h.unit == 'times' ? 'Total count' : 'Since'),
                  value: h.unit == 'min' ? fmtMinutes(totalValue) : (h.unit == 'times' ? '$totalValue' : fmtDay(h.startDay, 'd MMM yy')),
                ),
              ),
            ]),
            const SectionHeader('Heatmap'),
            AppCard(child: Heatmap(habit: h, logs: d.logs)),
            const Padding(
              padding: EdgeInsets.only(top: 6, left: 4),
              child: Text('Tap a day to toggle it (long-press for an exact value).', style: TextStyle(color: kMuted, fontSize: 12)),
            ),
            const SectionHeader('Today'),
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              child: HabitCheckTile(habit: h, day: todayKey(), log: d.logs[todayKey()]),
            ),
          ]),
        );
      },
    );
  }
}

class Heatmap extends StatelessWidget {
  const Heatmap({super.key, required this.habit, required this.logs, this.weeks = 18});
  final Habit habit;
  final Map<int, HabitLog> logs;
  final int weeks;

  @override
  Widget build(BuildContext context) {
    final today = todayKey();
    final start = addDays(weekStart(today), -7 * (weeks - 1));
    final color = Color(habit.color);
    return LayoutBuilder(builder: (context, c) {
      final cell = ((c.maxWidth - 24) / weeks).clamp(8.0, 22.0);
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Column(children: [
          for (var r = 0; r < 7; r++)
            SizedBox(
              height: cell,
              width: 18,
              child: Text(r % 2 == 0 ? weekdayLetter[r] : '', style: const TextStyle(fontSize: 9, color: kMuted)),
            ),
        ]),
        for (var w = 0; w < weeks; w++)
          Column(children: [
            for (var r = 0; r < 7; r++)
              Builder(builder: (context) {
                final day = addDays(start, w * 7 + r);
                if (day > today) return SizedBox(width: cell, height: cell);
                final log = logs[day];
                final due = habitDueOn(habit, day);
                double intensity = 0;
                if (log != null && log.value > 0) {
                  intensity = habit.unit.isEmpty ? 1 : (log.value / habit.target).clamp(0.25, 1.0).toDouble();
                }
                return GestureDetector(
                  onTap: day < habit.startDay ? null : () => db.tapHabit(habit, day, log),
                  onLongPress: () => editHabitValue(context, habit, day, log?.value ?? 0),
                  child: Container(
                    width: cell - 2,
                    height: cell - 2,
                    margin: const EdgeInsets.all(1),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(3),
                      color: intensity > 0 ? color.withOpacity(0.25 + 0.75 * intensity) : (due ? kBorder : const Color(0xFF222222)),
                      border: day == today ? Border.all(color: kText, width: 1) : null,
                    ),
                  ),
                );
              }),
          ]),
      ]);
    });
  }
}
