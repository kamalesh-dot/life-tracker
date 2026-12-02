import 'package:drift/drift.dart' show Value, OrderingTerm;
import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../db/repo.dart';
import '../../theme.dart';
import '../../util/dates.dart';
import '../../widgets/common.dart';

class _HobbyRow {
  _HobbyRow(this.hobby, this.weekMin, this.totalMin, this.lastDay);
  final Hobby hobby;
  final int weekMin;
  final int totalMin;
  final int? lastDay;
}

class HobbiesScreen extends StatelessWidget {
  const HobbiesScreen({super.key});

  Future<List<_HobbyRow>> _load() async {
    final hobbies = await (db.select(db.hobbies)..where((h) => h.archived.equals(false))).get();
    final logs = await db.select(db.hobbyLogs).get();
    final ws = weekStart(todayKey());
    return [
      for (final h in hobbies)
        () {
          final mine = logs.where((l) => l.hobbyId == h.id).toList();
          final week = mine.where((l) => l.day >= ws).fold<int>(0, (a, l) => a + l.minutes);
          final total = mine.fold<int>(0, (a, l) => a + l.minutes);
          final last = mine.isEmpty ? null : mine.map((l) => l.day).reduce((a, b) => a > b ? a : b);
          return _HobbyRow(h, week, total, last);
        }(),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Hobbies')),
      floatingActionButton: FloatingActionButton(onPressed: () => editHobby(context, null), child: const Icon(Icons.add)),
      body: Live<List<_HobbyRow>>(
        load: _load,
        builder: (context, rows) => rows.isEmpty
            ? const EmptyState('Add a hobby to start logging time.', icon: '🎨')
            : ListView(padding: const EdgeInsets.fromLTRB(14, 0, 14, 90), children: [
                for (final r in rows)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: AppCard(
                      onTap: () => go(context, HobbyDetailScreen(hobbyId: r.hobby.id)),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Text(r.hobby.icon, style: const TextStyle(fontSize: 26)),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(r.hobby.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                              Text(r.hobby.goal.isEmpty ? 'Total ${fmtMinutes(r.totalMin)}' : r.hobby.goal,
                                  style: const TextStyle(color: kMuted, fontSize: 12), maxLines: 1, overflow: TextOverflow.ellipsis),
                            ]),
                          ),
                          IconButton(
                            icon: const Icon(Icons.add_circle_outline, color: kOrange),
                            onPressed: () => logHobby(context, r.hobby),
                          ),
                        ]),
                        const SizedBox(height: 10),
                        Bar(r.hobby.weeklyTargetMin == 0 ? 0 : r.weekMin / r.hobby.weeklyTargetMin),
                        const SizedBox(height: 4),
                        Text(
                          'This week ${fmtMinutes(r.weekMin)} / ${fmtMinutes(r.hobby.weeklyTargetMin)}'
                          '${r.lastDay != null ? ' · last ${relDay(r.lastDay!)}' : ''}',
                          style: const TextStyle(color: kMuted, fontSize: 12),
                        ),
                      ]),
                    ),
                  ),
              ]),
      ),
    );
  }
}

Future<void> editHobby(BuildContext context, Hobby? h) async {
  final name = TextEditingController(text: h?.name ?? '');
  final goal = TextEditingController(text: h?.goal ?? '');
  final target = TextEditingController(text: '${h?.weeklyTargetMin ?? 120}');
  var icon = h?.icon ?? '🎨';
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => AlertDialog(
        title: Text(h == null ? 'New hobby' : 'Edit hobby'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              InkWell(
                onTap: () async {
                  final e = await pickEmoji(ctx);
                  if (e != null) setS(() => icon = e);
                },
                child: Padding(padding: const EdgeInsets.all(8), child: Text(icon, style: const TextStyle(fontSize: 28))),
              ),
              const SizedBox(width: 8),
              Expanded(child: TextField(controller: name, autofocus: h == null, decoration: const InputDecoration(hintText: 'Name'))),
            ]),
            const SizedBox(height: 10),
            TextField(controller: goal, decoration: const InputDecoration(hintText: 'Goal (e.g. Play 5 songs by June)')),
            const SizedBox(height: 10),
            TextField(
              controller: target,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Weekly target (minutes)'),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    ),
  );
  if (ok != true || name.text.trim().isEmpty) return;
  final c = HobbiesCompanion(
    name: Value(name.text.trim()),
    icon: Value(icon),
    goal: Value(goal.text.trim()),
    weeklyTargetMin: Value(int.tryParse(target.text) ?? 120),
  );
  if (h == null) {
    await db.into(db.hobbies).insert(c);
  } else {
    await (db.update(db.hobbies)..where((x) => x.id.equals(h.id))).write(c);
  }
}

Future<void> logHobby(BuildContext context, Hobby h, {HobbyLog? existing}) async {
  final minutes = TextEditingController(text: existing != null ? '${existing.minutes}' : '30');
  final note = TextEditingController(text: existing?.note ?? '');
  var day = existing?.day ?? todayKey();
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => AlertDialog(
        title: Text('${h.icon} Log ${h.name}'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: minutes, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Minutes')),
          const SizedBox(height: 10),
          TextField(controller: note, minLines: 2, maxLines: 5, decoration: const InputDecoration(hintText: 'Progress note')),
          const SizedBox(height: 6),
          TextButton.icon(
            icon: const Icon(Icons.event, size: 18),
            label: Text(relDay(day)),
            onPressed: () async {
              final d = await pickDay(ctx, initial: day);
              if (d != null) setS(() => day = d);
            },
          ),
        ]),
        actions: [
          if (existing != null)
            TextButton(
              onPressed: () async {
                await (db.delete(db.hobbyLogs)..where((x) => x.id.equals(existing.id))).go();
                if (ctx.mounted) Navigator.pop(ctx, false);
              },
              child: const Text('Delete', style: TextStyle(color: kRed)),
            ),
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    ),
  );
  if (ok != true) return;
  final c = HobbyLogsCompanion(
    hobbyId: Value(h.id),
    day: Value(day),
    minutes: Value(int.tryParse(minutes.text) ?? 0),
    note: Value(note.text.trim()),
  );
  if (existing == null) {
    await db.into(db.hobbyLogs).insert(c);
  } else {
    await (db.update(db.hobbyLogs)..where((x) => x.id.equals(existing.id))).write(c);
  }
}

class HobbyDetailScreen extends StatelessWidget {
  const HobbyDetailScreen({super.key, required this.hobbyId});
  final int hobbyId;

  @override
  Widget build(BuildContext context) {
    return Live<(Hobby?, List<HobbyLog>)>(
      load: () async => (
        await (db.select(db.hobbies)..where((h) => h.id.equals(hobbyId))).getSingleOrNull(),
        await (db.select(db.hobbyLogs)
              ..where((l) => l.hobbyId.equals(hobbyId))
              ..orderBy([(l) => OrderingTerm.desc(l.day), (l) => OrderingTerm.desc(l.id)]))
            .get(),
      ),
      builder: (context, d) {
        final h = d.$1;
        if (h == null) return Scaffold(appBar: AppBar(), body: const EmptyState('Not found'));
        final logs = d.$2;
        final total = logs.fold<int>(0, (a, l) => a + l.minutes);
        final month = currentMonthKey();
        final monthMin = logs.where((l) => monthOf(l.day) == month).fold<int>(0, (a, l) => a + l.minutes);
        return Scaffold(
          appBar: AppBar(
            title: Text('${h.icon} ${h.name}'),
            actions: [
              IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () => editHobby(context, h)),
              PopupMenuButton<String>(
                onSelected: (v) async {
                  if (v == 'archive') {
                    await (db.update(db.hobbies)..where((x) => x.id.equals(h.id))).write(const HobbiesCompanion(archived: Value(true)));
                    if (context.mounted) Navigator.pop(context);
                  } else if (v == 'delete' && await confirm(context, 'Delete ${h.name} and all logs?')) {
                    await (db.delete(db.hobbyLogs)..where((x) => x.hobbyId.equals(h.id))).go();
                    await (db.delete(db.hobbies)..where((x) => x.id.equals(h.id))).go();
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
            onPressed: () => logHobby(context, h),
            icon: const Icon(Icons.timer_outlined),
            label: const Text('Log time'),
          ),
          body: ListView(padding: const EdgeInsets.fromLTRB(14, 0, 14, 90), children: [
            if (h.goal.isNotEmpty)
              AppCard(
                color: const Color(0xFF2A211B),
                child: Row(children: [
                  const Text('🎯 ', style: TextStyle(fontSize: 18)),
                  Expanded(child: Text(h.goal, style: const TextStyle(fontWeight: FontWeight.w600))),
                ]),
              ),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: StatTile(label: 'Total', value: fmtMinutes(total))),
              const SizedBox(width: 8),
              Expanded(child: StatTile(label: 'This month', value: fmtMinutes(monthMin))),
              const SizedBox(width: 8),
              Expanded(child: StatTile(label: 'Sessions', value: '${logs.length}')),
            ]),
            const SectionHeader('Progress log'),
            if (logs.isEmpty) const EmptyState('No sessions yet.'),
            for (final l in logs)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: AppCard(
                  onTap: () => logHobby(context, h, existing: l),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Text(fmtDay(l.day), style: const TextStyle(color: kOrange, fontWeight: FontWeight.w600, fontSize: 12)),
                      const Spacer(),
                      Text(fmtMinutes(l.minutes), style: const TextStyle(fontWeight: FontWeight.w600)),
                    ]),
                    if (l.note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(l.note)),
                  ]),
                ),
              ),
          ]),
        );
      },
    );
  }
}
