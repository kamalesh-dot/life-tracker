import 'package:intl/intl.dart';

/// Days are stored as int keys: yyyymmdd (e.g. 20261201).
/// Months are stored as int keys: yyyymm (e.g. 202612).

int dayKey(DateTime d) => d.year * 10000 + d.month * 100 + d.day;
int todayKey() => dayKey(DateTime.now());
DateTime keyToDate(int k) => DateTime(k ~/ 10000, (k ~/ 100) % 100, k % 100);
DateTime _utc(int k) => DateTime.utc(k ~/ 10000, (k ~/ 100) % 100, k % 100);

int addDays(int k, int n) {
  final d = keyToDate(k);
  return dayKey(DateTime(d.year, d.month, d.day + n));
}

int daysBetween(int a, int b) => _utc(b).difference(_utc(a)).inDays;
int weekdayOf(int k) => keyToDate(k).weekday; // 1 = Mon … 7 = Sun
bool isSunday(int k) => weekdayOf(k) == DateTime.sunday;
int weekStart(int k) => addDays(k, -(weekdayOf(k) - 1)); // Monday

int monthOf(int dayK) => dayK ~/ 100;
int monthKeyOf(DateTime d) => d.year * 100 + d.month;
int currentMonthKey() => monthKeyOf(DateTime.now());
int monthFirstDay(int m) => m * 100 + 1;
int monthLastDay(int m) => dayKey(DateTime(m ~/ 100, m % 100 + 1, 0));
int daysInMonth(int m) => monthLastDay(m) % 100;
int addMonths(int m, int n) => monthKeyOf(DateTime(m ~/ 100, m % 100 + n, 1));

String fmtDay(int k, [String pattern = 'EEE, d MMM']) => DateFormat(pattern).format(keyToDate(k));
String fmtMonth(int m, [String pattern = 'MMMM yyyy']) =>
    DateFormat(pattern).format(DateTime(m ~/ 100, m % 100));
String monthName(int m) => DateFormat('MMMM').format(DateTime(m ~/ 100, m % 100));

String relDay(int k) {
  final t = todayKey();
  if (k == t) return 'Today';
  if (k == addDays(t, 1)) return 'Tomorrow';
  if (k == addDays(t, -1)) return 'Yesterday';
  return fmtDay(k);
}

String fmtMinutes(int min) {
  if (min < 60) return '${min}m';
  final m = min % 60;
  return m == 0 ? '${min ~/ 60}h' : '${min ~/ 60}h ${m}m';
}

String fmtHours(int min) => (min / 60).toStringAsFixed(min % 60 == 0 ? 0 : 1);

Set<int> parseDays(String s) =>
    s.split(',').map((e) => int.tryParse(e.trim())).whereType<int>().toSet();

String joinDays(Iterable<int> days) => (days.toList()..sort()).join(',');

const weekdayShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const weekdayLetter = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

/// "HH:mm" -> (h, m)
(int, int)? parseTime(String? s) {
  if (s == null || !s.contains(':')) return null;
  final p = s.split(':');
  final h = int.tryParse(p[0]);
  final m = int.tryParse(p[1]);
  if (h == null || m == null) return null;
  return (h, m);
}

String fmtTime(String? s) {
  final t = parseTime(s);
  if (t == null) return '';
  return DateFormat.jm().format(DateTime(2000, 1, 1, t.$1, t.$2));
}

String timeStr(int h, int m) => '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
