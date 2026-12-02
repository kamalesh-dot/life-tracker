import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

import 'db/database.dart';

/// The single app database instance.
late AppDatabase db;

/// Key/value settings cached in memory and persisted in the Settings table.
class Prefs extends ChangeNotifier {
  Prefs._();
  static final Prefs I = Prefs._();

  final Map<String, String> _m = {};

  Future<void> load() async {
    final rows = await db.select(db.settings).get();
    _m
      ..clear()
      ..addEntries(rows.map((r) => MapEntry(r.key, r.value)));
  }

  String? get(String k) => _m[k];
  String str(String k, String def) => _m[k] ?? def;
  int intOf(String k, int def) => int.tryParse(_m[k] ?? '') ?? def;
  bool boolOf(String k, bool def) => _m[k] == null ? def : _m[k] == '1';

  Future<void> set(String k, String? v) async {
    if (v == null) {
      _m.remove(k);
      await (db.delete(db.settings)..where((t) => t.key.equals(k))).go();
    } else {
      _m[k] = v;
      await db.into(db.settings).insertOnConflictUpdate(SettingsCompanion.insert(key: k, value: v));
    }
    notifyListeners();
  }

  Future<void> setBool(String k, bool v) => set(k, v ? '1' : '0');
  Future<void> setInt(String k, int v) => set(k, '$v');

  // Common settings ---------------------------------------------------------
  int get threshold => intOf('threshold', 70);
  String get currency => str('currency', '₹');

  List<String> get monthTemplate {
    final raw = get('month_template');
    if (raw == null) return const ['Read 2 Books', 'Garden Clean'];
    try {
      return (jsonDecode(raw) as List).map((e) => e.toString()).toList();
    } catch (_) {
      return const [];
    }
  }
}

final _moneyFmt = NumberFormat.decimalPattern('en_IN');

String money(double v, {bool sign = false}) {
  final s = _moneyFmt.format(v.abs().round());
  final prefix = sign ? (v < 0 ? '-' : '+') : (v < 0 ? '-' : '');
  return '$prefix${Prefs.I.currency}$s';
}
