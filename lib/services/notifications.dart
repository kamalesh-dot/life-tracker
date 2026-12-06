import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../app_state.dart';
import '../db/repo.dart';
import '../theme.dart';
import '../util/dates.dart';
import 'maintenance.dart';
import 'quotes.dart';

/// Local notification scheduling. Everything is re-planned by [rescheduleAll]
/// whenever data changes or the app opens, so no background service is needed.
class Notifier {
  static final plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  // id ranges
  static const _quoteBase = 1000; // +0..13
  static const _riskBase = 1100; // +0..6
  static const budgetBase = 1200; // +categoryId
  static const maintNowBase = 1500; // +itemId
  static const _habitBase = 100000; // + id*10 + weekday
  static const _taskBase = 200000; // + taskId
  static const _maintBase = 300000; // + id*2 (+1)
  static const _impBase = 400000; // + id*2 (+1)

  static Future<void> init() async {
    try {
      tzdata.initializeTimeZones();
      try {
        final name = await FlutterTimezone.getLocalTimezone();
        tz.setLocalLocation(tz.getLocation(name));
      } catch (_) {
        tz.setLocalLocation(tz.getLocation('Asia/Kolkata'));
      }
      await plugin.initialize(const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ));
      _ready = true;
    } catch (_) {
      _ready = false;
    }
  }

  static Future<void> requestPermissions() async {
    final android = plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    try {
      await android?.requestNotificationsPermission();
      await android?.requestExactAlarmsPermission();
    } catch (_) {}
  }

  static NotificationDetails _details(String channel, String channelName, String body) => NotificationDetails(
        android: AndroidNotificationDetails(
          channel,
          channelName,
          importance: Importance.high,
          priority: Priority.high,
          color: kOrange,
          styleInformation: BigTextStyleInformation(body),
        ),
      );

  static Future<void> show(int id, String title, String body, {String channel = 'alerts', String channelName = 'Alerts'}) async {
    if (!_ready) return;
    try {
      await plugin.show(id, title, body, _details(channel, channelName, body));
    } catch (_) {}
  }

  static Future<void> schedule(
    int id,
    String title,
    String body,
    DateTime when, {
    String channel = 'reminders',
    String channelName = 'Reminders',
    DateTimeComponents? repeat,
  }) async {
    if (!_ready) return;
    if (when.isBefore(DateTime.now())) return;
    final t = tz.TZDateTime.from(when, tz.local);
    final details = _details(channel, channelName, body);
    try {
      await plugin.zonedSchedule(id, title, body, t, details,
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
          uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
          matchDateTimeComponents: repeat);
    } on PlatformException {
      // Exact alarms not permitted: fall back to inexact.
      try {
        await plugin.zonedSchedule(id, title, body, t, details,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
            matchDateTimeComponents: repeat);
      } catch (_) {}
    } catch (_) {}
  }

  /// A loud alarm: rings on the alarm volume, repeats until dismissed and
  /// can wake the screen. Used for Important items.
  static Future<void> scheduleAlarm(int id, String title, String body, DateTime when) async {
    if (!_ready) return;
    if (when.isBefore(DateTime.now())) return;
    final t = tz.TZDateTime.from(when, tz.local);
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        'important_alarm',
        'Important alarms',
        channelDescription: 'Rings like an alarm for important deadlines',
        importance: Importance.max,
        priority: Priority.max,
        category: AndroidNotificationCategory.alarm,
        fullScreenIntent: true,
        audioAttributesUsage: AudioAttributesUsage.alarm,
        sound: const UriAndroidNotificationSound('content://settings/system/alarm_alert'),
        playSound: true,
        enableVibration: true,
        vibrationPattern: Int64List.fromList([0, 800, 400, 800, 400, 800]),
        additionalFlags: Int32List.fromList([4]), // FLAG_INSISTENT: keep ringing until dismissed
        color: kOrange,
        styleInformation: BigTextStyleInformation(body),
      ),
    );
    for (final mode in [AndroidScheduleMode.alarmClock, AndroidScheduleMode.exactAllowWhileIdle, AndroidScheduleMode.inexactAllowWhileIdle]) {
      try {
        await plugin.zonedSchedule(id, title, body, t, details,
            androidScheduleMode: mode, uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime);
        return;
      } catch (_) {}
    }
  }

  static DateTime _at(int day, int h, int m) {
    final d = keyToDate(day);
    return DateTime(d.year, d.month, d.day, h, m);
  }

  /// Next occurrence of h:m on [weekday] (1..7), or any day when null.
  static DateTime _next(int h, int m, {int? weekday}) {
    final now = DateTime.now();
    var d = DateTime(now.year, now.month, now.day, h, m);
    for (var i = 0; i < 8; i++) {
      final c = DateTime(now.year, now.month, now.day + i, h, m);
      if (c.isAfter(now) && (weekday == null || c.weekday == weekday)) return c;
    }
    return d.add(const Duration(days: 1));
  }

  static bool _busy = false;
  static bool _again = false;

  static Future<void> rescheduleAll() async {
    if (!_ready) return;
    if (_busy) {
      _again = true;
      return;
    }
    _busy = true;
    try {
      await _rescheduleAll();
    } catch (_) {
    } finally {
      _busy = false;
    }
    if (_again) {
      _again = false;
      await rescheduleAll();
    }
  }

  static Future<void> _rescheduleAll() async {
    await plugin.cancelAll();
    final today = todayKey();
    final prefs = Prefs.I;

    // Habit reminders --------------------------------------------------------
    final habits = await db.habitList();
    for (final h in habits) {
      final t = parseTime(h.reminder);
      if (t == null) continue;
      final title = '${h.icon} ${h.name}';
      const body = 'Time for your habit. One tap to check it off.';
      if (h.schedule == 'days') {
        for (final wd in parseDays(h.days)) {
          await schedule(_habitBase + h.id * 10 + wd, title, body, _next(t.$1, t.$2, weekday: wd),
              channel: 'habits', channelName: 'Habit reminders', repeat: DateTimeComponents.dayOfWeekAndTime);
        }
      } else {
        await schedule(_habitBase + h.id * 10, title, body, _next(t.$1, t.$2),
            channel: 'habits', channelName: 'Habit reminders', repeat: DateTimeComponents.time);
      }
    }

    // Task reminders (next 14 days) -----------------------------------------
    final tasks = await db.tasksInRange(today, addDays(today, 14));
    var n = 0;
    for (final task in tasks) {
      if (task.status == 2 || task.day == null) continue;
      final t = parseTime(task.time);
      if (t == null) continue;
      if (n++ > 150) break;
      await schedule(_taskBase + task.id, '📌 ${task.title}', task.notes.isEmpty ? 'Task due at ${fmtTime(task.time)}' : task.notes,
          _at(task.day!, t.$1, t.$2),
          channel: 'tasks', channelName: 'Task reminders');
    }

    // Important items: alarms at the deadline (and an earlier heads-up) ------
    final important = await (db.select(db.importants)..where((i) => i.done.equals(false))).get();
    for (final it in important) {
      final t = parseTime(it.time) ?? (9, 0);
      final due = _at(it.day, t.$1, t.$2);
      await scheduleAlarm(_impBase + it.id * 2, '⏰ ${it.title}', it.notes.isEmpty ? 'Deadline now (${fmtTime(it.time)})' : it.notes, due);
      if (it.leadMin > 0) {
        await scheduleAlarm(_impBase + it.id * 2 + 1, '⏳ Coming up: ${it.title}',
            'Due ${fmtTime(it.time)} (in ${_leadText(it.leadMin)})', due.subtract(Duration(minutes: it.leadMin)));
      }
    }

    // Morning quote (next 14 days, each with that day's quote) --------------
    if (prefs.boolOf('quote_notif', true)) {
      final t = parseTime(prefs.str('quote_time', '07:00')) ?? (7, 0);
      for (var i = 0; i < 14; i++) {
        final day = addDays(today, i);
        final q = await db.quoteOfDay(day);
        if (q == null) break;
        await schedule(_quoteBase + i, '☀️ Quote of the day', '"${q.body}" — ${q.author}', _at(day, t.$1, t.$2),
            channel: 'quotes', channelName: 'Morning quote');
      }
    }

    // Streak at risk warning ------------------------------------------------
    if (prefs.boolOf('risk_notif', true)) {
      final t = parseTime(prefs.str('risk_time', '20:00')) ?? (20, 0);
      final stats = await db.loadStats();
      for (var i = 0; i < 7; i++) {
        final day = addDays(today, i);
        if (i == 0 && stats.todayDue > 0 && stats.todayScore >= prefs.threshold) continue;
        await schedule(
            _riskBase + i,
            '🔥 Streak at risk',
            i == 0 && stats.current > 0
                ? 'Your ${stats.current}-day streak needs ${prefs.threshold}% today. You are at ${stats.todayScore.round()}%.'
                : 'Check in before the day ends to keep your streak going.',
            _at(day, t.$1, t.$2),
            channel: 'streak',
            channelName: 'Streak warnings');
      }
    }

    // Maintenance (date based) ----------------------------------------------
    final items = await (db.select(db.maintenanceItems)..where((m) => m.active.equals(true))).get();
    for (final it in items) {
      final due = nextDueDay(it);
      if (due == null) continue;
      final before = addDays(due, -it.remindDays);
      await schedule(_maintBase + it.id * 2, '${it.icon} ${it.name} due soon', 'Due on ${fmtDay(due)}.', _at(before, 9, 0),
          channel: 'maintenance', channelName: 'Maintenance');
      await schedule(_maintBase + it.id * 2 + 1, '${it.icon} ${it.name} due today', 'Mark it done in Life Tracker once handled.', _at(due, 9, 0),
          channel: 'maintenance', channelName: 'Maintenance');
    }
  }

  static String _leadText(int min) {
    if (min >= 1440 && min % 1440 == 0) return '${min ~/ 1440} day${min ~/ 1440 > 1 ? 's' : ''}';
    if (min >= 60 && min % 60 == 0) return '${min ~/ 60} hour${min ~/ 60 > 1 ? 's' : ''}';
    return '$min min';
  }
}
