# Life Tracker

Private, offline-first Android app (Flutter + Drift/SQLite). Dark mode with orange accents.
No account, no server, no backup service, no lock screen.

Bottom navigation: **Today · Calendar · Trackers · Finance · Insights**.

## Get the APK (free, no PC setup)

1. Create a new GitHub repository and push this folder to it (`main` branch).
2. Open **Actions → Build APK → Run workflow**. After ~6 minutes download `LifeTracker-apk` from the run.
3. Copy the `.apk` to your phone and install it (allow "install unknown apps").

To publish a release that Obtainium can follow: `git tag v1.0.0 && git push --tags`.

### Signing (recommended, so updates install over the old version)

```
keytool -genkey -v -keystore release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias life
base64 -w0 release.jks      # copy the output
```

Add these repository secrets: `KEYSTORE_BASE64`, `KEYSTORE_PASSWORD`, `KEY_ALIAS` (= `life`), `KEY_PASSWORD`.
Keep `release.jks` safe. Without the secrets the APK is signed with a debug key and updates need an uninstall first.

## Build locally

```
flutter create --platforms=android --project-name life_tracker --org com.lifetracker .
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter run          # or: flutter build apk --release
```

## What is inside

| Area | Where |
|---|---|
| Month dashboard, banner, motto, goals, score, streak, quote, carry-over | `screens/today` |
| Tasks, recurring tasks, status, priority, reschedule | `screens/today/task_edit.dart`, `widgets/task_tile.dart` |
| Calendar (Calendar / Table / Board), day detail | `screens/calendar` |
| Habits, selfcare, Sunday routine, heatmap, streaks, reminders | `screens/habits`, `screens/trackers/sunday_screen.dart` |
| Streak/score engine, levels | `db/repo.dart` |
| Study (subjects, topics, timer, weekly report), Hobbies, Bucket list | `screens/study`, `screens/trackers` |
| Finance (entries, budgets, reports, insights, CSV) | `screens/finance`, `services/finance.dart` |
| Bike and Home maintenance | `screens/maintenance`, `services/maintenance.dart` |
| Monthly record, trends, badges | `screens/insights` |
| Quotes (categories, favourites, own quotes, context-aware) | `screens/trackers/quotes_screen.dart`, `services/quotes.dart` |
| Custom Notion-style databases, templates | `screens/custom` |
| Notifications and battery guide | `services/notifications.dart`, `screens/settings` |

## Status

Written without access to a Flutter compiler. The first CI run is the first real compile, so expect to
fix a few small errors; paste the Actions log and they can be sorted quickly.
