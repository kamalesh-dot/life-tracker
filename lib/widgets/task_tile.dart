import 'package:flutter/material.dart';

import '../app_state.dart';
import '../db/repo.dart';
import '../screens/today/task_edit.dart';
import '../theme.dart';
import '../util/dates.dart';
import 'common.dart';

const statusColors = [kMuted, kYellow, kGreen];
const priorityColors = [kMuted, kBlue, kOrange, kRed];

class TaskTile extends StatelessWidget {
  const TaskTile(this.task, {super.key, this.showDate = false});
  final Task task;
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    final t = task;
    final done = t.status == 2;
    return InkWell(
      onTap: () => go(context, TaskEditScreen(task: t)),
      onLongPress: () => showTaskMenu(context, t),
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          Checkbox(value: done, onChanged: (v) => db.setTaskStatus(t, v == true ? 2 : 0)),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t.title,
                  style: TextStyle(
                    decoration: done ? TextDecoration.lineThrough : null,
                    color: done ? kMuted : kText,
                    fontWeight: FontWeight.w500,
                  )),
              if (showDate || t.time != null || t.recurringId != null || t.notes.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    [
                      if (showDate && t.day != null) relDay(t.day!),
                      if (t.time != null) fmtTime(t.time),
                      if (t.recurringId != null) '↻',
                      if (t.notes.isNotEmpty) t.notes.split('\n').first,
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: kMuted, fontSize: 12),
                  ),
                ),
            ]),
          ),
          if (t.priority >= 2) Padding(padding: const EdgeInsets.only(right: 6), child: Icon(Icons.flag, size: 16, color: priorityColors[t.priority])),
          Pill(taskStatusLabels[t.status], color: statusColors[t.status], onTap: () => db.setTaskStatus(t, (t.status + 1) % 3)),
          const SizedBox(width: 4),
        ]),
      ),
    );
  }
}

Future<void> showTaskMenu(BuildContext context, Task t) async {
  final today = todayKey();
  final r = await showModalBottomSheet<String>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(title: Text(t.title, style: const TextStyle(fontWeight: FontWeight.w700))),
        for (var s = 0; s < 3; s++)
          ListTile(
            leading: Icon(Icons.circle, color: statusColors[s], size: 14),
            title: Text(taskStatusLabels[s]),
            trailing: t.status == s ? const Icon(Icons.check, color: kOrange) : null,
            onTap: () => Navigator.pop(ctx, 's$s'),
          ),
        const Divider(),
        ListTile(leading: const Icon(Icons.today), title: const Text('Move to today'), onTap: () => Navigator.pop(ctx, 'today')),
        ListTile(leading: const Icon(Icons.next_plan_outlined), title: const Text('Move to tomorrow'), onTap: () => Navigator.pop(ctx, 'tomorrow')),
        ListTile(leading: const Icon(Icons.event), title: const Text('Reschedule…'), onTap: () => Navigator.pop(ctx, 'pick')),
        ListTile(leading: const Icon(Icons.delete_outline, color: kRed), title: const Text('Delete'), onTap: () => Navigator.pop(ctx, 'delete')),
      ]),
    ),
  );
  if (r == null) return;
  if (r.startsWith('s')) {
    await db.setTaskStatus(t, int.parse(r.substring(1)));
  } else if (r == 'today') {
    await db.moveTask(t, today);
  } else if (r == 'tomorrow') {
    await db.moveTask(t, addDays(today, 1));
  } else if (r == 'pick') {
    final d = await pickDay(context, initial: t.day);
    if (d != null) await db.moveTask(t, d);
  } else if (r == 'delete') {
    await db.deleteTask(t);
  }
}
