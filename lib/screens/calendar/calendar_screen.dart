import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../db/repo.dart';
import '../../theme.dart';
import '../../util/dates.dart';
import '../../widgets/common.dart';
import '../../widgets/task_tile.dart';
import '../today/task_edit.dart';
import 'day_screen.dart';

class _CalData {
  _CalData(this.records, this.tasks);
  final Map<int, DayRecord> records;
  final List<Task> tasks;
}

enum _View { calendar, table, board }

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  int _month = currentMonthKey();
  _View _view = _View.calendar;

  Future<_CalData> _load() async {
    final from = monthFirstDay(_month), to = monthLastDay(_month);
    return _CalData(await db.dayRecords(from, to), await db.tasksInRange(from, to));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Calendar'),
        actions: [MonthSwitcher(month: _month, onChanged: (m) => setState(() => _month = m))],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => go(context, TaskEditScreen(initialDay: _month == currentMonthKey() ? todayKey() : monthFirstDay(_month))),
        child: const Icon(Icons.add),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: SegmentedButton<_View>(
            segments: const [
              ButtonSegment(value: _View.calendar, icon: Icon(Icons.calendar_view_month, size: 18), label: Text('Calendar')),
              ButtonSegment(value: _View.table, icon: Icon(Icons.table_rows_outlined, size: 18), label: Text('Table')),
              ButtonSegment(value: _View.board, icon: Icon(Icons.view_kanban_outlined, size: 18), label: Text('Board')),
            ],
            selected: {_view},
            showSelectedIcon: false,
            onSelectionChanged: (s) => setState(() => _view = s.first),
          ),
        ),
        Expanded(
          child: Live<_CalData>(
            deps: _month,
            load: _load,
            builder: (context, d) => switch (_view) {
              _View.calendar => _MonthGrid(month: _month, data: d),
              _View.table => _TableView(data: d),
              _View.board => _BoardView(data: d),
            },
          ),
        ),
      ]),
    );
  }
}

Color? _dotColor(DayRecord? r, int day) {
  if (r == null || r.dueCount == 0) return null;
  final today = todayKey();
  if (r.score >= 100) return kGreen;
  if (r.score > 0) return kOrange;
  return day < today ? kRed : null; // missed
}

class _MonthGrid extends StatelessWidget {
  const _MonthGrid({required this.month, required this.data});
  final int month;
  final _CalData data;

  @override
  Widget build(BuildContext context) {
    final first = monthFirstDay(month);
    final lead = weekdayOf(first) - 1;
    final count = daysInMonth(month);
    final today = todayKey();
    final cells = lead + count;
    final rows = (cells / 7).ceil();
    final monthTasks = <int, int>{};
    for (final t in data.tasks) {
      if (t.day != null) monthTasks[t.day!] = (monthTasks[t.day!] ?? 0) + 1;
    }
    return ListView(padding: const EdgeInsets.fromLTRB(10, 4, 10, 100), children: [
      Row(children: [
        for (final l in weekdayShort) Expanded(child: Center(child: Text(l, style: const TextStyle(color: kMuted, fontSize: 12)))),
      ]),
      const SizedBox(height: 6),
      for (var r = 0; r < rows; r++)
        Row(children: [
          for (var c = 0; c < 7; c++)
            Expanded(
              child: Builder(builder: (context) {
                final i = r * 7 + c - lead;
                if (i < 0 || i >= count) return const SizedBox(height: 62);
                final day = first + i;
                final rec = data.records[day];
                final dot = _dotColor(rec, day);
                final isToday = day == today;
                return GestureDetector(
                  onTap: () => go(context, DayScreen(day: day)),
                  child: Container(
                    height: 62,
                    margin: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      color: isToday ? kOrange.withOpacity(0.14) : kCard,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: isToday ? kOrange : kBorder),
                    ),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Text('${i + 1}', style: TextStyle(fontWeight: isToday ? FontWeight.w800 : FontWeight.w500, color: isToday ? kOrange : kText)),
                      const SizedBox(height: 5),
                      Container(
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(shape: BoxShape.circle, color: dot ?? Colors.transparent),
                      ),
                      if (monthTasks[day] != null)
                        Padding(padding: const EdgeInsets.only(top: 2), child: Text('${monthTasks[day]} ☑', style: const TextStyle(color: kMuted, fontSize: 9))),
                    ]),
                  ),
                );
              }),
            ),
        ]),
      const SizedBox(height: 14),
      const Wrap(spacing: 16, runSpacing: 6, alignment: WrapAlignment.center, children: [
        _Legend(kGreen, 'All done'),
        _Legend(kOrange, 'Partial'),
        _Legend(kRed, 'Missed'),
      ]),
    ]);
  }
}

class _Legend extends StatelessWidget {
  const _Legend(this.color, this.label);
  final Color color;
  final String label;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(color: kMuted, fontSize: 12)),
      ]);
}

class _TableView extends StatelessWidget {
  const _TableView({required this.data});
  final _CalData data;

  @override
  Widget build(BuildContext context) {
    if (data.tasks.isEmpty) return const EmptyState('No tasks this month.', icon: '🗒️');
    return ListView(padding: const EdgeInsets.only(bottom: 100), children: [
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          headingRowHeight: 40,
          dataRowMinHeight: 44,
          columns: const [
            DataColumn(label: Text('Date')),
            DataColumn(label: Text('Task')),
            DataColumn(label: Text('Time')),
            DataColumn(label: Text('Priority')),
            DataColumn(label: Text('Status')),
          ],
          rows: [
            for (final t in data.tasks)
              DataRow(
                onSelectChanged: (_) => go(context, TaskEditScreen(task: t)),
                cells: [
                  DataCell(Text(fmtDay(t.day!, 'd MMM'))),
                  DataCell(ConstrainedBox(constraints: const BoxConstraints(maxWidth: 180), child: Text(t.title, overflow: TextOverflow.ellipsis))),
                  DataCell(Text(fmtTime(t.time))),
                  DataCell(Text(priorityLabels[t.priority], style: TextStyle(color: priorityColors[t.priority]))),
                  DataCell(Pill(taskStatusLabels[t.status], color: statusColors[t.status], onTap: () => db.setTaskStatus(t, (t.status + 1) % 3))),
                ],
              ),
          ],
        ),
      ),
    ]);
  }
}

class _BoardView extends StatelessWidget {
  const _BoardView({required this.data});
  final _CalData data;

  @override
  Widget build(BuildContext context) {
    return ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(14, 6, 14, 100), children: [
      for (var s = 0; s < 3; s++)
        Container(
          width: 270,
          margin: const EdgeInsets.only(right: 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 8, left: 4),
              child: Row(children: [
                Container(width: 10, height: 10, decoration: BoxDecoration(color: statusColors[s], shape: BoxShape.circle)),
                const SizedBox(width: 8),
                Text('${taskStatusLabels[s]} · ${data.tasks.where((t) => t.status == s).length}', style: const TextStyle(fontWeight: FontWeight.w700)),
              ]),
            ),
            Expanded(
              child: ListView(children: [
                for (final t in data.tasks.where((t) => t.status == s))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: AppCard(
                      onTap: () => go(context, TaskEditScreen(task: t)),
                      padding: const EdgeInsets.fromLTRB(12, 10, 4, 6),
                      child: Row(children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(t.title, style: const TextStyle(fontWeight: FontWeight.w500)),
                            const SizedBox(height: 3),
                            Text('${fmtDay(t.day!, 'd MMM')}${t.time != null ? ' · ${fmtTime(t.time)}' : ''}', style: const TextStyle(color: kMuted, fontSize: 12)),
                          ]),
                        ),
                        PopupMenuButton<int>(
                          icon: const Icon(Icons.more_vert, size: 18),
                          onSelected: (v) => db.setTaskStatus(t, v),
                          itemBuilder: (_) => [for (var i = 0; i < 3; i++) PopupMenuItem(value: i, child: Text('Move to ${taskStatusLabels[i]}'))],
                        ),
                      ]),
                    ),
                  ),
              ]),
            ),
          ]),
        ),
    ]);
  }
}
