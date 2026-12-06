import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../db/repo.dart';
import '../../theme.dart';
import '../../util/dates.dart';
import '../../widgets/common.dart';
import '../../widgets/task_tile.dart';
import '../important/important_screen.dart';

const _startHour = 5;
const _endHour = 24;
const _hourH = 64.0;
const _labelW = 52.0;
const _durations = [15, 30, 45, 60, 90, 120, 180];

class _Block {
  _Block({required this.start, required this.end, this.task, this.important});
  final int start; // minutes from midnight
  final int end;
  final Task? task;
  final ImportantItem? important;
  int col = 0;
  int cols = 1;
}

class _DayData {
  _DayData(this.scheduled, this.loose, this.important);
  final List<Task> scheduled;
  final List<Task> loose; // today's tasks without a time + undated inbox
  final List<ImportantItem> important;
}

Future<_DayData> _load(int day) async {
  final tasks = await db.tasksForDay(day);
  final inbox = await db.inboxTasks();
  final imp = await (db.select(db.importants)..where((i) => i.day.equals(day) & i.done.equals(false))).get();
  return _DayData(
    tasks.where((t) => parseTime(t.time) != null).toList(),
    [...tasks.where((t) => parseTime(t.time) == null && t.status != 2), ...inbox],
    imp,
  );
}

List<_Block> _layout(_DayData d) {
  final blocks = <_Block>[];
  for (final t in d.scheduled) {
    final tm = parseTime(t.time)!;
    final s = tm.$1 * 60 + tm.$2;
    blocks.add(_Block(start: s, end: s + (t.durationMin < 15 ? 30 : t.durationMin), task: t));
  }
  for (final i in d.important) {
    final tm = parseTime(i.time) ?? (9, 0);
    final s = tm.$1 * 60 + tm.$2;
    blocks.add(_Block(start: s, end: s + 30, important: i));
  }
  blocks.sort((a, b) => a.start.compareTo(b.start));
  // Place overlapping blocks side by side.
  var group = <_Block>[];
  var groupEnd = -1;
  void flush() {
    if (group.isEmpty) return;
    final colEnds = <int>[];
    for (final b in group) {
      var c = colEnds.indexWhere((e) => e <= b.start);
      if (c == -1) {
        colEnds.add(b.end);
        c = colEnds.length - 1;
      } else {
        colEnds[c] = b.end;
      }
      b.col = c;
    }
    for (final b in group) {
      b.cols = colEnds.length;
    }
    group = [];
  }

  for (final b in blocks) {
    if (group.isNotEmpty && b.start >= groupEnd) {
      flush();
      groupEnd = -1;
    }
    group.add(b);
    if (b.end > groupEnd) groupEnd = b.end;
  }
  flush();
  return blocks;
}

/// Bottom sheet to give a task a start time and length.
Future<void> scheduleSheet(BuildContext context, Task t, int day, {String? presetTime}) async {
  var time = t.time ?? presetTime ?? '09:00';
  var dur = t.durationMin;
  final res = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(18, 16, 18, 16 + MediaQuery.of(ctx).viewInsets.bottom),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t.title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            const FieldLabel('START TIME'),
            OutlinedButton.icon(
              icon: const Icon(Icons.schedule, size: 18),
              label: Text('${relDay(day)} · ${fmtTime(time)}'),
              onPressed: () async {
                final p = await pickTime(ctx, initial: time);
                if (p != null) setS(() => time = p);
              },
            ),
            const FieldLabel('HOW LONG'),
            Wrap(spacing: 6, runSpacing: 4, children: [
              for (final m in _durations) ChoiceChip(label: Text(fmtMinutes(m)), selected: dur == m, onSelected: (_) => setS(() => dur = m)),
            ]),
            const SizedBox(height: 16),
            Row(children: [
              if (t.time != null) TextButton(onPressed: () => Navigator.pop(ctx, 'clear'), child: const Text('Unschedule')),
              if (t.status != 2) TextButton(onPressed: () => Navigator.pop(ctx, 'done'), child: const Text('Mark done')),
              const Spacer(),
              FilledButton(onPressed: () => Navigator.pop(ctx, 'save'), child: const Text('Set time')),
            ]),
          ]),
        ),
      ),
    ),
  );
  if (res == 'save') {
    await db.scheduleTask(t, day, time, dur);
  } else if (res == 'clear') {
    await db.scheduleTask(t, day, null, dur);
  } else if (res == 'done') {
    await db.setTaskStatus(t, 2);
  }
}

class ScheduleScreen extends StatefulWidget {
  const ScheduleScreen({super.key});

  @override
  State<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends State<ScheduleScreen> {
  int _day = todayKey();
  late final ScrollController _scroll;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final off = ((now.hour - _startHour - 1).clamp(0, _endHour - _startHour)) * _hourH;
    _scroll = ScrollController(initialScrollOffset: off.toDouble());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _newAt(int minutes) async {
    final title = await promptText(context, 'New task at ${fmtTime(timeStr(minutes ~/ 60, minutes % 60))}', hint: 'What will you do?');
    if (title == null || title.isEmpty) return;
    await db.addTask(title: title, day: _day, time: timeStr(minutes ~/ 60, minutes % 60));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Daily schedule'),
        actions: [
          IconButton(tooltip: 'Important', icon: const Icon(Icons.alarm), onPressed: () => go(context, const ImportantScreen())),
        ],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(children: [
            IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => setState(() => _day = addDays(_day, -1))),
            Expanded(
              child: TextButton(
                onPressed: () async {
                  final p = await pickDay(context, initial: _day);
                  if (p != null) setState(() => _day = p);
                },
                child: Text('${relDay(_day)} · ${fmtDay(_day, 'd MMM')}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ),
            ),
            IconButton(icon: const Icon(Icons.chevron_right), onPressed: () => setState(() => _day = addDays(_day, 1))),
          ]),
        ),
        Expanded(
          child: Live<_DayData>(
            key: ValueKey(_day),
            load: () => _load(_day),
            builder: (context, d) {
              final blocks = _layout(d);
              final isToday = _day == todayKey();
              return ListView(controller: _scroll, padding: const EdgeInsets.only(bottom: 40), children: [
                if (d.loose.isNotEmpty) _Tray(d.loose, _day),
                const SizedBox(height: 6),
                SizedBox(
                  height: (_endHour - _startHour) * _hourH,
                  child: LayoutBuilder(builder: (context, c) {
                    final w = c.maxWidth - _labelW - 12;
                    return Stack(children: [
                      for (var h = _startHour; h < _endHour; h++)
                        Positioned(
                          top: (h - _startHour) * _hourH,
                          left: 0,
                          right: 0,
                          height: _hourH,
                          child: InkWell(
                            onTap: () => _newAt(h * 60),
                            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              SizedBox(
                                width: _labelW,
                                child: Padding(
                                  padding: const EdgeInsets.only(left: 10, top: 2),
                                  child: Text(fmtTime(timeStr(h, 0)), style: const TextStyle(color: kMuted, fontSize: 11)),
                                ),
                              ),
                              const Expanded(child: Divider(height: 1, color: kBorder)),
                            ]),
                          ),
                        ),
                      for (final b in blocks) _blockWidget(context, b, w),
                      if (isToday) _nowLine(),
                    ]);
                  }),
                ),
              ]);
            },
          ),
        ),
      ]),
    );
  }

  Widget _nowLine() {
    final n = DateTime.now();
    final top = ((n.hour * 60 + n.minute) / 60 - _startHour) * _hourH;
    if (top < 0 || top > (_endHour - _startHour) * _hourH) return const SizedBox.shrink();
    return Positioned(
      top: top,
      left: _labelW - 6,
      right: 0,
      child: Row(children: [
        Container(width: 8, height: 8, decoration: const BoxDecoration(color: kRed, shape: BoxShape.circle)),
        const Expanded(child: Divider(height: 1, thickness: 1.5, color: kRed)),
      ]),
    );
  }

  Widget _blockWidget(BuildContext context, _Block b, double w) {
    final top = (b.start / 60 - _startHour) * _hourH;
    final height = ((b.end - b.start) / 60 * _hourH).clamp(34.0, 2000.0);
    if (top + height < 0 || top > (_endHour - _startHour) * _hourH) return const SizedBox.shrink();
    final colW = w / b.cols;
    final t = b.task;
    final imp = b.important;
    final color = imp != null ? kRed : (t!.status == 2 ? kGreen : priorityColors[t.priority]);
    final label = imp != null ? '⏰ ${imp.title}' : t!.title;
    final sub = imp != null ? fmtTime(imp.time) : '${fmtTime(t!.time)} · ${fmtMinutes(t.durationMin)}';
    return Positioned(
      top: top,
      left: _labelW + colW * b.col,
      width: colW - 3,
      height: height - 2,
      child: GestureDetector(
        onTap: () {
          if (imp != null) {
            editImportant(context, item: imp);
          } else {
            scheduleSheet(context, t!, _day);
          }
        },
        onLongPress: t == null ? null : () => showTaskMenu(context, t),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: color.withOpacity(0.22),
            border: Border(left: BorderSide(color: color, width: 3)),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, decoration: t != null && t.status == 2 ? TextDecoration.lineThrough : null)),
            if (height > 44) Text(sub, style: const TextStyle(color: kMuted, fontSize: 11)),
          ]),
        ),
      ),
    );
  }
}

/// Tasks waiting for a time slot. Tap one to place it on the timeline.
class _Tray extends StatelessWidget {
  const _Tray(this.tasks, this.day);
  final List<Task> tasks;
  final int day;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 0),
      child: AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('To schedule · ${tasks.length}', style: const TextStyle(fontWeight: FontWeight.w700)),
          const Text('Tap a task to pick its time. Tap an empty hour below to add a new one.', style: TextStyle(color: kMuted, fontSize: 12)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final t in tasks.take(20))
              ActionChip(
                avatar: t.day == null ? const Icon(Icons.inbox, size: 14) : null,
                label: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                onPressed: () => scheduleSheet(context, t, day),
              ),
          ]),
        ]),
      ),
    );
  }
}
