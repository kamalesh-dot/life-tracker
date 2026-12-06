import 'package:drift/drift.dart' show Value, OrderingTerm;
import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../db/repo.dart';
import '../../services/csv_export.dart';
import '../../theme.dart';
import '../../util/dates.dart';
import '../../widgets/common.dart';
import 'study_log.dart';
import 'study_report.dart';
import 'study_timer.dart';
import 'subject_screen.dart';

class SubjectSummary {
  SubjectSummary(this.subject, this.topics, this.totalMin, this.weekMin);
  final Subject subject;
  final List<Topic> topics;
  final int totalMin;
  final int weekMin;

  double get progress => topics.isEmpty ? 0 : topics.fold<int>(0, (a, t) => a + t.progress) / (topics.length * 100);
}

Future<List<SubjectSummary>> loadSubjects({bool archived = false}) async {
  final subs = await (db.select(db.subjects)..where((s) => s.archived.equals(archived))).get();
  final topics = await (db.select(db.topics)..orderBy([(t) => OrderingTerm.asc(t.sortOrder), (t) => OrderingTerm.asc(t.id)])).get();
  final sessions = await db.select(db.studySessions).get();
  final ws = weekStart(todayKey());
  return [
    for (final s in subs)
      SubjectSummary(
        s,
        topics.where((t) => t.subjectId == s.id).toList(),
        sessions.where((x) => x.subjectId == s.id).fold<int>(0, (a, x) => a + x.minutes),
        sessions.where((x) => x.subjectId == s.id && x.day >= ws).fold<int>(0, (a, x) => a + x.minutes),
      ),
  ];
}

class StudyScreen extends StatelessWidget {
  const StudyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Study'),
        actions: [
          IconButton(tooltip: 'Weekly report', icon: const Icon(Icons.bar_chart), onPressed: () => go(context, const StudyReportScreen())),
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'csv') exportStudyCsv();
              if (v == 'archived') go(context, const _ArchivedSubjects());
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'csv', child: Text('Export sessions (CSV)')),
              PopupMenuItem(value: 'archived', child: Text('Archived subjects')),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => go(context, const StudyTimerScreen()),
        icon: const Icon(Icons.timer_outlined),
        label: const Text('Study session'),
      ),
      body: Live<List<SubjectSummary>>(
        load: loadSubjects,
        builder: (context, subs) {
          final week = subs.fold<int>(0, (a, s) => a + s.weekMin);
          final target = subs.fold<int>(0, (a, s) => a + s.subject.weeklyTargetMin);
          final total = subs.fold<int>(0, (a, s) => a + s.totalMin);
          final running = Prefs.I.get('timer_subject') != null;
          return ListView(padding: const EdgeInsets.fromLTRB(14, 0, 14, 90), children: [
            if (running)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: AppCard(
                  color: kOrange.withOpacity(0.12),
                  onTap: () => go(context, const StudyTimerScreen()),
                  child: const Row(children: [
                    Icon(Icons.timer, color: kOrange),
                    SizedBox(width: 10),
                    Expanded(child: Text('A study session is in progress', style: TextStyle(fontWeight: FontWeight.w600))),
                    Icon(Icons.chevron_right),
                  ]),
                ),
              ),
            Row(children: [
              Expanded(child: StatTile(label: 'This week', value: '${fmtHours(week)}h', sub: 'Target ${fmtHours(target)}h')),
              const SizedBox(width: 8),
              Expanded(child: StatTile(label: 'All time', value: '${fmtHours(total)}h')),
              const SizedBox(width: 8),
              Expanded(child: StatTile(label: 'Subjects', value: '${subs.length}')),
            ]),
            const StudyPlanCard(),
            SectionHeader('Subjects',
                trailing: TextButton.icon(onPressed: () => editSubject(context, null), icon: const Icon(Icons.add), label: const Text('Add'))),
            if (subs.isEmpty) const EmptyState('Add a subject like Java or Aptitude.', icon: '📚'),
            for (final s in subs)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: AppCard(
                  onTap: () => go(context, SubjectScreen(subjectId: s.subject.id)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Container(width: 10, height: 10, decoration: BoxDecoration(color: Color(s.subject.color), shape: BoxShape.circle)),
                      const SizedBox(width: 10),
                      Expanded(child: Text(s.subject.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
                      Text('${(s.progress * 100).round()}%', style: TextStyle(color: Color(s.subject.color), fontWeight: FontWeight.w700)),
                    ]),
                    const SizedBox(height: 10),
                    Bar(s.progress, color: Color(s.subject.color)),
                    const SizedBox(height: 8),
                    Text(
                      '${s.topics.where((t) => t.progress >= 100).length}/${s.topics.length} topics · '
                      'week ${fmtMinutes(s.weekMin)} / ${fmtMinutes(s.subject.weeklyTargetMin)} · total ${fmtHours(s.totalMin)}h',
                      style: const TextStyle(color: kMuted, fontSize: 12),
                    ),
                  ]),
                ),
              ),
          ]);
        },
      ),
    );
  }
}

Future<void> editSubject(BuildContext context, Subject? s) async {
  final name = TextEditingController(text: s?.name ?? '');
  final target = TextEditingController(text: '${((s?.weeklyTargetMin ?? 300) / 60).toStringAsFixed(1)}');
  var color = s?.color ?? palette[0];
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => AlertDialog(
        title: Text(s == null ? 'New subject' : 'Edit subject'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, autofocus: s == null, decoration: const InputDecoration(hintText: 'Subject name')),
          const SizedBox(height: 10),
          TextField(
            controller: target,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Weekly target (hours)'),
          ),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final c in palette)
              GestureDetector(
                onTap: () => setS(() => color = c),
                child: CircleAvatar(
                    radius: 14, backgroundColor: Color(c), child: c == color ? const Icon(Icons.check, size: 16, color: Colors.black) : null),
              ),
          ]),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    ),
  );
  if (ok != true || name.text.trim().isEmpty) return;
  final c = SubjectsCompanion(
    name: Value(name.text.trim()),
    color: Value(color),
    weeklyTargetMin: Value(((double.tryParse(target.text) ?? 5) * 60).round()),
  );
  if (s == null) {
    await db.into(db.subjects).insert(c);
  } else {
    await (db.update(db.subjects)..where((x) => x.id.equals(s.id))).write(c);
  }
}

class _ArchivedSubjects extends StatelessWidget {
  const _ArchivedSubjects();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Archived subjects')),
      body: Live<List<SubjectSummary>>(
        load: () => loadSubjects(archived: true),
        builder: (context, subs) => subs.isEmpty
            ? const EmptyState('Nothing archived.')
            : ListView(children: [
                for (final s in subs)
                  ListTile(
                    title: Text(s.subject.name),
                    subtitle: Text('${fmtHours(s.totalMin)}h studied'),
                    trailing: TextButton(
                      onPressed: () => (db.update(db.subjects)..where((x) => x.id.equals(s.subject.id))).write(const SubjectsCompanion(archived: Value(false))),
                      child: const Text('Restore'),
                    ),
                  ),
              ]),
      ),
    );
  }
}
