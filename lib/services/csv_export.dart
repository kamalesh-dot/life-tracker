import 'dart:io';

import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../app_state.dart';
import '../util/dates.dart';

String _cell(Object? v) {
  final s = v?.toString() ?? '';
  if (s.contains(',') || s.contains('"') || s.contains('\n')) return '"${s.replaceAll('"', '""')}"';
  return s;
}

String toCsv(List<List<Object?>> rows) => rows.map((r) => r.map(_cell).join(',')).join('\n');

Future<void> shareCsv(String name, List<List<Object?>> rows) async {
  final dir = await getTemporaryDirectory();
  final file = File(p.join(dir.path, name));
  await file.writeAsString(toCsv(rows));
  await Share.shareXFiles([XFile(file.path, mimeType: 'text/csv')], subject: name);
}

/// Transactions, optionally limited to one month (yyyymm).
Future<void> exportTransactionsCsv({int? month}) async {
  final cats = {for (final c in await db.select(db.categories).get()) c.id: c.name};
  final q = db.select(db.transactions)..orderBy([(t) => OrderingTerm.asc(t.day)]);
  if (month != null) q.where((t) => t.day.isBetweenValues(monthFirstDay(month), monthLastDay(month)));
  final txs = await q.get();
  final rows = <List<Object?>>[
    ['Date', 'Type', 'Category', 'Amount', 'Payment method', 'Note'],
    for (final t in txs)
      [fmtDay(t.day, 'yyyy-MM-dd'), t.income ? 'Income' : 'Expense', cats[t.categoryId] ?? '', t.amount.toStringAsFixed(2), t.method, t.note],
  ];
  await shareCsv(month == null ? 'transactions_all.csv' : 'transactions_$month.csv', rows);
}

Future<void> exportTasksCsv() async {
  final tasks = await (db.select(db.tasks)..orderBy([(t) => OrderingTerm.asc(t.day)])).get();
  await shareCsv('tasks.csv', [
    ['Date', 'Time', 'Title', 'Priority', 'Status', 'Notes'],
    for (final t in tasks)
      [t.day == null ? '' : fmtDay(t.day!, 'yyyy-MM-dd'), t.time ?? '', t.title, t.priority, ['Not started', 'In progress', 'Done'][t.status], t.notes],
  ]);
}

Future<void> exportDaysCsv() async {
  final days = await (db.select(db.days)..orderBy([(d) => OrderingTerm.asc(d.day)])).get();
  await shareCsv('daily_scores.csv', [
    ['Date', 'Score', 'Done', 'Due', 'Note'],
    for (final d in days) [fmtDay(d.day, 'yyyy-MM-dd'), d.score.round(), d.doneCount, d.dueCount, d.note],
  ]);
}

Future<void> exportStudyCsv() async {
  final subs = {for (final s in await db.select(db.subjects).get()) s.id: s.name};
  final rows = await (db.select(db.studySessions)..orderBy([(s) => OrderingTerm.asc(s.day)])).get();
  await shareCsv('study_sessions.csv', [
    ['Date', 'Subject', 'Minutes', 'Note'],
    for (final s in rows) [fmtDay(s.day, 'yyyy-MM-dd'), subs[s.subjectId] ?? '', s.minutes, s.note],
  ]);
}
