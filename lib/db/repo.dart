import 'dart:math' as math;

import 'package:drift/drift.dart';

import '../app_state.dart';
import '../util/dates.dart';
import 'database.dart';

export 'database.dart';

const taskStatusLabels = ['Not started', 'In progress', 'Done'];
const priorityLabels = ['Low', 'Normal', 'High', 'Urgent'];

// ---------------------------------------------------------------------------
// Habit schedule helpers
// ---------------------------------------------------------------------------

/// Whether [h] is expected on [day] (weekly-quota habits are never "due").
bool habitDueOn(Habit h, int day) {
  if (h.archived || day < h.startDay) return false;
  switch (h.schedule) {
    case 'daily':
      return true;
    case 'days':
      return parseDays(h.days).contains(weekdayOf(day));
    default:
      return false;
  }
}

String habitScheduleLabel(Habit h) {
  switch (h.schedule) {
    case 'daily':
      return 'Every day';
    case 'days':
      final d = parseDays(h.days).toList()..sort();
      if (d.length == 7) return 'Every day';
      return d.map((e) => weekdayShort[e - 1]).join(', ');
    default:
      return '${h.weeklyTarget}× per week';
  }
}

class HabitStreak {
  const HabitStreak(this.current, this.best, this.rate);
  final int current;
  final int best;
  final double rate; // completion rate over due days, last 30 days
}

HabitStreak computeHabitStreak(Habit h, Set<int> doneDays) {
  final today = todayKey();
  if (h.schedule == 'weekly') {
    // Streak in weeks where the weekly quota was met.
    int weekCount(int ws) {
      var c = 0;
      for (var i = 0; i < 7; i++) {
        if (doneDays.contains(addDays(ws, i))) c++;
      }
      return c;
    }

    var cur = 0, best = 0, run = 0;
    final startWs = weekStart(math.max(h.startDay, 20000101));
    var ws = weekStart(today);
    // current
    var w = ws;
    var first = true;
    while (w >= startWs) {
      final ok = weekCount(w) >= h.weeklyTarget;
      if (ok) {
        cur++;
      } else if (!first) {
        break;
      }
      first = false;
      w = addDays(w, -7);
    }
    // best
    w = startWs;
    while (w <= ws) {
      if (weekCount(w) >= h.weeklyTarget) {
        run++;
        best = math.max(best, run);
      } else if (w != ws) {
        run = 0;
      }
      w = addDays(w, 7);
    }
    final weeksMet = [for (var i = 0; i < 4; i++) weekCount(addDays(ws, -7 * i)) >= h.weeklyTarget].where((e) => e).length;
    return HabitStreak(cur, math.max(best, cur), weeksMet / 4);
  }

  var cur = 0;
  var k = today;
  var guard = 0;
  while (k >= h.startDay && guard < 4000) {
    guard++;
    if (habitDueOn(h, k)) {
      if (doneDays.contains(k)) {
        cur++;
      } else if (k != today) {
        break;
      }
    }
    k = addDays(k, -1);
  }

  var best = 0, run = 0;
  k = h.startDay;
  guard = 0;
  while (k <= today && guard < 4000) {
    guard++;
    if (habitDueOn(h, k)) {
      if (doneDays.contains(k)) {
        run++;
        if (run > best) best = run;
      } else if (k != today) {
        run = 0;
      }
    }
    k = addDays(k, 1);
  }

  var due = 0, done = 0;
  for (var i = 0; i < 30; i++) {
    final d = addDays(today, -i);
    if (habitDueOn(h, d)) {
      due++;
      if (doneDays.contains(d)) done++;
    }
  }
  return HabitStreak(cur, math.max(best, cur), due == 0 ? 0 : done / due);
}

// ---------------------------------------------------------------------------
// Overall streak / score / level stats
// ---------------------------------------------------------------------------

class Stats {
  Stats({
    required this.todayScore,
    required this.todayDone,
    required this.todayDue,
    required this.current,
    required this.best,
    required this.perfectDays,
    required this.passDays,
    required this.xp,
    required this.records,
  });

  final double todayScore;
  final int todayDone;
  final int todayDue;
  final int current;
  final int best;
  final int perfectDays;
  final int passDays;
  final int xp;
  final Map<int, DayRecord> records;

  int get level => (math.sqrt(xp / 25)).floor() + 1;
  int get xpForLevel => 25 * (level - 1) * (level - 1);
  int get xpForNext => 25 * level * level;
  double get levelProgress => (xp - xpForLevel) / math.max(1, xpForNext - xpForLevel);

  String get levelTitle {
    const titles = ['Beginner', 'Starter', 'Consistent', 'Focused', 'Committed', 'Disciplined', 'Unstoppable', 'Master', 'Legend'];
    return titles[math.min(level - 1, titles.length - 1)];
  }

  bool get newRecord => current > 1 && current >= best;

  /// Streak is at risk: there is an active streak and today is below threshold.
  bool atRisk(int threshold) => current > 0 && todayDue > 0 && todayScore < threshold;

  double monthAverage(int month) {
    final vals = records.values.where((r) => monthOf(r.day) == month && r.dueCount > 0 && r.day <= todayKey()).map((r) => r.score).toList();
    if (vals.isEmpty) return 0;
    return vals.reduce((a, b) => a + b) / vals.length;
  }
}

extension CoreRepo on AppDatabase {
  // ---------------------------------------------------------------- Days ----
  Future<DayRecord> recomputeDay(int day) async {
    final hs = await (select(habits)..where((h) => h.archived.equals(false))).get();
    final logs = await (select(habitLogs)..where((l) => l.day.equals(day))).get();
    final doneIds = logs.where((l) => l.done).map((l) => l.habitId).toSet();
    var due = 0, done = 0;
    for (final h in hs) {
      if (habitDueOn(h, day)) {
        due++;
        if (doneIds.contains(h.id)) done++;
      } else if (h.schedule == 'weekly' && day >= h.startDay && doneIds.contains(h.id)) {
        // Weekly-quota habits only count on days they are actually done.
        due++;
        done++;
      }
    }
    final ts = await (select(tasks)..where((t) => t.day.equals(day))).get();
    due += ts.length;
    done += ts.where((t) => t.status == 2).length;
    final score = due == 0 ? 0.0 : done * 100.0 / due;
    await into(days).insertOnConflictUpdate(DaysCompanion(
      day: Value(day),
      score: Value(score),
      doneCount: Value(done),
      dueCount: Value(due),
    ));
    return (await (select(days)..where((d) => d.day.equals(day))).getSingle());
  }

  Future<void> recomputeRange(int from, int to) async {
    var k = from;
    var guard = 0;
    while (k <= to && guard < 400) {
      await recomputeDay(k);
      k = addDays(k, 1);
      guard++;
    }
  }

  Future<DayRecord?> dayRecord(int day) => (select(days)..where((d) => d.day.equals(day))).getSingleOrNull();

  Future<void> setDayNote(int day, String note) async {
    await recomputeDay(day);
    await (update(days)..where((d) => d.day.equals(day))).write(DaysCompanion(note: Value(note)));
  }

  Future<void> setDayReview(int day, String review) async {
    await recomputeDay(day);
    await (update(days)..where((d) => d.day.equals(day))).write(DaysCompanion(review: Value(review)));
  }

  Future<Map<int, DayRecord>> dayRecords(int from, int to) async {
    final rows = await (select(days)..where((d) => d.day.isBetweenValues(from, to))).get();
    return {for (final r in rows) r.day: r};
  }

  Future<Stats> loadStats() async {
    final threshold = Prefs.I.threshold;
    final today = todayKey();
    final rows = await (select(days)..orderBy([(d) => OrderingTerm.asc(d.day)])).get();
    final map = {for (final r in rows) r.day: r};
    bool passes(DayRecord r) => r.dueCount > 0 && r.score >= threshold;

    // Current streak: walk backwards; days with nothing due are neutral,
    // today only counts once it passes.
    var current = 0;
    if (rows.isNotEmpty) {
      var k = today;
      final first = rows.first.day;
      while (k >= first) {
        final r = map[k];
        if (r == null || r.dueCount == 0) {
          // neutral
        } else if (passes(r)) {
          current++;
        } else if (k != today) {
          break;
        }
        k = addDays(k, -1);
      }
    }

    var best = 0, run = 0, perfect = 0, pass = 0, xp = 0;
    int? prev;
    for (final r in rows) {
      if (r.day > today) continue;
      xp += r.doneCount;
      if (r.dueCount == 0) continue;
      if (prev != null && daysBetween(prev, r.day) > 1) {
        // gap in records with nothing tracked: treat as neutral
      }
      if (passes(r)) {
        run++;
        pass++;
        xp += 5;
        if (r.score >= 100) {
          perfect++;
          xp += 5;
        }
        best = math.max(best, run);
      } else if (r.day != today) {
        run = 0;
      }
      prev = r.day;
    }
    final t = map[today];
    return Stats(
      todayScore: t?.score ?? 0,
      todayDone: t?.doneCount ?? 0,
      todayDue: t?.dueCount ?? 0,
      current: current,
      best: math.max(best, current),
      perfectDays: perfect,
      passDays: pass,
      xp: xp,
      records: map,
    );
  }

  // --------------------------------------------------------------- Tasks ----
  Future<int> addTask({
    required String title,
    String notes = '',
    int? day,
    String? time,
    int priority = 1,
    int status = 0,
    int? recurringId,
  }) async {
    final id = await into(tasks).insert(TasksCompanion.insert(
      title: title,
      notes: Value(notes),
      day: Value(day),
      time: Value(time),
      priority: Value(priority),
      status: Value(status),
      recurringId: Value(recurringId),
    ));
    if (day != null) await recomputeDay(day);
    return id;
  }

  Future<void> saveTask(Task t, {required String title, required String notes, int? day, String? time, required int priority, required int status}) async {
    await (update(tasks)..where((x) => x.id.equals(t.id))).write(TasksCompanion(
      title: Value(title),
      notes: Value(notes),
      day: Value(day),
      time: Value(time),
      priority: Value(priority),
      status: Value(status),
      completedAt: Value(status == 2 ? (t.completedAt ?? DateTime.now()) : null),
    ));
    if (t.day != null) await recomputeDay(t.day!);
    if (day != null && day != t.day) await recomputeDay(day);
    await _syncStudyFromTask(t.id, status);
  }

  Future<void> setTaskStatus(Task t, int status) async {
    await (update(tasks)..where((x) => x.id.equals(t.id))).write(TasksCompanion(
      status: Value(status),
      completedAt: Value(status == 2 ? DateTime.now() : null),
    ));
    if (t.day != null) await recomputeDay(t.day!);
    await _syncStudyFromTask(t.id, status);
  }

  /// Keeps the study table row in step with its linked to-do task.
  Future<void> _syncStudyFromTask(int taskId, int status) async {
    final rows = await (select(studyLogs)..where((l) => l.taskId.equals(taskId))).get();
    for (final l in rows) {
      if (l.status == 3 || l.status == status) continue;
      await (update(studyLogs)..where((x) => x.id.equals(l.id))).write(StudyLogsCompanion(status: Value(status)));
    }
  }

  /// Puts a task on the daily schedule (time + length), optionally moving it to [day].
  Future<void> scheduleTask(Task t, int day, String? time, int durationMin) async {
    await (update(tasks)..where((x) => x.id.equals(t.id))).write(TasksCompanion(
      day: Value(day),
      time: Value(time),
      durationMin: Value(durationMin),
    ));
    if (t.day != null && t.day != day) await recomputeDay(t.day!);
    await recomputeDay(day);
  }

  Future<void> moveTask(Task t, int? newDay) async {
    await (update(tasks)..where((x) => x.id.equals(t.id))).write(TasksCompanion(day: Value(newDay)));
    if (t.day != null) await recomputeDay(t.day!);
    if (newDay != null) await recomputeDay(newDay);
  }

  Future<void> deleteTask(Task t) async {
    await (update(studyLogs)..where((l) => l.taskId.equals(t.id))).write(const StudyLogsCompanion(taskId: Value(null)));
    await (delete(tasks)..where((x) => x.id.equals(t.id))).go();
    if (t.day != null) await recomputeDay(t.day!);
  }

  Future<List<Task>> tasksForDay(int day) => (select(tasks)
        ..where((t) => t.day.equals(day))
        ..orderBy([(t) => OrderingTerm.asc(t.status), (t) => OrderingTerm.desc(t.priority), (t) => OrderingTerm.asc(t.time)]))
      .get();

  Future<List<Task>> tasksInRange(int from, int to) => (select(tasks)
        ..where((t) => t.day.isBetweenValues(from, to))
        ..orderBy([(t) => OrderingTerm.asc(t.day), (t) => OrderingTerm.desc(t.priority)]))
      .get();

  Future<List<Task>> overdueTasks() {
    final today = todayKey();
    return (select(tasks)
          ..where((t) => t.day.isSmallerThanValue(today) & t.status.equals(2).not())
          ..orderBy([(t) => OrderingTerm.asc(t.day)]))
        .get();
  }

  Future<List<Task>> inboxTasks() => (select(tasks)
        ..where((t) => t.day.isNull() & t.status.equals(2).not())
        ..orderBy([(t) => OrderingTerm.desc(t.priority)]))
      .get();

  // ------------------------------------------------------ Recurring tasks ----
  bool recurringDueOn(RecurringTask r, int day) {
    if (!r.active || day < r.startDay) return false;
    switch (r.rule) {
      case 'daily':
        return true;
      case 'weekly':
        return weekdayOf(day) == weekdayOf(r.startDay);
      default:
        return parseDays(r.days).contains(weekdayOf(day));
    }
  }

  /// Creates task instances for recurring rules up to [upTo] (inclusive).
  Future<void> generateRecurring({int aheadDays = 7}) async {
    final today = todayKey();
    final upTo = addDays(today, aheadDays);
    final rules = await (select(recurringTasks)..where((r) => r.active.equals(true))).get();
    for (final r in rules) {
      var k = r.lastGenerated == 0 ? math.max(r.startDay, today) : math.max(addDays(r.lastGenerated, 1), today);
      var guard = 0;
      while (k <= upTo && guard < 60) {
        guard++;
        if (recurringDueOn(r, k)) {
          final exists = await (select(tasks)..where((t) => t.recurringId.equals(r.id) & t.day.equals(k))).getSingleOrNull();
          if (exists == null) {
            await into(tasks).insert(TasksCompanion.insert(
              title: r.title,
              notes: Value(r.notes),
              day: Value(k),
              time: Value(r.time),
              priority: Value(r.priority),
              recurringId: Value(r.id),
            ));
            if (k <= today) await recomputeDay(k);
          }
        }
        k = addDays(k, 1);
      }
      await (update(recurringTasks)..where((x) => x.id.equals(r.id))).write(RecurringTasksCompanion(lastGenerated: Value(upTo)));
    }
  }

  /// Removes future, not-started instances of a rule (used on edit/delete).
  Future<void> clearFutureInstances(int recurringId) async {
    final today = todayKey();
    await (delete(tasks)
          ..where((t) => t.recurringId.equals(recurringId) & t.day.isBiggerThanValue(today) & t.status.equals(0)))
        .go();
    await (update(recurringTasks)..where((x) => x.id.equals(recurringId))).write(const RecurringTasksCompanion(lastGenerated: Value(0)));
  }

  // -------------------------------------------------------------- Habits ----
  Future<List<Habit>> habitList({String? kind, bool includeArchived = false}) {
    final q = select(habits);
    q.where((h) {
      Expression<bool> e = const Constant(true);
      if (kind != null) e = e & h.kind.equals(kind);
      if (!includeArchived) e = e & h.archived.equals(false);
      return e;
    });
    q.orderBy([(h) => OrderingTerm.asc(h.sortOrder), (h) => OrderingTerm.asc(h.id)]);
    return q.get();
  }

  Future<Map<int, HabitLog>> habitLogsForDay(int day) async {
    final rows = await (select(habitLogs)..where((l) => l.day.equals(day))).get();
    return {for (final r in rows) r.habitId: r};
  }

  Future<Set<int>> habitDoneDays(int habitId) async {
    final rows = await (select(habitLogs)..where((l) => l.habitId.equals(habitId) & l.done.equals(true))).get();
    return rows.map((r) => r.day).toSet();
  }

  Future<List<HabitLog>> habitLogsRange(int from, int to) =>
      (select(habitLogs)..where((l) => l.day.isBetweenValues(from, to))).get();

  Future<void> setHabitValue(Habit h, int day, int value) async {
    final done = h.unit.isEmpty ? value > 0 : value >= h.target;
    final existing = await (select(habitLogs)..where((l) => l.habitId.equals(h.id) & l.day.equals(day))).getSingleOrNull();
    if (existing == null) {
      await into(habitLogs).insert(HabitLogsCompanion.insert(habitId: h.id, day: day, value: Value(value), done: Value(done)));
    } else {
      await (update(habitLogs)..where((l) => l.id.equals(existing.id))).write(HabitLogsCompanion(value: Value(value), done: Value(done)));
    }
    await recomputeDay(day);
  }

  /// One-tap: checkbox habits toggle; count/duration habits step up, then reset.
  Future<void> tapHabit(Habit h, int day, HabitLog? log) async {
    final v = log?.value ?? 0;
    if (h.unit.isEmpty) {
      await setHabitValue(h, day, v > 0 ? 0 : 1);
    } else if (h.unit == 'min') {
      await setHabitValue(h, day, (log?.done ?? false) ? 0 : h.target);
    } else {
      await setHabitValue(h, day, v >= h.target ? 0 : v + 1);
    }
  }

  Future<void> deleteHabit(Habit h) async {
    await (delete(habitLogs)..where((l) => l.habitId.equals(h.id))).go();
    await (delete(habits)..where((x) => x.id.equals(h.id))).go();
    await recomputeDay(todayKey());
  }

  // -------------------------------------------------------- Months/goals ----
  Future<MonthPage> ensureMonth(int m) async {
    final existing = await (select(months)..where((x) => x.month.equals(m))).getSingleOrNull();
    if (existing != null) return existing;
    await into(months).insert(MonthsCompanion(month: Value(m), motto: Value('No bad days in ${monthName(m)}')));
    final tmpl = Prefs.I.monthTemplate;
    final hasGoals = await (select(goals)..where((g) => g.month.equals(m))).get();
    if (hasGoals.isEmpty) {
      for (var i = 0; i < tmpl.length; i++) {
        await into(goals).insert(GoalsCompanion.insert(month: m, title: tmpl[i], sortOrder: Value(i)));
      }
    }
    return (await (select(months)..where((x) => x.month.equals(m))).getSingle());
  }

  Future<List<Goal>> goalsFor(int m) => (select(goals)
        ..where((g) => g.month.equals(m))
        ..orderBy([(g) => OrderingTerm.asc(g.sortOrder), (g) => OrderingTerm.asc(g.id)]))
      .get();

  Future<void> addGoal(int m, String title, {int? carriedFrom}) async {
    final count = (await goalsFor(m)).length;
    await into(goals).insert(GoalsCompanion.insert(month: m, title: title, sortOrder: Value(count), carriedFrom: Value(carriedFrom)));
  }

  // --------------------------------------------------- Daily maintenance ----
  /// Run at startup and when the app resumes on a new day.
  Future<void> dailyMaintenance() async {
    final today = todayKey();
    await ensureMonth(currentMonthKey());
    await generateRecurring();
    final last = Prefs.I.intOf('last_open_day', 0);
    final from = last == 0 ? today : math.max(addDays(last, -1), addDays(today, -60));
    await recomputeRange(from, today);
    await Prefs.I.setInt('last_open_day', today);
  }
}
