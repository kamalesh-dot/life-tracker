import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../db/repo.dart';
import '../../theme.dart';
import '../../util/dates.dart';
import '../../widgets/common.dart';
import '../today/task_edit.dart' show WeekdayPicker;

class HabitEditScreen extends StatefulWidget {
  const HabitEditScreen({super.key, this.habit, this.kind = 'habit'});
  final Habit? habit;
  final String kind;

  @override
  State<HabitEditScreen> createState() => _HabitEditScreenState();
}

class _HabitEditScreenState extends State<HabitEditScreen> {
  late final TextEditingController _name;
  late String _icon;
  late String _kind;
  late String _schedule;
  late Set<int> _days;
  late int _weekly;
  late String _unit;
  late int _target;
  String? _reminder;
  late int _color;

  @override
  void initState() {
    super.initState();
    final h = widget.habit;
    _name = TextEditingController(text: h?.name ?? '');
    _icon = h?.icon ?? '✅';
    _kind = h?.kind ?? widget.kind;
    _schedule = h?.schedule ?? (widget.kind == 'sunday' ? 'days' : 'daily');
    _days = h != null ? parseDays(h.days) : (widget.kind == 'sunday' ? {7} : {1, 3, 5});
    _weekly = h?.weeklyTarget ?? 3;
    _unit = h?.unit ?? '';
    _target = h?.target ?? 1;
    _reminder = h?.reminder;
    _color = h?.color ?? 0xFFFF8A3D;
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      toast(context, 'Name the habit');
      return;
    }
    if (_schedule == 'days' && _days.isEmpty) {
      toast(context, 'Pick at least one day');
      return;
    }
    final c = HabitsCompanion(
      name: Value(name),
      icon: Value(_icon),
      kind: Value(_kind),
      schedule: Value(_schedule),
      days: Value(joinDays(_days)),
      weeklyTarget: Value(_weekly),
      unit: Value(_unit),
      target: Value(_unit.isEmpty ? 1 : _target),
      reminder: Value(_reminder),
      color: Value(_color),
    );
    if (widget.habit == null) {
      await db.into(db.habits).insert(c.copyWith(startDay: Value(todayKey())));
    } else {
      await (db.update(db.habits)..where((x) => x.id.equals(widget.habit!.id))).write(c);
    }
    await db.recomputeDay(todayKey());
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.habit == null ? 'New habit' : 'Edit habit'),
        actions: [TextButton(onPressed: _save, child: const Text('Save'))],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Row(children: [
          GestureDetector(
            onTap: () async {
              final e = await pickEmoji(context);
              if (e != null) setState(() => _icon = e);
            },
            child: Container(
              width: 56,
              height: 56,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(14), border: Border.all(color: kBorder)),
              child: Text(_icon, style: const TextStyle(fontSize: 28)),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: _name,
              autofocus: widget.habit == null,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(hintText: 'Habit name'),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: () async {
              final c = await pickColor(context, _color);
              if (c != null) setState(() => _color = c);
            },
            child: CircleAvatar(radius: 16, backgroundColor: Color(_color)),
          ),
        ]),
        const FieldLabel('LIST'),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'habit', label: Text('Habits')),
            ButtonSegment(value: 'selfcare', label: Text('Selfcare')),
            ButtonSegment(value: 'sunday', label: Text('Sunday')),
          ],
          selected: {_kind},
          showSelectedIcon: false,
          onSelectionChanged: (s) => setState(() {
            _kind = s.first;
            if (_kind == 'sunday') {
              _schedule = 'days';
              _days = {7};
            }
          }),
        ),
        const FieldLabel('SCHEDULE'),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'daily', label: Text('Every day')),
            ButtonSegment(value: 'days', label: Text('Specific days')),
            ButtonSegment(value: 'weekly', label: Text('X / week')),
          ],
          selected: {_schedule},
          showSelectedIcon: false,
          onSelectionChanged: (s) => setState(() => _schedule = s.first),
        ),
        if (_schedule == 'days') Padding(padding: const EdgeInsets.only(top: 12), child: WeekdayPicker(selected: _days, onChanged: (d) => setState(() => _days = d))),
        if (_schedule == 'weekly')
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(children: [
              const Text('Times per week'),
              const Spacer(),
              IconButton(onPressed: _weekly > 1 ? () => setState(() => _weekly--) : null, icon: const Icon(Icons.remove)),
              Text('$_weekly', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              IconButton(onPressed: _weekly < 7 ? () => setState(() => _weekly++) : null, icon: const Icon(Icons.add)),
            ]),
          ),
        const FieldLabel('TRACK AS'),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: '', label: Text('Check')),
            ButtonSegment(value: 'times', label: Text('Count')),
            ButtonSegment(value: 'min', label: Text('Duration')),
          ],
          selected: {_unit},
          showSelectedIcon: false,
          onSelectionChanged: (s) => setState(() {
            _unit = s.first;
            if (_unit == 'min' && _target < 5) _target = 20;
            if (_unit == 'times' && _target < 2) _target = 8;
          }),
        ),
        if (_unit.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(children: [
              Text(_unit == 'min' ? 'Daily target (minutes)' : 'Daily target (count)'),
              const Spacer(),
              IconButton(onPressed: _target > 1 ? () => setState(() => _target -= _unit == 'min' ? 5 : 1) : null, icon: const Icon(Icons.remove)),
              Text('$_target', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              IconButton(onPressed: () => setState(() => _target += _unit == 'min' ? 5 : 1), icon: const Icon(Icons.add)),
            ]),
          ),
        const FieldLabel('REMINDER'),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.notifications_outlined),
          title: Text(_reminder == null ? 'No reminder' : 'Remind at ${fmtTime(_reminder)}'),
          trailing: _reminder == null ? null : IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => _reminder = null)),
          onTap: () async {
            final t = await pickTime(context, initial: _reminder);
            if (t != null) setState(() => _reminder = t);
          },
        ),
        if (widget.habit != null) ...[
          const Divider(height: 32),
          OutlinedButton.icon(
            icon: Icon(widget.habit!.archived ? Icons.unarchive_outlined : Icons.archive_outlined),
            label: Text(widget.habit!.archived ? 'Restore habit' : 'Archive habit'),
            onPressed: () async {
              await (db.update(db.habits)..where((x) => x.id.equals(widget.habit!.id)))
                  .write(HabitsCompanion(archived: Value(!widget.habit!.archived)));
              await db.recomputeDay(todayKey());
              if (mounted) Navigator.pop(context);
            },
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: kRed),
            icon: const Icon(Icons.delete_outline),
            label: const Text('Delete habit and its history'),
            onPressed: () async {
              if (await confirm(context, 'Delete "${widget.habit!.name}" and all its check-ins?')) {
                await db.deleteHabit(widget.habit!);
                if (mounted) Navigator.of(context)..pop()..pop();
              }
            },
          ),
        ],
      ]),
    );
  }
}
