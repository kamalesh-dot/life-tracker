import 'package:flutter/material.dart';

import '../../theme.dart';
import '../../widgets/common.dart';
import '../custom/databases_screen.dart';
import '../habits/habits_screen.dart';
import '../maintenance/maintenance_screen.dart';
import '../study/study_screen.dart';
import 'bucket_screen.dart';
import 'goals_screen.dart';
import 'hobbies_screen.dart';
import 'quotes_screen.dart';
import 'sunday_screen.dart';

class TrackersScreen extends StatelessWidget {
  const TrackersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final items = <(String, String, String, Widget)>[
      ('✅', 'Habits', 'Daily & weekly habits', const HabitsScreen(kind: 'habit')),
      ('🧴', 'Selfcare', 'Skincare, grooming…', const HabitsScreen(kind: 'selfcare')),
      ('🌿', 'Sunday routine', 'Checklist + review', const SunnyWrap()),
      ('📚', 'Study', 'Subjects, timer, reports', const StudyScreen()),
      ('🎨', 'Hobbies', 'Time logs & goals', const HobbiesScreen()),
      ('🌍', 'Bucket list', 'Life goals', const BucketScreen()),
      ('🎯', 'Monthly goals', 'Goals & template', const GoalsScreen()),
      ('🏍️', 'Bike', 'Service & expiry', const MaintenanceScreen(asset: 'bike')),
      ('🏠', 'Home', 'Recurring upkeep', const MaintenanceScreen(asset: 'home')),
      ('💬', 'Quotes', 'Saved & categories', const QuotesScreen()),
      ('🗂️', 'Databases', 'Custom Notion-style', const DatabasesScreen()),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Trackers')),
      body: GridView.builder(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.45,
        ),
        itemCount: items.length,
        itemBuilder: (context, i) {
          final it = items[i];
          return AppCard(
            onTap: () => go(context, it.$4),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(it.$1, style: const TextStyle(fontSize: 28)),
              const Spacer(),
              Text(it.$2, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              Text(it.$3, style: const TextStyle(color: kMuted, fontSize: 12), maxLines: 1, overflow: TextOverflow.ellipsis),
            ]),
          );
        },
      ),
    );
  }
}

/// Small wrapper so the grid list can stay const.
class SunnyWrap extends StatelessWidget {
  const SunnyWrap({super.key});
  @override
  Widget build(BuildContext context) => const SundayScreen();
}
