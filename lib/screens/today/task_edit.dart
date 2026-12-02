import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../db/repo.dart';
import '../../theme.dart';
import '../../util/dates.dart';
import '../../widgets/common.dart';

class TaskEditScreen extends StatefulWidget {
  const TaskEditScreen({super.key, this.task, this.initialDay});
  final Task? task;
  final int? initialDay;

  @override
  State<TaskEditScreen> createState() => _TaskEditScreenState();
}

class _TaskEditScreenState extends State<TaskEditScreen> {
  late final TextEditingController _title;
  late final TextEditingController _notes;
  int? _day;
  String? _time;
  int _priority = 1;
  int _status = 0;
  String _repeat = 'none'; // none | daily | weekly | days
  Set<int> _days = {};
  RecurringTask? _rule;

  bool get _isNew => widget.task == null;

  @override
  void initState() {
    super.initState();
    final t = widget.task;
    _title = TextEditingController(text: t?.title ?? '');
    _notes = TextEditingController(text: t?.notes ?? '');
    _day = t != null ? t.day : (widget.initialDay ?? todayKey());
    _time = t?.time;
    _priority = t?.priority ?? 1;
    _status = t?.status ?? 0;
    if (t?.recurringId != null) _loadRule(t!.recurringId!);
  }

  Future<void> _loadRule(int id) async {
    final r = await (db.select(db.recurringTasks)..where((x) => x.id.equals(id))).getSingleOrNull();
    if (r != null && mounted) {
      setState(() {
        _rule = r;
        _repeat = r.active ? r.rule : 'none';
        _days = parseDays(r.days);
      });
    }
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      toast(context, 'Give the task a title');
      return;
    }
    if (_repeat == 'days' && _days.isEmpty) {
      toast(context, 'Pick at least one weekday');
      return;
    }
    final notes = _notes.text.trim();
    if (_isNew) {
      if (_repeat == 'none') {
        await db.addTask(title: title, notes: notes, day: _day, time: _time, priority: _priority, status: _status);
      } else {
        final start = _day ?? todayKey();
        await db.into(db.recurringTasks).insert(RecurringTasksCompanion.insert(
              title: title,
              notes: Value(notes),
              priority: Value(_priority),
              time: Value(_time),
              rule: Value(_repeat),
              days: Value(joinDays(_days)),
              startDay: Value(start),
            ));
        await db.generateRecurring();
      }
    } else {
      final t = widget.task!;
      await db.saveTask(t, title: title, notes: notes, day: _day, time: _time, priority: _priority, status: _status);
      if (_rule != null) {
        // Apply edits to the whole series.
        await (db.update(db.recurringTasks)..where((x) => x.id.equals(_rule!.id))).write(RecurringTasksCompanion(
          title: Value(title),
          notes: Value(notes),
          priority: Value(_priority),
          time: Value(_time),
          active: Value(_repeat != 'none'),
          rule: _repeat == 'none' ? const Value.absent() : Value(_repeat),
          days: Value(joinDays(_days)),
        ));
        await db.clearFutureInstances(_rule!.id);
        await db.generateRecurring();
      }
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isNew ? 'New task' : 'Edit task'),
        actions: [
          if (!_isNew)
            IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                if (await confirm(context, 'Delete this task?')) {
                  await db.deleteTask(widget.task!);
                  if (mounted) Navigator.pop(context);
                }
              },
            ),
          TextButton(onPressed: _save, child: const Text('Save')),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(
          controller: _title,
          autofocus: _isNew,
          textCapitalization: TextCapitalization.sentences,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          decoration: const InputDecoration(hintText: 'Task title'),
        ),
        const FieldLabel('WHEN'),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              icon: const Icon(Icons.event, size: 18),
              label: Text(_day == null ? 'No date (inbox)' : relDay(_day!)),
              onPressed: () async {
                final d = await pickDay(context, initial: _day);
                if (d != null) setState(() => _day = d);
              },
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton.icon(
              icon: const Icon(Icons.schedule, size: 18),
              label: Text(_time == null ? 'Any time' : fmtTime(_time)),
              onPressed: () async {
                final t = await pickTime(context, initial: _time);
                if (t != null) setState(() => _time = t);
              },
            ),
          ),
        ]),
        Wrap(spacing: 8, children: [
          if (_day != null) ActionChip(label: const Text('Clear date'), onPressed: () => setState(() => _day = null)),
          if (_time != null) ActionChip(label: const Text('Clear time'), onPressed: () => setState(() => _time = null)),
          ActionChip(label: const Text('Today'), onPressed: () => setState(() => _day = todayKey())),
          ActionChip(label: const Text('Tomorrow'), onPressed: () => setState(() => _day = addDays(todayKey(), 1))),
        ]),
        const FieldLabel('PRIORITY'),
        SegmentedButton<int>(
          segments: [for (var i = 0; i < 4; i++) ButtonSegment(value: i, label: Text(priorityLabels[i]))],
          selected: {_priority},
          showSelectedIcon: false,
          onSelectionChanged: (s) => setState(() => _priority = s.first),
        ),
        const FieldLabel('STATUS'),
        SegmentedButton<int>(
          segments: [for (var i = 0; i < 3; i++) ButtonSegment(value: i, label: Text(taskStatusLabels[i]))],
          selected: {_status},
          showSelectedIcon: false,
          onSelectionChanged: (s) => setState(() => _status = s.first),
        ),
        const FieldLabel('REPEAT'),
        if (!_isNew && _rule == null)
          const Text('One-off task. Create a new task to set up a repeating one.', style: TextStyle(color: kMuted))
        else ...[
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'none', label: Text('None')),
              ButtonSegment(value: 'daily', label: Text('Daily')),
              ButtonSegment(value: 'weekly', label: Text('Weekly')),
              ButtonSegment(value: 'days', label: Text('Custom')),
            ],
            selected: {_repeat},
            showSelectedIcon: false,
            onSelectionChanged: (s) => setState(() => _repeat = s.first),
          ),
          if (_repeat == 'days')
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: WeekdayPicker(selected: _days, onChanged: (d) => setState(() => _days = d)),
            ),
          if (_repeat == 'weekly' && _day != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Repeats every ${weekdayShort[weekdayOf(_day!) - 1]}', style: const TextStyle(color: kMuted)),
            ),
          if (_rule != null)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('Changes apply to upcoming tasks in this series. Choose None to stop repeating.',
                  style: TextStyle(color: kMuted, fontSize: 12)),
            ),
        ],
        const FieldLabel('NOTES'),
        TextField(
          controller: _notes,
          minLines: 3,
          maxLines: 10,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Add details…'),
        ),
        const SizedBox(height: 40),
      ]),
    );
  }
}

class WeekdayPicker extends StatelessWidget {
  const WeekdayPicker({super.key, required this.selected, required this.onChanged});
  final Set<int> selected;
  final ValueChanged<Set<int>> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (var d = 1; d <= 7; d++)
          GestureDetector(
            onTap: () {
              final s = {...selected};
              s.contains(d) ? s.remove(d) : s.add(d);
              onChanged(s);
            },
            child: CircleAvatar(
              radius: 19,
              backgroundColor: selected.contains(d) ? kOrange : kCard,
              child: Text(weekdayLetter[d - 1],
                  style: TextStyle(color: selected.contains(d) ? Colors.black : kText, fontWeight: FontWeight.w600)),
            ),
          ),
      ],
    );
  }
}
