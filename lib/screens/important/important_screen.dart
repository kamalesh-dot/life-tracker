import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../db/repo.dart';
import '../../theme.dart';
import '../../util/dates.dart';
import '../../widgets/common.dart';

const _leadOptions = [0, 10, 30, 60, 180, 1440];

String leadLabel(int m) {
  if (m == 0) return 'No heads-up';
  if (m == 1440) return '1 day before';
  if (m >= 60) return '${m ~/ 60} h before';
  return '$m min before';
}

DateTime deadlineOf(ImportantItem i) {
  final d = keyToDate(i.day);
  final t = parseTime(i.time) ?? (9, 0);
  return DateTime(d.year, d.month, d.day, t.$1, t.$2);
}

String countdown(ImportantItem i) {
  final diff = deadlineOf(i).difference(DateTime.now());
  if (diff.isNegative) {
    final a = diff.abs();
    if (a.inDays >= 1) return '${a.inDays}d overdue';
    if (a.inHours >= 1) return '${a.inHours}h overdue';
    return '${a.inMinutes}m overdue';
  }
  if (diff.inDays >= 1) return 'in ${diff.inDays}d ${diff.inHours % 24}h';
  if (diff.inHours >= 1) return 'in ${diff.inHours}h ${diff.inMinutes % 60}m';
  return 'in ${diff.inMinutes}m';
}

Future<List<ImportantItem>> loadImportant() =>
    (db.select(db.importants)..orderBy([(i) => OrderingTerm.asc(i.done), (i) => OrderingTerm.asc(i.day), (i) => OrderingTerm.asc(i.time)])).get();

Future<void> editImportant(BuildContext context, {ImportantItem? item, int? day, String? time}) async {
  final title = TextEditingController(text: item?.title ?? '');
  final notes = TextEditingController(text: item?.notes ?? '');
  var d = item?.day ?? day ?? todayKey();
  var t = item?.time ?? time ?? '09:00';
  var lead = item?.leadMin ?? 60;
  final res = await showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => AlertDialog(
        title: Text(item == null ? 'New important task' : 'Edit important task'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            TextField(controller: title, autofocus: item == null, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(hintText: 'What must not be missed?')),
            const FieldLabel('DEADLINE'),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.event, size: 18),
                  label: Text(relDay(d)),
                  onPressed: () async {
                    final p = await pickDay(ctx, initial: d);
                    if (p != null) setS(() => d = p);
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.alarm, size: 18),
                  label: Text(fmtTime(t)),
                  onPressed: () async {
                    final p = await pickTime(ctx, initial: t);
                    if (p != null) setS(() => t = p);
                  },
                ),
              ),
            ]),
            const FieldLabel('ALARM'),
            const Text('An alarm always rings at the deadline. Add an earlier warning too:', style: TextStyle(color: kMuted, fontSize: 12)),
            const SizedBox(height: 6),
            Wrap(spacing: 6, children: [
              for (final m in _leadOptions) ChoiceChip(label: Text(leadLabel(m), style: const TextStyle(fontSize: 12)), selected: lead == m, onSelected: (_) => setS(() => lead = m)),
            ]),
            const SizedBox(height: 10),
            TextField(controller: notes, decoration: const InputDecoration(hintText: 'Note (optional)')),
          ]),
        ),
        actions: [
          if (item != null) TextButton(onPressed: () => Navigator.pop(ctx, 'delete'), child: const Text('Delete', style: TextStyle(color: kRed))),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, 'save'), child: const Text('Save')),
        ],
      ),
    ),
  );
  if (res == null) return;
  if (res == 'delete') {
    await (db.delete(db.importants)..where((x) => x.id.equals(item!.id))).go();
    return;
  }
  final name = title.text.trim();
  if (name.isEmpty) return;
  if (item == null) {
    await db.into(db.importants).insert(ImportantsCompanion.insert(title: name, day: d, notes: Value(notes.text.trim()), time: Value(t), leadMin: Value(lead)));
  } else {
    await (db.update(db.importants)..where((x) => x.id.equals(item.id))).write(
        ImportantsCompanion(title: Value(name), day: Value(d), time: Value(t), leadMin: Value(lead), notes: Value(notes.text.trim())));
  }
  if (context.mounted) toast(context, 'Alarm set for ${relDay(d)} ${fmtTime(t)}');
}

class ImportantScreen extends StatelessWidget {
  const ImportantScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Important')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => editImportant(context),
        icon: const Icon(Icons.add_alarm),
        label: const Text('Add'),
      ),
      body: Live<List<ImportantItem>>(
        load: loadImportant,
        builder: (context, all) {
          final now = DateTime.now();
          final open = all.where((i) => !i.done).toList();
          final overdue = open.where((i) => deadlineOf(i).isBefore(now)).toList();
          final upcoming = open.where((i) => !deadlineOf(i).isBefore(now)).toList();
          final done = all.where((i) => i.done).toList().reversed.take(10).toList();
          if (all.isEmpty) {
            return const EmptyState('Add things you must not miss.\nThey ring an alarm at the deadline, with an optional earlier warning.', icon: '⏰');
          }
          return ListView(padding: const EdgeInsets.fromLTRB(14, 0, 14, 100), children: [
            if (overdue.isNotEmpty) ...[
              SectionHeader('Overdue · ${overdue.length}', icon: '🔴'),
              for (final i in overdue) _ImportantTile(i, overdue: true),
            ],
            SectionHeader('Upcoming · ${upcoming.length}', icon: '⏰'),
            if (upcoming.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('Nothing upcoming.', style: TextStyle(color: kMuted))),
            for (final i in upcoming) _ImportantTile(i),
            if (done.isNotEmpty) ...[
              const SectionHeader('Done', icon: '✅'),
              for (final i in done) _ImportantTile(i),
            ],
          ]);
        },
      ),
    );
  }
}

class _ImportantTile extends StatelessWidget {
  const _ImportantTile(this.item, {this.overdue = false});
  final ImportantItem item;
  final bool overdue;

  @override
  Widget build(BuildContext context) {
    final i = item;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AppCard(
        color: overdue ? kRed.withOpacity(0.10) : null,
        padding: const EdgeInsets.fromLTRB(4, 8, 12, 8),
        onTap: () => editImportant(context, item: i),
        child: Row(children: [
          Checkbox(
            value: i.done,
            onChanged: (v) => (db.update(db.importants)..where((x) => x.id.equals(i.id))).write(ImportantsCompanion(done: Value(v == true))),
          ),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(i.title, style: TextStyle(fontWeight: FontWeight.w600, decoration: i.done ? TextDecoration.lineThrough : null, color: i.done ? kMuted : kText)),
              const SizedBox(height: 2),
              Text('${relDay(i.day)} · ${fmtTime(i.time)}${i.leadMin > 0 ? ' · ⏳ ${leadLabel(i.leadMin)}' : ''}', style: const TextStyle(color: kMuted, fontSize: 12)),
            ]),
          ),
          if (!i.done) Text(countdown(i), style: TextStyle(color: overdue ? kRed : kOrange, fontWeight: FontWeight.w700, fontSize: 12)),
        ]),
      ),
    );
  }
}

/// Compact card for the Today page: next important items.
class ImportantCard extends StatelessWidget {
  const ImportantCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Live<List<ImportantItem>>(
      load: loadImportant,
      builder: (context, all) {
        final open = all.where((i) => !i.done).take(3).toList();
        return Padding(
          padding: const EdgeInsets.only(top: 12),
          child: AppCard(
            onTap: () => go(context, const ImportantScreen()),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Text('⏰', style: TextStyle(fontSize: 16)),
                const SizedBox(width: 8),
                const Expanded(child: Text('Important', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
                IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.add_alarm, size: 20), onPressed: () => editImportant(context)),
              ]),
              if (open.isEmpty)
                const Text('Nothing pending. Tap + to add something with an alarm.', style: TextStyle(color: kMuted, fontSize: 13))
              else
                for (final i in open)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(children: [
                      Expanded(child: Text(i.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
                      Text('${relDay(i.day)} ${fmtTime(i.time)}', style: TextStyle(color: deadlineOf(i).isBefore(DateTime.now()) ? kRed : kMuted, fontSize: 12)),
                    ]),
                  ),
            ]),
          ),
        );
      },
    );
  }
}
