import 'package:flutter/material.dart';

import '../app_state.dart';
import '../db/repo.dart';
import '../theme.dart';
import 'common.dart';

/// One-tap habit check-off row. Long-press to enter an exact count/duration.
class HabitCheckTile extends StatelessWidget {
  const HabitCheckTile({super.key, required this.habit, required this.day, this.log, this.onOpen, this.streak});
  final Habit habit;
  final int day;
  final HabitLog? log;
  final VoidCallback? onOpen;
  final int? streak;

  @override
  Widget build(BuildContext context) {
    final h = habit;
    final done = log?.done ?? false;
    final value = log?.value ?? 0;
    final color = Color(h.color);
    String? progress;
    if (h.unit == 'times') progress = '$value / ${h.target}';
    if (h.unit == 'min') progress = '${value}m / ${h.target}m';

    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onOpen,
      onLongPress: () => editHabitValue(context, h, day, value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        child: Row(children: [
          Text(h.icon, style: const TextStyle(fontSize: 22)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(h.name, style: TextStyle(fontWeight: FontWeight.w500, color: done ? kMuted : kText)),
              if (progress != null || (streak ?? 0) > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Row(children: [
                    if (progress != null) Text(progress, style: const TextStyle(color: kMuted, fontSize: 12)),
                    if (progress != null && (streak ?? 0) > 0) const Text('  ·  ', style: TextStyle(color: kMuted, fontSize: 12)),
                    if ((streak ?? 0) > 0) Text('🔥 $streak', style: const TextStyle(color: kMuted, fontSize: 12)),
                  ]),
                ),
              if (h.unit == 'times' && h.target > 1)
                Padding(padding: const EdgeInsets.only(top: 4, right: 12), child: Bar(value / h.target, color: color, height: 4)),
            ]),
          ),
          GestureDetector(
            onTap: () => db.tapHabit(h, day, log),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: done ? color : Colors.transparent,
                border: Border.all(color: done ? color : kMuted, width: 2),
              ),
              child: done
                  ? const Icon(Icons.check, color: Colors.black, size: 22)
                  : (h.unit == 'times' ? const Icon(Icons.add, color: kMuted, size: 20) : null),
            ),
          ),
        ]),
      ),
    );
  }
}

Future<void> editHabitValue(BuildContext context, Habit h, int day, int current) async {
  if (h.unit.isEmpty) {
    await db.tapHabit(h, day, null);
    return;
  }
  final r = await promptText(context, h.unit == 'min' ? 'Minutes for ${h.name}' : 'Count for ${h.name}',
      initial: '$current', number: true);
  if (r == null) return;
  final v = double.tryParse(r)?.round();
  if (v != null) await db.setHabitValue(h, day, v);
}
