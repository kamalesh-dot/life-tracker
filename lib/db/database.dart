import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3_flutter_libs/sqlite3_flutter_libs.dart';

import 'seed.dart';

part 'database.g.dart';

// ---------------------------------------------------------------------------
// Tables. Days are int keys yyyymmdd, months are int keys yyyymm.
// ---------------------------------------------------------------------------

@DataClassName('Quote')
class Quotes extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get body => text()();
  TextColumn get author => text().withDefault(const Constant(''))();
  TextColumn get category => text().withDefault(const Constant('mindset'))();
  BoolColumn get favorite => boolean().withDefault(const Constant(false))();
  BoolColumn get custom => boolean().withDefault(const Constant(false))();
}

@DataClassName('Habit')
class Habits extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get icon => text().withDefault(const Constant('✅'))();

  /// habit | selfcare | sunday
  TextColumn get kind => text().withDefault(const Constant('habit'))();

  /// daily | days | weekly
  TextColumn get schedule => text().withDefault(const Constant('daily'))();

  /// for schedule=days: comma separated weekdays 1..7 (Mon..Sun)
  TextColumn get days => text().withDefault(const Constant(''))();

  /// for schedule=weekly: times per week
  IntColumn get weeklyTarget => integer().withDefault(const Constant(3))();

  /// daily target when unit is set (e.g. 8 glasses, 20 min)
  IntColumn get target => integer().withDefault(const Constant(1))();

  /// '' = simple checkbox, 'times' = count, 'min' = duration
  TextColumn get unit => text().withDefault(const Constant(''))();
  TextColumn get reminder => text().nullable()();
  IntColumn get color => integer().withDefault(const Constant(0xFFFF8A3D))();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  IntColumn get startDay => integer().withDefault(const Constant(0))();
}

@DataClassName('HabitLog')
class HabitLogs extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get habitId => integer()();
  IntColumn get day => integer()();
  IntColumn get value => integer().withDefault(const Constant(0))();
  BoolColumn get done => boolean().withDefault(const Constant(false))();

  @override
  List<Set<Column>> get uniqueKeys => [
        {habitId, day}
      ];
}

@DataClassName('Task')
class Tasks extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text()();
  TextColumn get notes => text().withDefault(const Constant(''))();
  IntColumn get day => integer().nullable()();
  TextColumn get time => text().nullable()();

  /// 0 low, 1 normal, 2 high, 3 urgent
  IntColumn get priority => integer().withDefault(const Constant(1))();

  /// 0 not started, 1 in progress, 2 done
  IntColumn get status => integer().withDefault(const Constant(0))();
  IntColumn get recurringId => integer().nullable()();
  DateTimeColumn get completedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  /// Planned length in minutes, used by the daily schedule.
  IntColumn get durationMin => integer().withDefault(const Constant(30))();
}

@DataClassName('RecurringTask')
class RecurringTasks extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text()();
  TextColumn get notes => text().withDefault(const Constant(''))();
  IntColumn get priority => integer().withDefault(const Constant(1))();
  TextColumn get time => text().nullable()();

  /// daily | weekly | days
  TextColumn get rule => text().withDefault(const Constant('daily'))();
  TextColumn get days => text().withDefault(const Constant(''))();
  IntColumn get startDay => integer().withDefault(const Constant(0))();
  IntColumn get lastGenerated => integer().withDefault(const Constant(0))();
  BoolColumn get active => boolean().withDefault(const Constant(true))();
}

/// One automatically created entry per day: score + note.
@DataClassName('DayRecord')
class Days extends Table {
  IntColumn get day => integer()();
  RealColumn get score => real().withDefault(const Constant(0.0))();
  IntColumn get doneCount => integer().withDefault(const Constant(0))();
  IntColumn get dueCount => integer().withDefault(const Constant(0))();
  TextColumn get note => text().withDefault(const Constant(''))();
  TextColumn get review => text().withDefault(const Constant(''))();

  @override
  Set<Column> get primaryKey => {day};
}

@DataClassName('Goal')
class Goals extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get month => integer()();
  TextColumn get title => text()();
  BoolColumn get done => boolean().withDefault(const Constant(false))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  IntColumn get carriedFrom => integer().nullable()();
}

@DataClassName('MonthPage')
class Months extends Table {
  IntColumn get month => integer()();
  TextColumn get motto => text().withDefault(const Constant(''))();
  TextColumn get banner => text().nullable()();
  BoolColumn get carryHandled => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {month};
}

@DataClassName('Subject')
class Subjects extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  IntColumn get color => integer().withDefault(const Constant(0xFFFF8A3D))();
  IntColumn get weeklyTargetMin => integer().withDefault(const Constant(300))();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
}

@DataClassName('Topic')
class Topics extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get subjectId => integer()();
  TextColumn get name => text()();
  IntColumn get progress => integer().withDefault(const Constant(0))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
}

@DataClassName('StudySession')
class StudySessions extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get subjectId => integer()();
  IntColumn get topicId => integer().nullable()();
  IntColumn get day => integer()();
  IntColumn get minutes => integer()();
  TextColumn get note => text().withDefault(const Constant(''))();
}

/// Study table row: what was (or will be) covered on a day.
/// status: 0 planned, 1 in progress, 2 done, 3 revise
@DataClassName('StudyLog')
class StudyLogs extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get subjectId => integer()();
  IntColumn get day => integer()();
  TextColumn get topic => text()();
  IntColumn get questions => integer().withDefault(const Constant(0))();
  IntColumn get status => integer().withDefault(const Constant(0))();
  TextColumn get note => text().withDefault(const Constant(''))();

  /// Linked to-do task (created when the row is planned for a day).
  IntColumn get taskId => integer().nullable()();
}

/// Important items with a deadline that ring an alarm.
@DataClassName('ImportantItem')
class Importants extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text()();
  TextColumn get notes => text().withDefault(const Constant(''))();
  IntColumn get day => integer()();
  TextColumn get time => text().withDefault(const Constant('09:00'))();

  /// Extra heads-up alarm this many minutes before the deadline (0 = none).
  IntColumn get leadMin => integer().withDefault(const Constant(60))();
  BoolColumn get done => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

@DataClassName('Hobby')
class Hobbies extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get icon => text().withDefault(const Constant('🎨'))();
  TextColumn get goal => text().withDefault(const Constant(''))();
  IntColumn get weeklyTargetMin => integer().withDefault(const Constant(120))();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
}

@DataClassName('HobbyLog')
class HobbyLogs extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get hobbyId => integer()();
  IntColumn get day => integer()();
  IntColumn get minutes => integer().withDefault(const Constant(0))();
  TextColumn get note => text().withDefault(const Constant(''))();
}

@DataClassName('BucketItem')
class BucketItems extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text()();
  TextColumn get category => text().withDefault(const Constant('Life'))();
  IntColumn get targetDay => integer().nullable()();
  BoolColumn get done => boolean().withDefault(const Constant(false))();
  IntColumn get completedDay => integer().nullable()();
  TextColumn get note => text().withDefault(const Constant(''))();
}

@DataClassName('MoneyTx')
class Transactions extends Table {
  IntColumn get id => integer().autoIncrement()();
  RealColumn get amount => real()();
  BoolColumn get income => boolean().withDefault(const Constant(false))();
  IntColumn get categoryId => integer()();
  IntColumn get day => integer()();
  TextColumn get note => text().withDefault(const Constant(''))();
  TextColumn get method => text().withDefault(const Constant('UPI'))();
}

/// Categories double as budgets: `budget` is the monthly limit (0 = none).
@DataClassName('TxCategory')
class Categories extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get icon => text().withDefault(const Constant('📦'))();
  IntColumn get color => integer().withDefault(const Constant(0xFFFF8A3D))();
  BoolColumn get income => boolean().withDefault(const Constant(false))();
  RealColumn get budget => real().withDefault(const Constant(0.0))();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
}

@DataClassName('MaintItem')
class MaintenanceItems extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// bike | home
  TextColumn get asset => text()();
  TextColumn get name => text()();
  TextColumn get icon => text().withDefault(const Constant('🔧'))();
  IntColumn get intervalKm => integer().nullable()();
  IntColumn get intervalDays => integer().nullable()();
  IntColumn get lastKm => integer().nullable()();
  IntColumn get lastDay => integer().nullable()();

  /// Fixed expiry date (insurance, PUC). Overrides interval when set.
  IntColumn get expiryDay => integer().nullable()();
  IntColumn get remindDays => integer().withDefault(const Constant(7))();
  IntColumn get remindKm => integer().withDefault(const Constant(200))();
  TextColumn get note => text().withDefault(const Constant(''))();
  BoolColumn get active => boolean().withDefault(const Constant(true))();
}

@DataClassName('ServiceLog')
class ServiceLogs extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get itemId => integer().nullable()();
  TextColumn get asset => text()();
  TextColumn get title => text().withDefault(const Constant(''))();
  IntColumn get day => integer()();
  IntColumn get odometer => integer().nullable()();
  RealColumn get cost => real().withDefault(const Constant(0.0))();
  TextColumn get note => text().withDefault(const Constant(''))();
}

@DataClassName('OdoLog')
class OdoLogs extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get day => integer()();
  IntColumn get km => integer()();
}

@DataClassName('PageTemplate')
class Templates extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get dbId => integer().nullable()();
  TextColumn get name => text()();
  TextColumn get icon => text().withDefault(const Constant('📄'))();
  TextColumn get valuesJson => text().withDefault(const Constant('{}'))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  TextColumn get checklistJson => text().withDefault(const Constant('[]'))();
}

@DataClassName('CustomDb')
class CustomDbs extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get icon => text().withDefault(const Constant('🗂️'))();

  /// [{"name": "Status", "type": "status", "options": ["Not started", ...]}]
  TextColumn get fieldsJson => text().withDefault(const Constant('[]'))();
}

@DataClassName('DbEntry')
class Entries extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get dbId => integer()();
  TextColumn get title => text().withDefault(const Constant(''))();
  TextColumn get icon => text().withDefault(const Constant('📄'))();
  TextColumn get cover => text().nullable()();
  TextColumn get valuesJson => text().withDefault(const Constant('{}'))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  TextColumn get checklistJson => text().withDefault(const Constant('[]'))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
}

@DataClassName('SettingRow')
class Settings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

// ---------------------------------------------------------------------------

@DriftDatabase(tables: [
  Quotes,
  Habits,
  HabitLogs,
  Tasks,
  RecurringTasks,
  Days,
  Goals,
  Months,
  Subjects,
  Topics,
  StudySessions,
  StudyLogs,
  Importants,
  Hobbies,
  HobbyLogs,
  BucketItems,
  Transactions,
  Categories,
  MaintenanceItems,
  ServiceLogs,
  OdoLogs,
  Templates,
  CustomDbs,
  Entries,
  Settings,
])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await customStatement('CREATE INDEX IF NOT EXISTS idx_tasks_day ON tasks (day)');
          await customStatement('CREATE INDEX IF NOT EXISTS idx_logs_day ON habit_logs (day)');
          await customStatement('CREATE INDEX IF NOT EXISTS idx_tx_day ON transactions (day)');
          await customStatement('CREATE INDEX IF NOT EXISTS idx_study_day ON study_sessions (day)');
          await seedDatabase(this);
        },
        onUpgrade: (m, from, to) async {
          // Existing data is kept: only new tables / columns are added.
          if (from < 2) {
            await m.createTable(studyLogs);
            await m.createTable(importants);
            await m.addColumn(tasks, tasks.durationMin);
          }
        },
      );

  /// Emits [load]'s result now and again whenever any table changes.
  Stream<T> watchAny<T>(Future<T> Function() load) async* {
    yield await load();
    await for (final _ in tableUpdates(const TableUpdateQuery.any())) {
      yield await load();
    }
  }

  static Future<File> databaseFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File(p.join(dir.path, 'life_tracker.sqlite'));
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    if (Platform.isAndroid) {
      await applyWorkaroundToOpenSqlite3OnOldAndroidVersions();
    }
    final file = await AppDatabase.databaseFile();
    return NativeDatabase.createInBackground(file);
  });
}
