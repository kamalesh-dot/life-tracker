import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../app_state.dart';
import '../../db/repo.dart';
import '../../services/quotes.dart';
import '../../theme.dart';
import '../../util/dates.dart';
import '../../widgets/common.dart';
import '../../widgets/habit_tile.dart';
import '../../widgets/task_tile.dart';
import '../habits/habit_detail.dart';
import '../important/important_screen.dart';
import '../schedule/schedule_screen.dart';
import '../settings/settings_screen.dart';
import '../trackers/goals_screen.dart';
import '../trackers/sunday_screen.dart';
import 'task_edit.dart';

class TodayData {
  TodayData({
    required this.day,
    required this.month,
    required this.goals,
    required this.stats,
    required this.tasks,
    required this.overdue,
    required this.habits,
    required this.logs,
    required this.quote,
    required this.quoteBanner,
    required this.record,
  });
  final int day;
  final MonthPage month;
  final List<Goal> goals;
  final Stats stats;
  final List<Task> tasks;
  final List<Task> overdue;
  final List<Habit> habits;
  final Map<int, HabitLog> logs;
  final Quote? quote;
  final String? quoteBanner;
  final DayRecord? record;
}

Future<TodayData> loadToday() async {
  final day = todayKey();
  final m = currentMonthKey();
  final month = await db.ensureMonth(m);
  final stats = await db.loadStats();
  final yesterday = stats.records[addDays(day, -1)];
  final ctx = quoteContext(
    atRisk: stats.atRisk(Prefs.I.threshold) && DateTime.now().hour >= 17,
    newRecord: stats.newRecord,
    yesterdayScore: yesterday?.score ?? 100,
    yesterdayTracked: (yesterday?.dueCount ?? 0) > 0,
  );
  final quote = await db.quoteOfDay(day, category: ctx?.$1);
  final habits = (await db.habitList()).where((h) => h.kind != 'sunday' && (habitDueOn(h, day) || h.schedule == 'weekly')).toList();
  return TodayData(
    day: day,
    month: month,
    goals: await db.goalsFor(m),
    stats: stats,
    tasks: await db.tasksForDay(day),
    overdue: await db.overdueTasks(),
    habits: habits,
    logs: await db.habitLogsForDay(day),
    quote: quote,
    quoteBanner: ctx?.$2,
    record: stats.records[day],
  );
}

class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key});

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  Quote? _shuffled;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _offerCarryOver());
  }

  Future<void> _offerCarryOver() async {
    final m = currentMonthKey();
    final page = await db.ensureMonth(m);
    if (page.carryHandled) return;
    final prev = addMonths(m, -1);
    final unfinished = (await db.goalsFor(prev)).where((g) => !g.done).toList();
    final current = (await db.goalsFor(m)).map((g) => g.title.toLowerCase()).toSet();
    unfinished.removeWhere((g) => current.contains(g.title.toLowerCase()));
    await (db.update(db.months)..where((x) => x.month.equals(m))).write(const MonthsCompanion(carryHandled: Value(true)));
    if (unfinished.isEmpty || !mounted) return;
    final selected = unfinished.map((g) => g.id).toSet();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text('Welcome to ${monthName(m)} 🎉'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Carry over unfinished goals from ${monthName(prev)}?', style: const TextStyle(color: kMuted)),
            const SizedBox(height: 8),
            for (final g in unfinished)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: selected.contains(g.id),
                title: Text(g.title),
                onChanged: (v) => setS(() => v == true ? selected.add(g.id) : selected.remove(g.id)),
              ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Skip')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Carry over')),
          ],
        ),
      ),
    );
    if (ok == true) {
      for (final g in unfinished.where((g) => selected.contains(g.id))) {
        await db.addGoal(m, g.title, carriedFrom: prev);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton(
        onPressed: () => go(context, const TaskEditScreen()),
        child: const Icon(Icons.add),
      ),
      body: Live<TodayData>(
        load: loadToday,
        builder: (context, d) => CustomScrollView(slivers: [
          SliverToBoxAdapter(child: _Banner(page: d.month)),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 100),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                _StatsRow(d),
                if (d.stats.atRisk(Prefs.I.threshold) && DateTime.now().hour >= 17)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: AppCard(
                      color: kRed.withOpacity(0.12),
                      child: Text(
                          '🔥 Your ${d.stats.current}-day streak is at risk. Reach ${Prefs.I.threshold}% today (now ${d.stats.todayScore.round()}%).',
                          style: const TextStyle(color: kText)),
                    ),
                  ),
                const ImportantCard(),
                const SizedBox(height: 12),
                _QuoteCard(
                  quote: _shuffled ?? d.quote,
                  banner: _shuffled == null ? d.quoteBanner : null,
                  onShuffle: () async {
                    final q = await db.randomQuote(excludeId: (_shuffled ?? d.quote)?.id);
                    setState(() => _shuffled = q);
                  },
                  onFavorite: (q) async {
                    await db.toggleFavorite(q);
                    if (_shuffled?.id == q.id) {
                      final fresh = await (db.select(db.quotes)..where((x) => x.id.equals(q.id))).getSingle();
                      setState(() => _shuffled = fresh);
                    }
                  },
                ),
                _TasksSection(d),
                _HabitsSection(d),
                if (isSunday(d.day)) _SundayCard(day: d.day),
                _GoalsSection(d),
                _NoteSection(d),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

// ------------------------------------------------------------------ banner --

class _Banner extends StatelessWidget {
  const _Banner({required this.page});
  final MonthPage page;

  @override
  Widget build(BuildContext context) {
    final hasImage = page.banner != null && File(page.banner!).existsSync();
    final top = MediaQuery.of(context).padding.top;
    return GestureDetector(
      onTap: () => _editBanner(context, page),
      child: Container(
        height: 170 + top,
        decoration: BoxDecoration(
          image: hasImage ? DecorationImage(image: FileImage(File(page.banner!)), fit: BoxFit.cover) : null,
          gradient: hasImage
              ? null
              : const LinearGradient(
                  colors: [Color(0xFF3A2414), Color(0xFF1E1E1E), Color(0xFF191919)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
        ),
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Colors.transparent, kBg],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: [0.35, 1],
            ),
          ),
          padding: EdgeInsets.fromLTRB(18, top + 6, 8, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text(fmtDay(todayKey(), 'EEEE, d MMMM'), style: const TextStyle(color: kMuted, fontWeight: FontWeight.w500)),
              const Spacer(),
              IconButton(
                tooltip: 'Daily schedule',
                icon: const Icon(Icons.view_timeline_outlined),
                onPressed: () => go(context, const ScheduleScreen()),
              ),
              IconButton(
                icon: const Icon(Icons.settings_outlined),
                onPressed: () => go(context, const SettingsScreen()),
              ),
            ]),
            const Spacer(),
            Text('${monthName(page.month)} Tracker', style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text(page.motto.isEmpty ? 'Tap to set a monthly motto' : page.motto,
                style: const TextStyle(color: kOrange, fontSize: 15, fontWeight: FontWeight.w600)),
          ]),
        ),
      ),
    );
  }
}

Future<void> _editBanner(BuildContext context, MonthPage page) async {
  final r = await showModalBottomSheet<String>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(leading: const Icon(Icons.format_quote), title: const Text('Edit monthly motto'), onTap: () => Navigator.pop(ctx, 'motto')),
        ListTile(leading: const Icon(Icons.image_outlined), title: const Text('Change banner image'), onTap: () => Navigator.pop(ctx, 'image')),
        if (page.banner != null)
          ListTile(leading: const Icon(Icons.hide_image_outlined), title: const Text('Remove banner image'), onTap: () => Navigator.pop(ctx, 'remove')),
      ]),
    ),
  );
  if (r == 'motto') {
    final t = await promptText(context, 'Monthly motto', initial: page.motto, hint: 'No bad days in ${monthName(page.month)}');
    if (t != null) {
      await (db.update(db.months)..where((x) => x.month.equals(page.month))).write(MonthsCompanion(motto: Value(t)));
    }
  } else if (r == 'image') {
    final path = await pickAndStoreImage('banner_${page.month}');
    if (path != null) {
      await (db.update(db.months)..where((x) => x.month.equals(page.month))).write(MonthsCompanion(banner: Value(path)));
    }
  } else if (r == 'remove') {
    await (db.update(db.months)..where((x) => x.month.equals(page.month))).write(const MonthsCompanion(banner: Value(null)));
  }
}

/// Lets the user pick an image and copies it into app storage. Returns the path.
Future<String?> pickAndStoreImage(String baseName) async {
  final res = await FilePicker.platform.pickFiles(type: FileType.image);
  final src = res?.files.single.path;
  if (src == null) return null;
  final dir = await getApplicationDocumentsDirectory();
  final imgDir = Directory(p.join(dir.path, 'images'));
  if (!imgDir.existsSync()) imgDir.createSync(recursive: true);
  final dest = p.join(imgDir.path, '${baseName}_${DateTime.now().millisecondsSinceEpoch}${p.extension(src)}');
  await File(src).copy(dest);
  return dest;
}

// ------------------------------------------------------------------- stats --

class _StatsRow extends StatelessWidget {
  const _StatsRow(this.d);
  final TodayData d;

  @override
  Widget build(BuildContext context) {
    final s = d.stats;
    final th = Prefs.I.threshold;
    final monthAvg = s.monthAverage(currentMonthKey());
    return Row(children: [
      Expanded(
        child: AppCard(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            ScoreRing(
              value: s.todayScore / 100,
              label: '${s.todayScore.round()}%',
              size: 54,
              color: s.todayScore >= th ? kGreen : kOrange,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Today', style: TextStyle(color: kMuted, fontSize: 12)),
                Text('${s.todayDone}/${s.todayDue} done', style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(s.todayScore >= th ? 'Streak safe ✓' : 'Goal $th%', style: const TextStyle(color: kMuted, fontSize: 11)),
              ]),
            ),
          ]),
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Column(children: [
          StatTile(label: 'Streak', value: '${s.current} days', icon: '🔥', sub: 'Best ${s.best}'),
          const SizedBox(height: 8),
          StatTile(label: 'Month score', value: '${monthAvg.round()}%', sub: 'Lv ${s.level} · ${s.levelTitle}'),
        ]),
      ),
    ]);
  }
}

// ------------------------------------------------------------------- quote --

class _QuoteCard extends StatelessWidget {
  const _QuoteCard({required this.quote, required this.banner, required this.onShuffle, required this.onFavorite});
  final Quote? quote;
  final String? banner;
  final VoidCallback onShuffle;
  final ValueChanged<Quote> onFavorite;

  @override
  Widget build(BuildContext context) {
    final q = quote;
    if (q == null) return const SizedBox.shrink();
    return AppCard(
      color: const Color(0xFF2A211B),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(banner ?? 'Quote of the day', style: const TextStyle(color: kOrange, fontSize: 12, fontWeight: FontWeight.w700)),
          const Spacer(),
          Pill(q.category),
        ]),
        const SizedBox(height: 10),
        Text('“${q.body}”', style: const TextStyle(fontSize: 16, height: 1.4, fontStyle: FontStyle.italic)),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(child: Text(q.author.isEmpty ? '' : '— ${q.author}', style: const TextStyle(color: kMuted, fontSize: 13))),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: Icon(q.favorite ? Icons.favorite : Icons.favorite_border, color: q.favorite ? kRed : kMuted, size: 20),
            onPressed: () => onFavorite(q),
          ),
          IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.shuffle, size: 20, color: kMuted), onPressed: onShuffle),
        ]),
      ]),
    );
  }
}

// ------------------------------------------------------------------- tasks --

class _TasksSection extends StatelessWidget {
  const _TasksSection(this.d);
  final TodayData d;

  @override
  Widget build(BuildContext context) {
    final done = d.tasks.where((t) => t.status == 2).length;
    final inProgress = d.tasks.where((t) => t.status == 1).length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionHeader(
        'ToDo · $done/${d.tasks.length}${inProgress > 0 ? ' · $inProgress in progress' : ''}',
        icon: '📝',
        trailing: IconButton(
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.add, color: kOrange),
          onPressed: () => go(context, TaskEditScreen(initialDay: d.day)),
        ),
      ),
      if (d.overdue.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: AppCard(
            color: kOrange.withOpacity(0.08),
            padding: const EdgeInsets.fromLTRB(14, 10, 8, 6),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                    child: Text('${d.overdue.length} unfinished from earlier days',
                        style: const TextStyle(color: kOrange, fontWeight: FontWeight.w600))),
                TextButton(
                  onPressed: () async {
                    for (final t in d.overdue) {
                      await db.moveTask(t, d.day);
                    }
                    toast(context, 'Carried over to today');
                  },
                  child: const Text('Carry all over'),
                ),
              ]),
              for (final t in d.overdue.take(5)) TaskTile(t, showDate: true),
              if (d.overdue.length > 5) Text('+ ${d.overdue.length - 5} more', style: const TextStyle(color: kMuted, fontSize: 12)),
            ]),
          ),
        ),
      AppCard(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: d.tasks.isEmpty
            ? const EmptyState('Nothing planned. Tap + to add a task.', icon: '🗒️')
            : Column(children: [for (final t in d.tasks) TaskTile(t)]),
      ),
    ]);
  }
}

// ------------------------------------------------------------------ habits --

class _HabitsSection extends StatelessWidget {
  const _HabitsSection(this.d);
  final TodayData d;

  @override
  Widget build(BuildContext context) {
    final habits = d.habits.where((h) => h.kind == 'habit').toList();
    final selfcare = d.habits.where((h) => h.kind == 'selfcare').toList();
    Widget group(String title, String icon, List<Habit> list) {
      final done = list.where((h) => d.logs[h.id]?.done ?? false).length;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SectionHeader('$title · $done/${list.length}', icon: icon),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          child: Column(children: [
            for (final h in list)
              HabitCheckTile(
                habit: h,
                day: d.day,
                log: d.logs[h.id],
                onOpen: () => go(context, HabitDetailScreen(habitId: h.id)),
              ),
          ]),
        ),
      ]);
    }

    return Column(children: [
      if (habits.isNotEmpty) group('Habits', '✅', habits),
      if (selfcare.isNotEmpty) group('Selfcare', '🧴', selfcare),
    ]);
  }
}

class _SundayCard extends StatelessWidget {
  const _SundayCard({required this.day});
  final int day;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: AppCard(
        color: const Color(0xFF1F2A22),
        onTap: () => go(context, const SundayScreen()),
        child: const Row(children: [
          Text('🌿', style: TextStyle(fontSize: 26)),
          SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Sunday routine', style: TextStyle(fontWeight: FontWeight.w700)),
              Text('Weekly checklist and week review', style: TextStyle(color: kMuted, fontSize: 12)),
            ]),
          ),
          Icon(Icons.chevron_right),
        ]),
      ),
    );
  }
}

// ------------------------------------------------------------------- goals --

class _GoalsSection extends StatelessWidget {
  const _GoalsSection(this.d);
  final TodayData d;

  @override
  Widget build(BuildContext context) {
    final done = d.goals.where((g) => g.done).length;
    final pct = d.goals.isEmpty ? 0.0 : done / d.goals.length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionHeader(
        'Monthly goals · ${(pct * 100).round()}%',
        icon: '🎯',
        trailing: TextButton(onPressed: () => go(context, GoalsScreen(month: d.month.month)), child: const Text('Manage')),
      ),
      AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Bar(pct, height: 8),
          const SizedBox(height: 6),
          for (final g in d.goals)
            CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: g.done,
              title: Text(g.title, style: TextStyle(decoration: g.done ? TextDecoration.lineThrough : null, color: g.done ? kMuted : kText)),
              onChanged: (v) => (db.update(db.goals)..where((x) => x.id.equals(g.id))).write(GoalsCompanion(done: Value(v ?? false))),
            ),
          TextButton.icon(
            onPressed: () async {
              final t = await promptText(context, 'New goal for ${monthName(d.month.month)}', hint: 'e.g. Read 2 books');
              if (t != null && t.isNotEmpty) await db.addGoal(d.month.month, t);
            },
            icon: const Icon(Icons.add),
            label: const Text('Add goal'),
          ),
        ]),
      ),
    ]);
  }
}

// -------------------------------------------------------------------- note --

class _NoteSection extends StatelessWidget {
  const _NoteSection(this.d);
  final TodayData d;

  @override
  Widget build(BuildContext context) {
    final note = d.record?.note ?? '';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SectionHeader('Daily note', icon: '🗒️'),
      AppCard(
        onTap: () async {
          final t = await promptText(context, 'Note for today', initial: note, multiline: true);
          if (t != null) await db.setDayNote(d.day, t);
        },
        child: Text(note.isEmpty ? 'How was today? Tap to write…' : note, style: TextStyle(color: note.isEmpty ? kMuted : kText, height: 1.4)),
      ),
    ]);
  }
}
