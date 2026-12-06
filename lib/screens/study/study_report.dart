import 'package:drift/drift.dart' hide Column;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../db/repo.dart';
import '../../theme.dart';
import '../../util/dates.dart';
import '../../widgets/common.dart';

class _Report {
  _Report(this.subjects, this.sessions, this.prevSessions);
  final List<Subject> subjects;
  final List<StudySession> sessions;
  final List<StudySession> prevSessions;
}

class StudyReportScreen extends StatefulWidget {
  const StudyReportScreen({super.key});

  @override
  State<StudyReportScreen> createState() => _StudyReportScreenState();
}

class _StudyReportScreenState extends State<StudyReportScreen> {
  int _week = weekStart(todayKey());

  Future<_Report> _load() async {
    final subs = await db.select(db.subjects).get();
    final cur = await (db.select(db.studySessions)..where((s) => s.day.isBetweenValues(_week, addDays(_week, 6)))).get();
    final prev = await (db.select(db.studySessions)..where((s) => s.day.isBetweenValues(addDays(_week, -7), addDays(_week, -1)))).get();
    return _Report(subs, cur, prev);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Weekly study report')),
      body: Column(children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => setState(() => _week = addDays(_week, -7))),
          Text('${fmtDay(_week, 'd MMM')} – ${fmtDay(addDays(_week, 6), 'd MMM')}', style: const TextStyle(fontWeight: FontWeight.w600)),
          IconButton(icon: const Icon(Icons.chevron_right), onPressed: () => setState(() => _week = addDays(_week, 7))),
        ]),
        Expanded(
          child: Live<_Report>(
            deps: _week,
            load: _load,
            builder: (context, r) {
              final total = r.sessions.fold<int>(0, (a, s) => a + s.minutes);
              final prevTotal = r.prevSessions.fold<int>(0, (a, s) => a + s.minutes);
              final perDay = List<int>.generate(7, (i) => r.sessions.where((s) => s.day == addDays(_week, i)).fold<int>(0, (a, s) => a + s.minutes));
              final maxY = (perDay.reduce((a, b) => a > b ? a : b) / 60).clamp(1, 24).toDouble();
              final diff = total - prevTotal;
              final activeDays = perDay.where((m) => m > 0).length;
              return ListView(padding: const EdgeInsets.fromLTRB(14, 0, 14, 40), children: [
                Row(children: [
                  Expanded(child: StatTile(label: 'Total', value: fmtMinutes(total), sub: diff == 0 ? 'Same as last week' : '${diff > 0 ? '+' : '-'}${fmtMinutes(diff.abs())} vs last week')),
                  const SizedBox(width: 8),
                  Expanded(child: StatTile(label: 'Study days', value: '$activeDays / 7', sub: 'Avg ${fmtMinutes(activeDays == 0 ? 0 : total ~/ activeDays)} / day')),
                ]),
                const SectionHeader('Hours per day'),
                AppCard(
                  child: SizedBox(
                    height: 170,
                    child: BarChart(BarChartData(
                      maxY: maxY * 1.2,
                      gridData: const FlGridData(show: true, drawVerticalLine: false),
                      borderData: FlBorderData(show: false),
                      barTouchData: BarTouchData(enabled: false),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                        rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                        leftTitles: AxisTitles(
                            sideTitles: SideTitles(
                                showTitles: true,
                                reservedSize: 28,
                                getTitlesWidget: (v, m) => Text(v.toStringAsFixed(0), style: const TextStyle(color: kMuted, fontSize: 10)))),
                        bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                                showTitles: true,
                                getTitlesWidget: (v, m) => Padding(
                                    padding: const EdgeInsets.only(top: 6),
                                    child: Text(weekdayLetter[v.toInt() % 7], style: const TextStyle(color: kMuted, fontSize: 11))))),
                      ),
                      barGroups: [
                        for (var i = 0; i < 7; i++)
                          BarChartGroupData(x: i, barRods: [
                            BarChartRodData(
                              toY: perDay[i] / 60,
                              width: 16,
                              color: addDays(_week, i) == todayKey() ? kOrange : kOrange.withOpacity(0.6),
                              borderRadius: BorderRadius.circular(4),
                            )
                          ]),
                      ],
                    )),
                  ),
                ),
                const SectionHeader('By subject'),
                for (final s in r.subjects)
                  Builder(builder: (_) {
                    final min = r.sessions.where((x) => x.subjectId == s.id).fold<int>(0, (a, x) => a + x.minutes);
                    if (min == 0 && s.archived) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: AppCard(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Container(width: 10, height: 10, decoration: BoxDecoration(color: Color(s.color), shape: BoxShape.circle)),
                            const SizedBox(width: 8),
                            Expanded(child: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w600))),
                            Text('${fmtMinutes(min)} / ${fmtMinutes(s.weeklyTargetMin)}', style: const TextStyle(color: kMuted)),
                          ]),
                          const SizedBox(height: 8),
                          Bar(s.weeklyTargetMin == 0 ? 0 : min / s.weeklyTargetMin, color: Color(s.color)),
                        ]),
                      ),
                    );
                  }),
              ]);
            },
          ),
        ),
      ]),
    );
  }
}
