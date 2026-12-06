import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../db/repo.dart';
import '../../theme.dart';
import '../../util/dates.dart';
import '../../widgets/common.dart';

const studyStatusLabels = ['Planned', 'In progress', 'Done', 'Revise'];
const studyStatusColors = [kBlue, kYellow, kGreen, kOrange];

/// Adds or edits one row of the study table. Planning a row for a day also
/// puts it in the to-do list, and ticking either one updates the other.
Future<void> editStudyLog(BuildContext context, Subject subject, {StudyLog? log, int? day, List<Topic> topics = const []}) async {
  final topic = TextEditingController(text: log?.topic ?? '');
  final questions = TextEditingController(text: (log?.questions ?? 0) == 0 ? '' : '${log!.questions}');
  final note = TextEditingController(text: log?.note ?? '');
  var d = log?.day ?? day ?? todayKey();
  var status = log?.status ?? (d > todayKey() ? 0 : 2);
  var addTodo = log == null ? true : log.taskId != null;
  String? time;
  final res = await showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => AlertDialog(
        title: Text(log == null ? 'Add to ${subject.name}' : 'Edit row'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            OutlinedButton.icon(
              icon: const Icon(Icons.event, size: 18),
              label: Text(relDay(d)),
              onPressed: () async {
                final p = await pickDay(ctx, initial: d);
                if (p != null) setS(() => d = p);
              },
            ),
            const SizedBox(height: 10),
            TextField(
              controller: topic,
              autofocus: log == null,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Topics covered'),
            ),
            if (topics.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Wrap(spacing: 6, children: [
                  for (final t in topics.take(8))
                    ActionChip(label: Text(t.name, style: const TextStyle(fontSize: 12)), onPressed: () => setS(() => topic.text = t.name)),
                ]),
              ),
            const SizedBox(height: 8),
            TextField(
              controller: questions,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Questions practised'),
            ),
            const SizedBox(height: 12),
            Wrap(spacing: 6, children: [
              for (var i = 0; i < studyStatusLabels.length; i++)
                ChoiceChip(label: Text(studyStatusLabels[i]), selected: status == i, onSelected: (_) => setS(() => status = i)),
            ]),
            const SizedBox(height: 8),
            TextField(controller: note, decoration: const InputDecoration(labelText: 'Note (optional)')),
            if (log == null || log.taskId == null)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Add to to-do list'),
                subtitle: const Text('Shows on that day in Today'),
                value: addTodo,
                onChanged: (v) => setS(() => addTodo = v),
              ),
            if (addTodo && (log == null || log.taskId == null))
              OutlinedButton.icon(
                icon: const Icon(Icons.schedule, size: 18),
                label: Text(time == null ? 'Any time' : fmtTime(time)),
                onPressed: () async {
                  final t = await pickTime(ctx, initial: time);
                  if (t != null) setS(() => time = t);
                },
              ),
          ]),
        ),
        actions: [
          if (log != null) TextButton(onPressed: () => Navigator.pop(ctx, 'delete'), child: const Text('Delete', style: TextStyle(color: kRed))),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, 'save'), child: const Text('Save')),
        ],
      ),
    ),
  );
  if (res == null) return;
  if (res == 'delete') {
    if (log!.taskId != null) {
      final t = await (db.select(db.tasks)..where((x) => x.id.equals(log.taskId!))).getSingleOrNull();
      if (t != null) await db.deleteTask(t);
    }
    await (db.delete(db.studyLogs)..where((x) => x.id.equals(log.id))).go();
    return;
  }
  final name = topic.text.trim();
  if (name.isEmpty) return;
  final q = int.tryParse(questions.text.trim()) ?? 0;
  if (log == null) {
    int? taskId;
    if (addTodo) {
      taskId = await db.addTask(
        title: '📚 ${subject.name}: $name',
        day: d,
        time: time,
        status: status == 2 ? 2 : (status == 1 ? 1 : 0),
      );
    }
    await db.into(db.studyLogs).insert(StudyLogsCompanion.insert(
          subjectId: subject.id,
          day: d,
          topic: name,
          questions: Value(q),
          status: Value(status),
          note: Value(note.text.trim()),
          taskId: Value(taskId),
        ));
  } else {
    await (db.update(db.studyLogs)..where((x) => x.id.equals(log.id))).write(StudyLogsCompanion(
      day: Value(d),
      topic: Value(name),
      questions: Value(q),
      status: Value(status),
      note: Value(note.text.trim()),
    ));
    if (log.taskId != null) {
      final t = await (db.select(db.tasks)..where((x) => x.id.equals(log.taskId!))).getSingleOrNull();
      if (t != null) {
        await db.saveTask(t,
            title: '📚 ${subject.name}: $name',
            notes: t.notes,
            day: d,
            time: t.time,
            priority: t.priority,
            status: status == 2 ? 2 : (status == 1 ? 1 : 0));
      }
    }
  }
}

/// The study table for one subject: Date | Topics covered | Qs | Status.
class StudyTable extends StatelessWidget {
  const StudyTable({super.key, required this.subject, required this.topics});
  final Subject subject;
  final List<Topic> topics;

  @override
  Widget build(BuildContext context) {
    return Live<List<StudyLog>>(
      load: () => (db.select(db.studyLogs)
            ..where((l) => l.subjectId.equals(subject.id))
            ..orderBy([(l) => OrderingTerm.desc(l.day), (l) => OrderingTerm.desc(l.id)]))
          .get(),
      builder: (context, logs) {
        final qs = logs.fold<int>(0, (a, l) => a + l.questions);
        final done = logs.where((l) => l.status == 2).length;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SectionHeader('Study table',
              trailing: TextButton.icon(
                  icon: const Icon(Icons.add), label: const Text('Add row'), onPressed: () => editStudyLog(context, subject, topics: topics))),
          if (logs.isEmpty)
            const EmptyState('Log what you covered, or plan a topic for a day. Planned topics also appear in your to-do list.', icon: '🗓️')
          else
            AppCard(
              padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
              child: Column(children: [
                Row(children: const [
                  SizedBox(width: 62, child: Text('Date', style: _h)),
                  Expanded(child: Text('Topics covered', style: _h)),
                  SizedBox(width: 34, child: Text('Qs', style: _h, textAlign: TextAlign.right)),
                  SizedBox(width: 82, child: Text('Status', style: _h, textAlign: TextAlign.right)),
                ]),
                const Divider(height: 14),
                for (final l in logs)
                  InkWell(
                    onTap: () => editStudyLog(context, subject, log: l, topics: topics),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        SizedBox(width: 62, child: Text(fmtDay(l.day, 'd MMM'), style: const TextStyle(color: kMuted, fontSize: 13))),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(l.topic, style: const TextStyle(fontSize: 14)),
                            if (l.note.isNotEmpty) Text(l.note, style: const TextStyle(color: kMuted, fontSize: 11), maxLines: 1, overflow: TextOverflow.ellipsis),
                          ]),
                        ),
                        SizedBox(width: 34, child: Text(l.questions == 0 ? '–' : '${l.questions}', textAlign: TextAlign.right)),
                        SizedBox(
                          width: 82,
                          child: Align(alignment: Alignment.centerRight, child: Pill(studyStatusLabels[l.status.clamp(0, 3)], color: studyStatusColors[l.status.clamp(0, 3)])),
                        ),
                      ]),
                    ),
                  ),
                const Divider(height: 14),
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(children: [
                    Text('${logs.length} rows · $done done', style: const TextStyle(color: kMuted, fontSize: 12)),
                    const Spacer(),
                    Text('$qs questions', style: const TextStyle(color: kMuted, fontSize: 12)),
                  ]),
                ),
              ]),
            ),
        ]);
      },
    );
  }
}

const _h = TextStyle(color: kMuted, fontSize: 11, fontWeight: FontWeight.w700);

/// Upcoming planned study rows across all subjects (shown on the Study page).
class StudyPlanCard extends StatelessWidget {
  const StudyPlanCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Live<List<(StudyLog, Subject?)>>(
      load: () async {
        final today = todayKey();
        final logs = await (db.select(db.studyLogs)
              ..where((l) => l.status.isIn([0, 1]) & l.day.isBiggerOrEqualValue(today))
              ..orderBy([(l) => OrderingTerm.asc(l.day), (l) => OrderingTerm.asc(l.id)])
              ..limit(8))
            .get();
        final subs = await db.select(db.subjects).get();
        return [for (final l in logs) (l, subs.where((s) => s.id == l.subjectId).firstOrNull)];
      },
      builder: (context, rows) {
        if (rows.isEmpty) return const SizedBox.shrink();
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SectionHeader('Study plan', icon: '🗓️'),
          AppCard(
            child: Column(children: [
              for (final r in rows)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Container(width: 8, height: 8, decoration: BoxDecoration(color: Color(r.$2?.color ?? palette[0]), shape: BoxShape.circle)),
                  title: Text(r.$1.topic),
                  subtitle: Text('${r.$2?.name ?? ''} · ${relDay(r.$1.day)}', style: const TextStyle(color: kMuted)),
                  trailing: Pill(studyStatusLabels[r.$1.status.clamp(0, 3)], color: studyStatusColors[r.$1.status.clamp(0, 3)]),
                  onTap: r.$2 == null ? null : () => editStudyLog(context, r.$2!, log: r.$1),
                ),
            ]),
          ),
        ]);
      },
    );
  }
}
