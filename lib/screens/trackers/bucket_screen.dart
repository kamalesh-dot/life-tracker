import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../db/repo.dart';
import '../../theme.dart';
import '../../util/dates.dart';
import '../../widgets/common.dart';

const bucketCategories = ['Travel', 'Adventure', 'Career', 'Learning', 'Health', 'Finance', 'Experiences', 'Life'];

class BucketScreen extends StatefulWidget {
  const BucketScreen({super.key});

  @override
  State<BucketScreen> createState() => _BucketScreenState();
}

class _BucketScreenState extends State<BucketScreen> {
  String _filter = 'Pending';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Bucket list')),
      floatingActionButton: FloatingActionButton(onPressed: () => editBucket(context, null), child: const Icon(Icons.add)),
      body: Live<List<BucketItem>>(
        load: () => db.select(db.bucketItems).get(),
        builder: (context, all) {
          final done = all.where((b) => b.done).length;
          final list = all.where((b) => _filter == 'All' || (_filter == 'Done') == b.done).toList()
            ..sort((a, b) => (a.targetDay ?? 99999999).compareTo(b.targetDay ?? 99999999));
          final byCat = <String, List<BucketItem>>{};
          for (final b in list) {
            byCat.putIfAbsent(b.category, () => []).add(b);
          }
          return ListView(padding: const EdgeInsets.fromLTRB(14, 0, 14, 90), children: [
            AppCard(
              child: Row(children: [
                ScoreRing(value: all.isEmpty ? 0 : done / all.length, label: '$done/${all.length}', size: 56),
                const SizedBox(width: 14),
                const Expanded(child: Text('Life goals ticked off', style: TextStyle(fontWeight: FontWeight.w600))),
              ]),
            ),
            const SizedBox(height: 10),
            Wrap(spacing: 8, children: [
              for (final f in const ['Pending', 'Done', 'All'])
                ChoiceChip(label: Text(f), selected: _filter == f, onSelected: (_) => setState(() => _filter = f)),
            ]),
            if (list.isEmpty) const EmptyState('Nothing here yet.', icon: '🌍'),
            for (final e in byCat.entries) ...[
              SectionHeader(e.key),
              AppCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(children: [
                  for (final b in e.value)
                    CheckboxListTile(
                      controlAffinity: ListTileControlAffinity.leading,
                      value: b.done,
                      title: Text(b.title, style: TextStyle(decoration: b.done ? TextDecoration.lineThrough : null)),
                      subtitle: Text(
                        [
                          if (b.done && b.completedDay != null) 'Done ${fmtDay(b.completedDay!, 'd MMM yyyy')}',
                          if (!b.done && b.targetDay != null) 'Target ${fmtDay(b.targetDay!, 'd MMM yyyy')}',
                          if (b.note.isNotEmpty) b.note,
                        ].join(' · '),
                        style: const TextStyle(fontSize: 12, color: kMuted),
                      ),
                      secondary: IconButton(icon: const Icon(Icons.edit_outlined, size: 18), onPressed: () => editBucket(context, b)),
                      onChanged: (v) => (db.update(db.bucketItems)..where((x) => x.id.equals(b.id))).write(BucketItemsCompanion(
                        done: Value(v ?? false),
                        completedDay: Value(v == true ? todayKey() : null),
                      )),
                    ),
                ]),
              ),
            ],
          ]);
        },
      ),
    );
  }
}

Future<void> editBucket(BuildContext context, BucketItem? b) async {
  final title = TextEditingController(text: b?.title ?? '');
  final note = TextEditingController(text: b?.note ?? '');
  var cat = b?.category ?? 'Life';
  int? target = b?.targetDay;
  final r = await showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => AlertDialog(
        title: Text(b == null ? 'New bucket list goal' : 'Edit goal'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: title, autofocus: b == null, decoration: const InputDecoration(hintText: 'e.g. See the northern lights')),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              value: bucketCategories.contains(cat) ? cat : 'Life',
              items: [for (final c in bucketCategories) DropdownMenuItem(value: c, child: Text(c))],
              onChanged: (v) => setS(() => cat = v ?? cat),
              decoration: const InputDecoration(labelText: 'Category'),
            ),
            const SizedBox(height: 6),
            Row(children: [
              TextButton.icon(
                icon: const Icon(Icons.flag_outlined, size: 18),
                label: Text(target == null ? 'Set target date' : 'Target ${fmtDay(target!, 'd MMM yyyy')}'),
                onPressed: () async {
                  final d = await pickDay(ctx, initial: target);
                  if (d != null) setS(() => target = d);
                },
              ),
              if (target != null) IconButton(icon: const Icon(Icons.close, size: 18), onPressed: () => setS(() => target = null)),
            ]),
            TextField(controller: note, minLines: 1, maxLines: 4, decoration: const InputDecoration(hintText: 'Notes')),
          ]),
        ),
        actions: [
          if (b != null) TextButton(onPressed: () => Navigator.pop(ctx, 'delete'), child: const Text('Delete', style: TextStyle(color: kRed))),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, 'save'), child: const Text('Save')),
        ],
      ),
    ),
  );
  if (r == 'delete' && b != null) {
    await (db.delete(db.bucketItems)..where((x) => x.id.equals(b.id))).go();
    return;
  }
  if (r != 'save' || title.text.trim().isEmpty) return;
  final c = BucketItemsCompanion(
    title: Value(title.text.trim()),
    category: Value(cat),
    targetDay: Value(target),
    note: Value(note.text.trim()),
  );
  if (b == null) {
    await db.into(db.bucketItems).insert(c);
  } else {
    await (db.update(db.bucketItems)..where((x) => x.id.equals(b.id))).write(c);
  }
}
