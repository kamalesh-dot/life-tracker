import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../db/repo.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../custom/databases_screen.dart';
import '../habits/habits_screen.dart';
import '../important/important_screen.dart';
import '../maintenance/maintenance_screen.dart';
import '../schedule/schedule_screen.dart';
import '../study/study_screen.dart';
import 'bucket_screen.dart';
import 'goals_screen.dart';
import 'hobbies_screen.dart';
import 'quotes_screen.dart';
import 'sunday_screen.dart';

class TrackersScreen extends StatelessWidget {
  const TrackersScreen({super.key});

  Future<void> _newTracker(BuildContext context) async {
    final name = await promptText(context, 'New tracker', hint: 'e.g. Books to read, Workouts, Trips');
    if (name == null || name.isEmpty) return;
    final fields = [
      DbField('Status', 'status', [...defaultStatus]),
      DbField('Date', 'date'),
    ];
    final id = await db.into(db.customDbs).insert(CustomDbsCompanion.insert(name: name, fieldsJson: Value(jsonEncode(fields.map((f) => f.toJson()).toList()))));
    if (context.mounted) go(context, DatabaseScreen(dbId: id));
  }

  @override
  Widget build(BuildContext context) {
    final items = <(String, String, String, Widget)>[
      ('🗓️', 'Daily schedule', 'Plan your day by the hour', const ScheduleScreen()),
      ('⏰', 'Important', 'Deadlines with alarms', const ImportantScreen()),
      ('✅', 'Habits', 'Daily & weekly habits', const HabitsScreen(kind: 'habit')),
      ('🧴', 'Selfcare', 'Skincare, grooming…', const HabitsScreen(kind: 'selfcare')),
      ('🌿', 'Sunday routine', 'Checklist + review', const SunnyWrap()),
      ('📚', 'Study', 'Subjects, table, plan', const StudyScreen()),
      ('🎨', 'Hobbies', 'Time logs & goals', const HobbiesScreen()),
      ('🌍', 'Bucket list', 'Life goals', const BucketScreen()),
      ('🎯', 'Monthly goals', 'Goals & template', const GoalsScreen()),
      ('🏍️', 'Bike', 'Service & expiry', const MaintenanceScreen(asset: 'bike')),
      ('🏠', 'Home', 'Recurring upkeep', const MaintenanceScreen(asset: 'home')),
      ('💬', 'Quotes', 'Saved & categories', const QuotesScreen()),
      ('🗂️', 'All custom trackers', 'Manage your own', const DatabasesScreen()),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Trackers')),
      body: Live<List<CustomDb>>(
        load: () => db.select(db.customDbs).get(),
        builder: (context, customs) {
          final tiles = <Widget>[
            for (final it in items) _tile(context, it.$1, it.$2, it.$3, () => go(context, it.$4)),
            for (final c in customs)
              _tile(context, c.icon, c.name, 'Your tracker · ${parseFields(c.fieldsJson).length} fields', () => go(context, DatabaseScreen(dbId: c.id))),
            _tile(context, '➕', 'New tracker', 'Make your own', () => _newTracker(context), dashed: true),
          ];
          return GridView.count(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
            crossAxisCount: 2,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.45,
            children: tiles,
          );
        },
      ),
    );
  }

  Widget _tile(BuildContext context, String icon, String title, String sub, VoidCallback onTap, {bool dashed = false}) {
    return AppCard(
      color: dashed ? kOrange.withOpacity(0.10) : null,
      onTap: onTap,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(icon, style: const TextStyle(fontSize: 28)),
        const Spacer(),
        Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
        Text(sub, style: const TextStyle(color: kMuted, fontSize: 12), maxLines: 1, overflow: TextOverflow.ellipsis),
      ]),
    );
  }
}

/// Small wrapper so the grid list can stay const.
class SunnyWrap extends StatelessWidget {
  const SunnyWrap({super.key});
  @override
  Widget build(BuildContext context) => const SundayScreen();
}
