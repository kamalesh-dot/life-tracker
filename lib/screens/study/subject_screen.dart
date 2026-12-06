import 'package:drift/drift.dart' show Value, OrderingTerm;
import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../db/repo.dart';
import '../../theme.dart';
import '../../util/dates.dart';
import '../../widgets/common.dart';
import 'study_log.dart';
import 'study_screen.dart';
import 'study_timer.dart';

class _SubjectData {
  _SubjectData(this.subject, this.topics, this.sessions);
  final Subject subject;
  final List<Topic> topics;
  final List<StudySession> sessions;
}

class SubjectScreen extends StatelessWidget {
  const SubjectScreen({super.key, required this.subjectId});
  final int subjectId;

  Future<_SubjectData?> _load() async {
    final s = await (db.select(db.subjects)..where((x) => x.id.equals(subjectId))).getSingleOrNull();
    if (s == null) return null;
    final topics = await (db.select(db.topics)
          ..where((t) => t.subjectId.equals(subjectId))
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder), (t) => OrderingTerm.asc(t.id)]))
        .get();
    final sessions = await (db.select(db.studySessions)
          ..where((x) => x.subjectId.equals(subjectId))
          ..orderBy([(x) => OrderingTerm.desc(x.day), (x) => OrderingTerm.desc(x.id)]))
        .get();
    return _SubjectData(s, topics, sessions);
  }

  @override
  Widget build(BuildContext context) {
    return Live<_SubjectData?>(
      load: _load,
      builder: (context, d) {
        if (d == null) return Scaffold(appBar: AppBar(), body: const EmptyState('Not found'));
        final s = d.subject;
        final color = Color(s.color);
        final progress = d.topics.isEmpty ? 0.0 : d.topics.fold<int>(0, (a, t) => a + t.progress) / (d.topics.length * 100);
        final total = d.sessions.fold<int>(0, (a, x) => a + x.minutes);
        final topicMin = <int, int>{};
        for (final x in d.sessions) {
          if (x.topicId != null) topicMin[x.topicId!] = (topicMin[x.topicId!] ?? 0) + x.minutes;
        }
        return Scaffold(
          appBar: AppBar(
            title: Text(s.name),
            actions: [
              IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () => editSubject(context, s)),
              PopupMenuButton<String>(
                onSelected: (v) async {
                  if (v == 'archive') {
                    await (db.update(db.subjects)..where((x) => x.id.equals(s.id))).write(const SubjectsCompanion(archived: Value(true)));
                    if (context.mounted) Navigator.pop(context);
                  } else if (v == 'delete' && await confirm(context, 'Delete ${s.name}, its topics and sessions?')) {
                    await (db.delete(db.studySessions)..where((x) => x.subjectId.equals(s.id))).go();
                    await (db.delete(db.studyLogs)..where((x) => x.subjectId.equals(s.id))).go();
                    await (db.delete(db.topics)..where((x) => x.subjectId.equals(s.id))).go();
                    await (db.delete(db.subjects)..where((x) => x.id.equals(s.id))).go();
                    if (context.mounted) Navigator.pop(context);
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'archive', child: Text('Archive')),
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => go(context, StudyTimerScreen(subjectId: s.id)),
            icon: const Icon(Icons.play_arrow),
            label: const Text('Start session'),
          ),
          body: ListView(padding: const EdgeInsets.fromLTRB(14, 0, 14, 90), children: [
            AppCard(
              child: Row(children: [
                ScoreRing(value: progress, label: '${(progress * 100).round()}%', size: 62, color: color),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${d.topics.where((t) => t.progress >= 100).length} of ${d.topics.length} topics done',
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Text('${fmtHours(total)}h studied · ${d.sessions.length} sessions', style: const TextStyle(color: kMuted)),
                  ]),
                ),
              ]),
            ),
            SectionHeader('Topics / chapters',
                trailing: TextButton.icon(
                  icon: const Icon(Icons.add),
                  label: const Text('Add'),
                  onPressed: () async {
                    final t = await promptText(context, 'New topic', hint: 'e.g. Collections');
                    if (t != null && t.isNotEmpty) {
                      await db.into(db.topics).insert(TopicsCompanion.insert(subjectId: s.id, name: t, sortOrder: Value(d.topics.length)));
                    }
                  },
                )),
            if (d.topics.isEmpty) const EmptyState('Add topics or chapters to track progress.'),
            for (final t in d.topics)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: AppCard(
                  padding: const EdgeInsets.fromLTRB(4, 4, 12, 8),
                  child: Column(children: [
                    Row(children: [
                      Checkbox(
                        value: t.progress >= 100,
                        onChanged: (v) => (db.update(db.topics)..where((x) => x.id.equals(t.id)))
                            .write(TopicsCompanion(progress: Value(v == true ? 100 : 0))),
                      ),
                      Expanded(
                        child: GestureDetector(
                          onLongPress: () => _topicMenu(context, t),
                          child: Text(t.name, style: TextStyle(decoration: t.progress >= 100 ? TextDecoration.lineThrough : null)),
                        ),
                      ),
                      if (topicMin[t.id] != null) Text(fmtMinutes(topicMin[t.id]!), style: const TextStyle(color: kMuted, fontSize: 12)),
                      const SizedBox(width: 8),
                      Text('${t.progress}%', style: TextStyle(color: color, fontWeight: FontWeight.w600)),
                      IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.more_vert, size: 18), onPressed: () => _topicMenu(context, t)),
                    ]),
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(trackHeight: 3, activeTrackColor: color, thumbColor: color),
                      child: Slider(
                        value: t.progress.toDouble(),
                        min: 0,
                        max: 100,
                        divisions: 20,
                        onChanged: (v) =>
                            (db.update(db.topics)..where((x) => x.id.equals(t.id))).write(TopicsCompanion(progress: Value(v.round()))),
                      ),
                    ),
                  ]),
                ),
              ),
            StudyTable(subject: s, topics: d.topics),
            const SectionHeader('Sessions'),
            if (d.sessions.isEmpty) const EmptyState('No sessions yet. Start the timer or add one manually.'),
            for (final x in d.sessions.take(50))
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                leading: const Icon(Icons.timer_outlined),
                title: Text('${fmtMinutes(x.minutes)}${x.topicId != null ? ' · ${d.topics.where((t) => t.id == x.topicId).map((t) => t.name).join()}' : ''}'),
                subtitle: Text([fmtDay(x.day), if (x.note.isNotEmpty) x.note].join(' · ')),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline, size: 18),
                  onPressed: () async {
                    if (await confirm(context, 'Delete this session?')) {
                      await (db.delete(db.studySessions)..where((y) => y.id.equals(x.id))).go();
                    }
                  },
                ),
              ),
          ]),
        );
      },
    );
  }

  Future<void> _topicMenu(BuildContext context, Topic t) async {
    final r = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.edit_outlined), title: const Text('Rename'), onTap: () => Navigator.pop(ctx, 'rename')),
          ListTile(leading: const Icon(Icons.delete_outline, color: kRed), title: const Text('Delete'), onTap: () => Navigator.pop(ctx, 'delete')),
        ]),
      ),
    );
    if (r == 'rename') {
      final n = await promptText(context, 'Rename topic', initial: t.name);
      if (n != null && n.isNotEmpty) await (db.update(db.topics)..where((x) => x.id.equals(t.id))).write(TopicsCompanion(name: Value(n)));
    } else if (r == 'delete') {
      await (db.delete(db.topics)..where((x) => x.id.equals(t.id))).go();
    }
  }
}
