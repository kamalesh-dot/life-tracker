import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:flutter/material.dart';

import '../db/repo.dart';
import '../theme.dart';
import '../util/dates.dart';

enum MaintState { notSet, ok, dueSoon, overdue }

Color maintColor(MaintState s) => switch (s) {
      MaintState.ok => kGreen,
      MaintState.dueSoon => kYellow,
      MaintState.overdue => kRed,
      MaintState.notSet => kMuted,
    };

String maintLabel(MaintState s) => switch (s) {
      MaintState.ok => 'OK',
      MaintState.dueSoon => 'Due soon',
      MaintState.overdue => 'Overdue',
      MaintState.notSet => 'Not set',
    };

int? nextDueDay(MaintItem it) {
  if (it.expiryDay != null) return it.expiryDay;
  if (it.intervalDays != null && it.lastDay != null) return addDays(it.lastDay!, it.intervalDays!);
  return null;
}

int? nextDueKm(MaintItem it) {
  if (it.intervalKm != null && it.lastKm != null) return it.lastKm! + it.intervalKm!;
  return null;
}

class MaintStatus {
  MaintStatus(this.state, this.detail, this.progress);
  final MaintState state;
  final String detail;
  final double progress; // 0..1 of interval used
}

MaintStatus maintStatus(MaintItem it, int currentKm) {
  final today = todayKey();
  final states = <MaintState>[];
  final parts = <String>[];
  double progress = 0;

  final dueKm = nextDueKm(it);
  if (dueKm != null) {
    final left = dueKm - currentKm;
    final used = (currentKm - it.lastKm!) / it.intervalKm!;
    if (used > progress) progress = used;
    if (left < 0) {
      states.add(MaintState.overdue);
      parts.add('${-left} km overdue');
    } else if (left <= it.remindKm || left <= it.intervalKm! * 0.1) {
      states.add(MaintState.dueSoon);
      parts.add('$left km left');
    } else {
      states.add(MaintState.ok);
      parts.add('$left km left');
    }
  }

  final dueDay = nextDueDay(it);
  if (dueDay != null) {
    final left = daysBetween(today, dueDay);
    if (it.intervalDays != null && it.lastDay != null && it.expiryDay == null) {
      final used = daysBetween(it.lastDay!, today) / it.intervalDays!;
      if (used > progress) progress = used;
    } else if (it.intervalDays != null) {
      final used = 1 - left / it.intervalDays!;
      if (used > progress) progress = used;
    }
    if (left < 0) {
      states.add(MaintState.overdue);
      parts.add('${-left}d overdue');
    } else if (left <= it.remindDays) {
      states.add(MaintState.dueSoon);
      parts.add(left == 0 ? 'due today' : 'in ${left}d');
    } else {
      states.add(MaintState.ok);
      parts.add('due ${fmtDay(dueDay, 'd MMM yy')}');
    }
  }

  if (states.isEmpty) return MaintStatus(MaintState.notSet, 'Tap to log the last time it was done', 0);
  final worst = states.reduce((a, b) => a.index > b.index ? a : b);
  return MaintStatus(worst, parts.join(' · '), progress.clamp(0, 1).toDouble());
}

extension MaintRepo on AppDatabase {
  Future<int> currentOdometer() async {
    final row = await (select(odoLogs)
          ..orderBy([(o) => OrderingTerm.desc(o.km)])
          ..limit(1))
        .getSingleOrNull();
    return row?.km ?? 0;
  }

  /// Average km per day over the logged history.
  Future<double> avgKmPerDay() async {
    final rows = await (select(odoLogs)..orderBy([(o) => OrderingTerm.asc(o.day)])).get();
    if (rows.length < 2) return 0;
    final d = daysBetween(rows.first.day, rows.last.day);
    if (d <= 0) return 0;
    return (rows.last.km - rows.first.km) / d;
  }

  Future<void> logOdometer(int km, {int? day}) async {
    final d = day ?? todayKey();
    await (delete(odoLogs)..where((o) => o.day.equals(d))).go();
    await into(odoLogs).insert(OdoLogsCompanion.insert(day: d, km: km));
  }

  Future<void> markMaintDone(MaintItem it, {required int day, int? km, double cost = 0, String note = '', int? newExpiry}) async {
    await into(serviceLogs).insert(ServiceLogsCompanion.insert(
      itemId: Value(it.id),
      asset: it.asset,
      title: Value(it.name),
      day: day,
      odometer: Value(km),
      cost: Value(cost),
      note: Value(note),
    ));
    await (update(maintenanceItems)..where((m) => m.id.equals(it.id))).write(MaintenanceItemsCompanion(
      lastDay: Value(day),
      lastKm: km != null ? Value(km) : const Value.absent(),
      expiryDay: it.expiryDay != null || newExpiry != null ? Value(newExpiry) : const Value.absent(),
    ));
    if (km != null) {
      final cur = await currentOdometer();
      if (km > cur) await logOdometer(km, day: day);
    }
  }
}
