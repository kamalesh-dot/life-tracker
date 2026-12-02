import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../app_state.dart';
import '../../services/csv_export.dart';
import '../../services/notifications.dart';
import '../../theme.dart';
import '../../util/dates.dart';
import '../../widgets/common.dart';
import '../trackers/goals_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Prefs.I,
      builder: (context, _) {
        final p = Prefs.I;
        return Scaffold(
          appBar: AppBar(title: const Text('Settings')),
          body: ListView(padding: const EdgeInsets.only(bottom: 40), children: [
            const _Header('Streak & score'),
            ListTile(
              title: const Text('Streak threshold'),
              subtitle: Text('A day counts toward your streak at ${p.threshold}% or more'),
            ),
            Slider(
              value: p.threshold.toDouble(),
              min: 10,
              max: 100,
              divisions: 18,
              label: '${p.threshold}%',
              onChanged: (v) => p.setInt('threshold', v.round()),
            ),
            const _Header('Notifications'),
            SwitchListTile(
              title: const Text('Morning quote'),
              subtitle: Text('Daily at ${fmtTime(p.str('quote_time', '07:00'))}'),
              value: p.boolOf('quote_notif', true),
              onChanged: (v) => p.setBool('quote_notif', v),
            ),
            ListTile(
              contentPadding: const EdgeInsets.only(left: 72, right: 16),
              title: const Text('Quote time'),
              onTap: () async {
                final t = await pickTime(context, initial: p.str('quote_time', '07:00'));
                if (t != null) await p.set('quote_time', t);
              },
            ),
            SwitchListTile(
              title: const Text('Streak at risk warning'),
              subtitle: Text('Evening nudge at ${fmtTime(p.str('risk_time', '20:00'))} if today is below your threshold'),
              value: p.boolOf('risk_notif', true),
              onChanged: (v) => p.setBool('risk_notif', v),
            ),
            ListTile(
              contentPadding: const EdgeInsets.only(left: 72, right: 16),
              title: const Text('Warning time'),
              onTap: () async {
                final t = await pickTime(context, initial: p.str('risk_time', '20:00'));
                if (t != null) await p.set('risk_time', t);
              },
            ),
            ListTile(
              leading: const Icon(Icons.notifications_active_outlined),
              title: const Text('Allow notifications'),
              subtitle: const Text('Grant notification and exact-alarm permission'),
              onTap: () async {
                await Notifier.requestPermissions();
                await Notifier.rescheduleAll();
                if (context.mounted) toast(context, 'Reminders updated');
              },
            ),
            ListTile(
              leading: const Icon(Icons.send_outlined),
              title: const Text('Send a test notification'),
              onTap: () => Notifier.show(9999, '✅ Life Tracker', 'Notifications are working.'),
            ),
            ListTile(
              leading: const Icon(Icons.battery_saver_outlined),
              title: const Text('Reminder reliability guide'),
              subtitle: const Text('Battery optimization setup for on-time reminders'),
              onTap: () => go(context, const BatteryGuideScreen()),
            ),
            const _Header('Goals'),
            ListTile(
              leading: const Icon(Icons.flag_outlined),
              title: const Text('New-month template'),
              subtitle: const Text('Goals added automatically on the 1st'),
              onTap: () => go(context, const MonthTemplateScreen()),
            ),
            const _Header('Money'),
            ListTile(
              leading: const Icon(Icons.currency_rupee),
              title: const Text('Currency symbol'),
              subtitle: Text(p.currency),
              onTap: () async {
                final r = await promptText(context, 'Currency symbol', initial: p.currency);
                if (r != null && r.isNotEmpty) await p.set('currency', r);
              },
            ),
            const _Header('Export (CSV)'),
            ListTile(leading: const Icon(Icons.payments_outlined), title: const Text('Transactions'), onTap: () => exportTransactionsCsv()),
            ListTile(leading: const Icon(Icons.checklist), title: const Text('Tasks'), onTap: exportTasksCsv),
            ListTile(leading: const Icon(Icons.show_chart), title: const Text('Daily scores'), onTap: exportDaysCsv),
            ListTile(leading: const Icon(Icons.school_outlined), title: const Text('Study sessions'), onTap: exportStudyCsv),
            const _Header('About'),
            const ListTile(
              leading: Icon(Icons.lock_outline),
              title: Text('Private and offline'),
              subtitle: Text('All your data stays on this phone. No account, no server.'),
            ),
          ]),
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 22, 16, 4),
        child: Text(text.toUpperCase(), style: const TextStyle(color: kOrange, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.6)),
      );
}

class BatteryGuideScreen extends StatelessWidget {
  const BatteryGuideScreen({super.key});

  @override
  Widget build(BuildContext context) {
    Widget step(String n, String title, String body) => Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CircleAvatar(radius: 14, backgroundColor: kOrange, child: Text(n, style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w700))),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(body, style: const TextStyle(color: kMuted, height: 1.35)),
              ]),
            ),
          ]),
        );
    return Scaffold(
      appBar: AppBar(title: const Text('Reliable reminders')),
      body: ListView(padding: const EdgeInsets.all(18), children: [
        const Text('Some phones stop apps in the background to save battery, which can delay reminders. Do these once:', style: TextStyle(color: kMuted)),
        const SizedBox(height: 16),
        step('1', 'Allow notifications', 'Settings → Allow notifications in this app, then choose Allow.'),
        step('2', 'Allow alarms & reminders', 'On Android 12+, allow "Alarms & reminders" for exact timing.'),
        step('3', 'Remove battery restriction', 'Tap the button below and choose "Allow" so Life Tracker is not put to sleep.'),
        step('4', 'Allow autostart (Xiaomi, Oppo, Vivo, Realme, OnePlus)', 'In your phone\'s app settings, enable Autostart and set Battery to "No restrictions". Lock the app in Recents.'),
        step('5', 'Test it', 'Use "Send a test notification" in Settings, then close the app and wait for a reminder.'),
        const SizedBox(height: 10),
        FilledButton.icon(
          icon: const Icon(Icons.battery_charging_full),
          label: const Text('Exempt from battery optimization'),
          onPressed: () async {
            await Permission.ignoreBatteryOptimizations.request();
          },
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          icon: const Icon(Icons.settings_applications_outlined),
          label: const Text('Open app settings'),
          onPressed: openAppSettings,
        ),
      ]),
    );
  }
}
