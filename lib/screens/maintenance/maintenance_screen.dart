import 'package:drift/drift.dart' show Value, OrderingTerm;
import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../db/repo.dart';
import '../../services/maintenance.dart';
import '../../theme.dart';
import '../../util/dates.dart';
import '../../widgets/common.dart';

class _MData {
  _MData(this.items, this.logs, this.km, this.perDay);
  final List<MaintItem> items;
  final List<ServiceLog> logs;
  final int km;
  final double perDay;
}

class MaintenanceScreen extends StatelessWidget {
  const MaintenanceScreen({super.key, required this.asset});
  final String asset; // bike | home

  bool get _bike => asset == 'bike';

  Future<_MData> _load() async {
    final items = await (db.select(db.maintenanceItems)
          ..where((m) => m.asset.equals(asset) & m.active.equals(true))
          ..orderBy([(m) => OrderingTerm.asc(m.id)]))
        .get();
    final logs = await (db.select(db.serviceLogs)
          ..where((l) => l.asset.equals(asset))
          ..orderBy([(l) => OrderingTerm.desc(l.day), (l) => OrderingTerm.desc(l.id)]))
        .get();
    return _MData(items, logs, _bike ? await db.currentOdometer() : 0, _bike ? await db.avgKmPerDay() : 0);
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_bike ? '🏍️ Bike' : '🏠 Home'),
          bottom: const TabBar(
            indicatorColor: kOrange,
            labelColor: kOrange,
            unselectedLabelColor: kMuted,
            tabs: [Tab(text: 'Items'), Tab(text: 'History & cost')],
          ),
        ),
        floatingActionButton: FloatingActionButton(onPressed: () => _editItem(context, null), child: const Icon(Icons.add)),
        body: Live<_MData>(
          load: _load,
          builder: (context, d) => TabBarView(children: [_Items(asset: asset, d: d), _History(asset: asset, d: d)]),
        ),
      ),
    );
  }

  Future<void> _editItem(BuildContext context, MaintItem? it) => editMaintItem(context, asset, it);
}

class _Items extends StatelessWidget {
  const _Items({required this.asset, required this.d});
  final String asset;
  final _MData d;

  @override
  Widget build(BuildContext context) {
    final bike = asset == 'bike';
    final entries = [for (final it in d.items) (it, maintStatus(it, d.km))]
      ..sort((a, b) => b.$2.state.index.compareTo(a.$2.state.index));
    final overdue = entries.where((e) => e.$2.state == MaintState.overdue).length;
    final soon = entries.where((e) => e.$2.state == MaintState.dueSoon).length;
    return ListView(padding: const EdgeInsets.fromLTRB(14, 6, 14, 100), children: [
      if (bike)
        AppCard(
          onTap: () async {
            final r = await promptText(context, 'Odometer reading (km)', initial: d.km == 0 ? '' : '${d.km}', number: true);
            final km = int.tryParse(r ?? '');
            if (km != null) await db.logOdometer(km);
          },
          child: Row(children: [
            const Text('🛣️', style: TextStyle(fontSize: 28)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(d.km == 0 ? 'Set odometer' : '${d.km} km', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                Text(d.perDay > 0 ? 'About ${d.perDay.toStringAsFixed(1)} km/day · tap to update' : 'Tap to update the reading', style: const TextStyle(color: kMuted, fontSize: 12)),
              ]),
            ),
          ]),
        ),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(child: StatTile(label: 'Overdue', value: '$overdue', color: overdue > 0 ? kRed : kText)),
        const SizedBox(width: 8),
        Expanded(child: StatTile(label: 'Due soon', value: '$soon', color: soon > 0 ? kYellow : kText)),
        const SizedBox(width: 8),
        Expanded(child: StatTile(label: 'All items', value: '${d.items.length}')),
      ]),
      const SectionHeader('Maintenance items'),
      for (final e in entries)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: AppCard(
            onTap: () => markDone(context, e.$1, d.km),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text(e.$1.icon, style: const TextStyle(fontSize: 22)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(e.$1.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                    Text(
                      [
                        if (e.$1.intervalKm != null) 'every ${e.$1.intervalKm} km',
                        if (e.$1.intervalDays != null) 'every ${e.$1.intervalDays} days',
                        if (e.$1.lastDay != null) 'last ${fmtDay(e.$1.lastDay!, 'd MMM yy')}',
                      ].join(' · '),
                      style: const TextStyle(color: kMuted, fontSize: 12),
                    ),
                  ]),
                ),
                Pill(maintLabel(e.$2.state), color: maintColor(e.$2.state)),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.more_vert, size: 18),
                  onPressed: () => editMaintItem(context, asset, e.$1),
                ),
              ]),
              const SizedBox(height: 8),
              Bar(e.$2.progress, color: maintColor(e.$2.state), height: 5),
              const SizedBox(height: 6),
              Text(e.$2.detail, style: TextStyle(color: maintColor(e.$2.state) == kGreen ? kMuted : maintColor(e.$2.state), fontSize: 12)),
            ]),
          ),
        ),
      const Padding(padding: EdgeInsets.only(top: 6), child: Text('Tap an item when you have done it to log the service and reset its timer.', style: TextStyle(color: kMuted, fontSize: 12))),
    ]);
  }
}

class _History extends StatelessWidget {
  const _History({required this.asset, required this.d});
  final String asset;
  final _MData d;

  @override
  Widget build(BuildContext context) {
    final total = d.logs.fold<double>(0, (a, l) => a + l.cost);
    final year = DateTime.now().year;
    final yearTotal = d.logs.where((l) => l.day ~/ 10000 == year).fold<double>(0, (a, l) => a + l.cost);
    return ListView(padding: const EdgeInsets.fromLTRB(14, 6, 14, 100), children: [
      Row(children: [
        Expanded(child: StatTile(label: 'Total spent', value: money(total))),
        const SizedBox(width: 8),
        Expanded(child: StatTile(label: 'This year', value: money(yearTotal))),
        const SizedBox(width: 8),
        Expanded(child: StatTile(label: 'Services', value: '${d.logs.length}')),
      ]),
      const SectionHeader('Service history'),
      if (d.logs.isEmpty) const EmptyState('Nothing logged yet.', icon: '🧾'),
      for (final l in d.logs)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: AppCard(
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(l.title.isEmpty ? 'Service' : l.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(
                    [fmtDay(l.day, 'd MMM yyyy'), if (l.odometer != null) '${l.odometer} km', if (l.note.isNotEmpty) l.note].join(' · '),
                    style: const TextStyle(color: kMuted, fontSize: 12),
                  ),
                ]),
              ),
              Text(l.cost > 0 ? money(l.cost) : '–', style: const TextStyle(fontWeight: FontWeight.w700)),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.delete_outline, size: 18),
                onPressed: () async {
                  if (await confirm(context, 'Delete this log entry?')) {
                    await (db.delete(db.serviceLogs)..where((x) => x.id.equals(l.id))).go();
                  }
                },
              ),
            ]),
          ),
        ),
    ]);
  }
}

/// Logs a completed service for [it] and resets its timer.
Future<void> markDone(BuildContext context, MaintItem it, int currentKm) async {
  final bike = it.asset == 'bike';
  final km = TextEditingController(text: bike && currentKm > 0 ? '$currentKm' : '');
  final cost = TextEditingController();
  final note = TextEditingController();
  var day = todayKey();
  int? expiry = it.expiryDay != null ? addDays(todayKey(), it.intervalDays ?? 365) : null;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => AlertDialog(
        title: Text('${it.icon} ${it.name} done'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextButton.icon(
              icon: const Icon(Icons.event, size: 18),
              label: Text('Date: ${relDay(day)}'),
              onPressed: () async {
                final p = await pickDay(ctx, initial: day);
                if (p != null) setS(() => day = p);
              },
            ),
            if (bike) TextField(controller: km, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Odometer (km)')),
            if (bike) const SizedBox(height: 10),
            TextField(controller: cost, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: 'Cost (${Prefs.I.currency})')),
            const SizedBox(height: 10),
            TextField(controller: note, decoration: const InputDecoration(labelText: 'Note')),
            if (expiry != null)
              TextButton.icon(
                icon: const Icon(Icons.update, size: 18),
                label: Text('New expiry: ${fmtDay(expiry!, 'd MMM yyyy')}'),
                onPressed: () async {
                  final p = await pickDay(ctx, initial: expiry);
                  if (p != null) setS(() => expiry = p);
                },
              ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Log it')),
        ],
      ),
    ),
  );
  if (ok != true) return;
  await db.markMaintDone(
    it,
    day: day,
    km: int.tryParse(km.text),
    cost: double.tryParse(cost.text) ?? 0,
    note: note.text.trim(),
    newExpiry: expiry,
  );
}

Future<void> editMaintItem(BuildContext context, String asset, MaintItem? it) async {
  final bike = asset == 'bike';
  final name = TextEditingController(text: it?.name ?? '');
  final km = TextEditingController(text: it?.intervalKm?.toString() ?? '');
  final days = TextEditingController(text: it?.intervalDays?.toString() ?? '');
  final remindDays = TextEditingController(text: '${it?.remindDays ?? 7}');
  final remindKm = TextEditingController(text: '${it?.remindKm ?? 200}');
  final lastKm = TextEditingController(text: it?.lastKm?.toString() ?? '');
  var icon = it?.icon ?? (bike ? '🔧' : '🏠');
  int? lastDay = it?.lastDay;
  int? expiry = it?.expiryDay;
  final r = await showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => AlertDialog(
        title: Text(it == null ? 'New item' : 'Edit item'),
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
              Expanded(child: TextField(controller: name, autofocus: it == null, decoration: const InputDecoration(hintText: 'e.g. Oil change'))),
            ]),
            const SizedBox(height: 8),
            if (bike) TextField(controller: km, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Repeat every (km)')),
            if (bike) const SizedBox(height: 8),
            TextField(controller: days, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Repeat every (days)')),
            const SizedBox(height: 8),
            TextField(controller: remindDays, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Remind this many days before')),
            if (bike) ...[
              const SizedBox(height: 8),
              TextField(controller: remindKm, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Due soon within (km)')),
              const SizedBox(height: 8),
              TextField(controller: lastKm, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Last done at (km)')),
            ],
            Row(children: [
              Expanded(
                child: TextButton.icon(
                  icon: const Icon(Icons.history, size: 18),
                  label: Text(lastDay == null ? 'Last done date' : 'Last: ${fmtDay(lastDay!, 'd MMM yy')}'),
                  onPressed: () async {
                    final p = await pickDay(ctx, initial: lastDay);
                    if (p != null) setS(() => lastDay = p);
                  },
                ),
              ),
            ]),
            Row(children: [
              Expanded(
                child: TextButton.icon(
                  icon: const Icon(Icons.event_busy, size: 18),
                  label: Text(expiry == null ? 'Fixed expiry date (optional)' : 'Expires ${fmtDay(expiry!, 'd MMM yy')}'),
                  onPressed: () async {
                    final p = await pickDay(ctx, initial: expiry);
                    if (p != null) setS(() => expiry = p);
                  },
                ),
              ),
              if (expiry != null) IconButton(icon: const Icon(Icons.close, size: 18), onPressed: () => setS(() => expiry = null)),
            ]),
          ]),
        ),
        actions: [
          if (it != null) TextButton(onPressed: () => Navigator.pop(ctx, 'delete'), child: const Text('Delete', style: TextStyle(color: kRed))),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, 'save'), child: const Text('Save')),
        ],
      ),
    ),
  );
  if (r == 'delete' && it != null) {
    await (db.update(db.maintenanceItems)..where((x) => x.id.equals(it.id))).write(const MaintenanceItemsCompanion(active: Value(false)));
  } else if (r == 'save' && name.text.trim().isNotEmpty) {
    final c = MaintenanceItemsCompanion(
      asset: Value(asset),
      name: Value(name.text.trim()),
      icon: Value(icon),
      intervalKm: Value(int.tryParse(km.text)),
      intervalDays: Value(int.tryParse(days.text)),
      remindDays: Value(int.tryParse(remindDays.text) ?? 7),
      remindKm: Value(int.tryParse(remindKm.text) ?? 200),
      lastKm: Value(int.tryParse(lastKm.text)),
      lastDay: Value(lastDay),
      expiryDay: Value(expiry),
    );
    if (it == null) {
      await db.into(db.maintenanceItems).insert(c);
    } else {
      await (db.update(db.maintenanceItems)..where((x) => x.id.equals(it.id))).write(c);
    }
  }
}
