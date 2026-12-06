import 'package:drift/drift.dart' show OrderingTerm;
import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../db/repo.dart';
import '../../theme.dart';
import '../../util/dates.dart';
import '../../widgets/common.dart';
import '../../widgets/habit_tile.dart';
import '../habits/habit_detail.dart';
import '../habits/habit_edit.dart';

class _SundayData {
  _SundayData(this.sunday, this.items, this.logs, this.review, this.pastReviews);
  final int sunday;
  final List<Habit> items;
  final Map<int, HabitLog> logs;
  final String review;
  final List<DayRecord> pastReviews;
}

/// Sunday routine: a checklist template (habits with kind=sunday, due on
/// Sundays only) plus a weekly review note.
class SundayScreen extends StatelessWidget {
  const SundayScreen({super.key});

  int _thisOrNextSunday() {
    final t = todayKey();
    return addDays(t, (7 - weekdayOf(t)) % 7);
  }

  Future<_SundayData> _load() async {
    final sunday = _thisOrNextSunday();
    final items = await db.habitList(kind: 'sunday');
    final rec = await db.dayRecord(sunday);
    final past = await (db.select(db.days)
          ..where((d) => d.review.equals('').not())
          ..orderBy([(d) => OrderingTerm.desc(d.day)])
          ..limit(30))
        .get();
    return _SundayData(sunday, items, await db.habitLogsForDay(sunday), rec?.review ?? '', past);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sunday routine')),
      floatingActionButton: FloatingActionButton(
        onPressed: () => go(context, const HabitEditScreen(kind: 'sunday')),
        child: const Icon(Icons.add),
      ),
      body: Live<_SundayData>(
        load: _load,
        builder: (context, d) {
          final isToday = d.sunday == todayKey();
          final done = d.items.where((h) => d.logs[h.id]?.done ?? false).length;
          return ListView(padding: const EdgeInsets.fromLTRB(14, 0, 14, 90), children: [
            AppCard(
              color: const Color(0xFF1F2A22),
              child: Row(children: [
                ScoreRing(value: d.items.isEmpty ? 0 : done / d.items.length, label: '$done/${d.items.length}', size: 56, color: kGreen),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    isToday ? 'It\'s Sunday! Reset for the week ahead.' : 'Next Sunday: ${fmtDay(d.sunday, 'd MMM')}. The checklist unlocks that day.',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ]),
            ),
            SectionHeader(isToday ? 'Checklist' : 'Checklist template'),
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              child: d.items.isEmpty
                  ? const EmptyState('Add items to your Sunday template with +')
                  : Column(children: [
                      for (final h in d.items)
                        isToday
                            ? HabitCheckTile(habit: h, day: d.sunday, log: d.logs[h.id], onOpen: () => go(context, HabitDetailScreen(habitId: h.id)))
                            : ListTile(
                                leading: Text(h.icon, style: const TextStyle(fontSize: 20)),
                                title: Text(h.name),
                                onTap: () => go(context, HabitEditScreen(habit: h)),
                              ),
                    ]),
            ),
            const SectionHeader('Week review', icon: '📓'),
            AppCard(
              onTap: () async {
                final t = await promptText(context, 'Week review', initial: d.review, multiline: true,
                    hint: 'Wins this week? What to improve? Focus for next week?');
                if (t != null) await db.setDayReview(d.sunday, t);
              },
              child: Text(d.review.isEmpty ? 'Wins, lessons and next week\'s focus. Tap to write…' : d.review,
                  style: TextStyle(color: d.review.isEmpty ? kMuted : kText, height: 1.4)),
            ),
            if (d.pastReviews.where((r) => r.day != d.sunday).isNotEmpty) ...[
              const SectionHeader('Past reviews'),
              for (final r in d.pastReviews.where((r) => r.day != d.sunday))
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: AppCard(
                    onTap: () async {
                      final t = await promptText(context, 'Review · ${fmtDay(r.day)}', initial: r.review, multiline: true);
                      if (t != null) await db.setDayReview(r.day, t);
                    },
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(fmtDay(r.day, 'EEE, d MMM yyyy'), style: const TextStyle(color: kOrange, fontSize: 12, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 4),
                      Text(r.review, maxLines: 4, overflow: TextOverflow.ellipsis),
                    ]),
                  ),
                ),
            ],
          ]);
        },
      ),
    );
  }
}
