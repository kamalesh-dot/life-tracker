import 'package:drift/drift.dart' hide Column;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../db/repo.dart';
import '../../services/finance.dart';
import '../../theme.dart';
import '../../util/dates.dart';
import '../../widgets/common.dart';

class _Month {
  _Month({
    required this.records,
    required this.avgScore,
    required this.goalsDone,
    required this.goalsTotal,
    required this.studyMin,
    required this.fin,
    required this.maintDone,
    required this.maintCost,
    required this.tasksDone,
    required this.habitCheckins,
    required this.perfectDays,
    required this.bestRun,
  });
  final Map<int, DayRecord> records;
  final double avgScore;
  final int goalsDone, goalsTotal;
  final int studyMin;
  final MonthFin fin;
  final int maintDone;
  final double maintCost;
  final int tasksDone;
  final int habitCheckins;
  final int perfectDays;
  final int bestRun;
}

class _Data {
  _Data(this.cur, this.prev, this.stats, this.weekly, this.cats);
  final _Month cur;
  final _Month prev;
  final Stats stats;
  final List<(int, double)> weekly; // week start -> avg score
  final Map<int, TxCategory> cats;
}

Future<_Month> _loadMonth(int m) async {
  final from = monthFirstDay(m), to = monthLastDay(m);
  final threshold = Prefs.I.threshold;
  final records = await db.dayRecords(from, to);
  final tracked = records.values.where((r) => r.dueCount > 0 && r.day <= todayKey()).toList();
  final avg = tracked.isEmpty ? 0.0 : tracked.fold<double>(0, (a, r) => a + r.score) / tracked.length;
  final goals = await db.goalsFor(m);
  final study = await (db.select(db.studySessions)..where((s) => s.day.isBetweenValues(from, to))).get();
  final logs = await (db.select(db.serviceLogs)..where((l) => l.day.isBetweenValues(from, to))).get();
  final tasks = await db.tasksInRange(from, to);
  final habitLogs = await db.habitLogsRange(from, to);
  var best = 0, run = 0;
  final ordered = tracked..sort((a, b) => a.day.compareTo(b.day));
  for (final r in ordered) {
    if (r.score >= threshold) {
      run++;
      if (run > best) best = run;
    } else {
      run = 0;
    }
  }
  return _Month(
    records: records,
    avgScore: avg,
    goalsDone: goals.where((g) => g.done).length,
    goalsTotal: goals.length,
    studyMin: study.fold<int>(0, (a, s) => a + s.minutes),
    fin: await db.monthFin(m),
    maintDone: logs.length,
    maintCost: logs.fold<double>(0, (a, l) => a + l.cost),
    tasksDone: tasks.where((t) => t.status == 2).length,
    habitCheckins: habitLogs.where((l) => l.done).length,
    perfectDays: tracked.where((r) => r.score >= 100).length,
    bestRun: best,
  );
}

class InsightsScreen extends StatefulWidget {
  const InsightsScreen({super.key});

  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> {
  int _month = currentMonthKey();

  Future<_Data> _load() async {
    final stats = await db.loadStats();
    final weekly = <(int, double)>[];
    final ws = weekStart(todayKey());
    for (var i = 7; i >= 0; i--) {
      final s = addDays(ws, -7 * i);
      final vals = stats.records.values.where((r) => r.day >= s && r.day <= addDays(s, 6) && r.day <= todayKey() && r.dueCount > 0).map((r) => r.score).toList();
      weekly.add((s, vals.isEmpty ? 0 : vals.reduce((a, b) => a + b) / vals.length));
    }
    final cats = {for (final c in await db.allCategories()) c.id: c};
    return _Data(await _loadMonth(_month), await _loadMonth(addMonths(_month, -1)), stats, weekly, cats);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Insights'),
        actions: [MonthSwitcher(month: _month, onChanged: (m) => setState(() => _month = m))],
      ),
      body: Live<_Data>(
        deps: _month,
        load: _load,
        builder: (context, d) {
          final th = Prefs.I.threshold;
          final days = daysInMonth(_month);
          final spots = <FlSpot>[
            for (var i = 0; i < days; i++)
              if (d.cur.records[monthFirstDay(_month) + i] != null && d.cur.records[monthFirstDay(_month) + i]!.dueCount > 0)
                FlSpot((i + 1).toDouble(), d.cur.records[monthFirstDay(_month) + i]!.score),
          ];
          return ListView(padding: const EdgeInsets.fromLTRB(14, 0, 14, 40), children: [
            AppCard(
              color: const Color(0xFF2A211B),
              child: Row(children: [
                ScoreRing(value: d.stats.levelProgress, label: 'Lv ${d.stats.level}', size: 70),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(d.stats.levelTitle, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                    Text('${d.stats.xp} XP · next level at ${d.stats.xpForNext}', style: const TextStyle(color: kMuted, fontSize: 12)),
                    const SizedBox(height: 6),
                    Text('🔥 ${d.stats.current} day streak · best ${d.stats.best}', style: const TextStyle(fontWeight: FontWeight.w600)),
                  ]),
                ),
              ]),
            ),
            SectionHeader('${fmtMonth(_month)} report', icon: '📋'),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 2.1,
              children: [
                StatTile(label: 'Month score', value: '${d.cur.avgScore.round()}%', sub: _delta(d.cur.avgScore, d.prev.avgScore, '%')),
                StatTile(label: 'Best run in month', value: '${d.cur.bestRun} days', icon: '🔥', sub: '${d.cur.perfectDays} perfect days'),
                StatTile(label: 'Goals done', value: '${d.cur.goalsDone}/${d.cur.goalsTotal}', icon: '🎯'),
                StatTile(label: 'Study hours', value: '${fmtHours(d.cur.studyMin)}h', icon: '📚', sub: _delta(d.cur.studyMin / 60, d.prev.studyMin / 60, 'h')),
                StatTile(label: 'Spent', value: money(d.cur.fin.expense), icon: '💸', sub: d.cur.fin.income > 0 ? 'Saved ${d.cur.fin.savingsRate.round()}%' : null),
                StatTile(label: 'Maintenance', value: '${d.cur.maintDone} done', icon: '🔧', sub: d.cur.maintCost > 0 ? money(d.cur.maintCost) : null),
                StatTile(label: 'Tasks done', value: '${d.cur.tasksDone}', icon: '📝'),
                StatTile(label: 'Habit check-ins', value: '${d.cur.habitCheckins}', icon: '✅'),
              ],
            ),
            const SectionHeader('Daily score', icon: '📈'),
            AppCard(
              child: SizedBox(
                height: 180,
                child: spots.length < 2
                    ? const Center(child: Text('Not enough data yet.', style: TextStyle(color: kMuted)))
                    : LineChart(LineChartData(
                        minY: 0,
                        maxY: 100,
                        minX: 1,
                        maxX: days.toDouble(),
                        gridData: const FlGridData(show: true, drawVerticalLine: false, horizontalInterval: 25),
                        borderData: FlBorderData(show: false),
                        extraLinesData: ExtraLinesData(horizontalLines: [
                          HorizontalLine(y: th.toDouble(), color: kGreen.withOpacity(0.6), strokeWidth: 1, dashArray: [6, 4]),
                        ]),
                        titlesData: FlTitlesData(
                          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                          leftTitles: AxisTitles(
                              sideTitles: SideTitles(
                                  showTitles: true,
                                  reservedSize: 30,
                                  interval: 25,
                                  getTitlesWidget: (v, m) => Text('${v.toInt()}', style: const TextStyle(color: kMuted, fontSize: 10)))),
                          bottomTitles: AxisTitles(
                              sideTitles: SideTitles(
                                  showTitles: true,
                                  interval: 5,
                                  getTitlesWidget: (v, m) => Text('${v.toInt()}', style: const TextStyle(color: kMuted, fontSize: 10)))),
                        ),
                        lineBarsData: [
                          LineChartBarData(
                            spots: spots,
                            isCurved: true,
                            curveSmoothness: 0.2,
                            color: kOrange,
                            barWidth: 3,
                            dotData: const FlDotData(show: true),
                            belowBarData: BarAreaData(show: true, color: kOrange.withOpacity(0.12)),
                          ),
                        ],
                      )),
              ),
            ),
            const Padding(padding: EdgeInsets.only(top: 6, left: 4), child: Text('Dashed line = streak threshold', style: TextStyle(color: kMuted, fontSize: 12))),
            const SectionHeader('Weekly score trend', icon: '📊'),
            AppCard(
              child: SizedBox(
                height: 150,
                child: BarChart(BarChartData(
                  maxY: 100,
                  gridData: const FlGridData(show: true, drawVerticalLine: false, horizontalInterval: 25),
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
                          child: Text(fmtDay(d.weekly[v.toInt()].$1, 'd/M'), style: const TextStyle(color: kMuted, fontSize: 9)),
                        ),
                      ),
                    ),
                  ),
                  barGroups: [
                    for (var i = 0; i < d.weekly.length; i++)
                      BarChartGroupData(x: i, barRods: [
                        BarChartRodData(
                          toY: d.weekly[i].$2,
                          width: 14,
                          color: scoreColor(d.weekly[i].$2, threshold: th),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ]),
                  ],
                )),
              ),
            ),
            const SectionHeader('Compared with last month', icon: '⚖️'),
            AppCard(
              child: Column(children: [
                _row('Score', '${d.prev.avgScore.round()}%', '${d.cur.avgScore.round()}%', d.cur.avgScore - d.prev.avgScore),
                _row('Study', '${fmtHours(d.prev.studyMin)}h', '${fmtHours(d.cur.studyMin)}h', (d.cur.studyMin - d.prev.studyMin).toDouble()),
                _row('Spending', money(d.prev.fin.expense), money(d.cur.fin.expense), d.prev.fin.expense - d.cur.fin.expense),
                _row('Goals done', '${d.prev.goalsDone}', '${d.cur.goalsDone}', (d.cur.goalsDone - d.prev.goalsDone).toDouble()),
                _row('Habit check-ins', '${d.prev.habitCheckins}', '${d.cur.habitCheckins}', (d.cur.habitCheckins - d.prev.habitCheckins).toDouble()),
              ]),
            ),
            const SectionHeader('Money notes', icon: '💡'),
            AppCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (final s in financeInsights(d.cur.fin, d.prev.fin, d.cats)) Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Text(s)),
              ]),
            ),
            const SectionHeader('Badges', icon: '🏅'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final b in _badges(d.stats)) _Badge(b.$1, b.$2, b.$3),
            ]),
          ]);
        },
      ),
    );
  }

  String? _delta(double cur, double prev, String unit) {
    final d = cur - prev;
    if (prev == 0 && cur == 0) return null;
    return '${d >= 0 ? '+' : ''}${d.toStringAsFixed(unit == 'h' ? 1 : 0)}$unit vs last month';
  }

  Widget _row(String label, String prev, String cur, double betterBy) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        Expanded(child: Text(label)),
        Text(prev, style: const TextStyle(color: kMuted)),
        const Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: Icon(Icons.arrow_forward, size: 14, color: kMuted)),
        Text(cur, style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(width: 8),
        Icon(betterBy > 0 ? Icons.trending_up : (betterBy < 0 ? Icons.trending_down : Icons.trending_flat),
            size: 18, color: betterBy > 0 ? kGreen : (betterBy < 0 ? kRed : kMuted)),
      ]),
    );
  }
}

List<(String, String, bool)> _badges(Stats s) => [
      ('🌱', 'First day', s.passDays >= 1),
      ('🔥', '7-day streak', s.best >= 7),
      ('⚡', '14-day streak', s.best >= 14),
      ('🏆', '30-day streak', s.best >= 30),
      ('👑', '100-day streak', s.best >= 100),
      ('💯', '10 perfect days', s.perfectDays >= 10),
      ('🎯', '50 good days', s.passDays >= 50),
      ('⭐', 'Level 5', s.level >= 5),
      ('🚀', 'Level 10', s.level >= 10),
    ];

class _Badge extends StatelessWidget {
  const _Badge(this.icon, this.label, this.earned);
  final String icon;
  final String label;
  final bool earned;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: earned ? 1 : 0.35,
      child: Container(
        width: 100,
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: earned ? kOrange.withOpacity(0.12) : kCard,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: earned ? kOrange : kBorder),
        ),
        child: Column(children: [
          Text(icon, style: const TextStyle(fontSize: 26)),
          const SizedBox(height: 4),
          Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11)),
        ]),
      ),
    );
  }
}
