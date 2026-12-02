import 'dart:math' as math;

import 'package:drift/drift.dart';

import '../db/repo.dart';
import '../util/dates.dart';

const quoteCategories = ['discipline', 'study', 'fitness', 'finance', 'mindset'];

extension QuoteRepo on AppDatabase {
  Future<List<Quote>> allQuotes() => (select(quotes)..orderBy([(q) => OrderingTerm.asc(q.id)])).get();

  /// Deterministic quote for a day (rotates automatically every day).
  Future<Quote?> quoteOfDay(int day, {String? category}) async {
    var list = await allQuotes();
    if (category != null) {
      final filtered = list.where((q) => q.category == category).toList();
      if (filtered.isNotEmpty) list = filtered;
    }
    if (list.isEmpty) return null;
    final idx = (daysBetween(20000101, day) * 7919 + (category?.length ?? 0) * 31) % list.length;
    return list[idx];
  }

  Future<Quote?> randomQuote({String? category, int? excludeId}) async {
    var list = await allQuotes();
    if (category != null) list = list.where((q) => q.category == category).toList();
    if (excludeId != null && list.length > 1) list = list.where((q) => q.id != excludeId).toList();
    if (list.isEmpty) return null;
    return list[math.Random().nextInt(list.length)];
  }

  Future<void> toggleFavorite(Quote q) =>
      (update(quotes)..where((x) => x.id.equals(q.id))).write(QuotesCompanion(favorite: Value(!q.favorite)));
}

/// Picks the category of the context-aware quote shown on the Today screen.
/// Returns (category, banner text) or null when the normal quote applies.
(String, String)? quoteContext({required bool atRisk, required bool newRecord, required double yesterdayScore, required bool yesterdayTracked}) {
  if (newRecord) return ('mindset', '🏆 New streak record! Keep it alive.');
  if (atRisk) return ('discipline', '⚠️ Your streak is at risk today.');
  if (yesterdayTracked && yesterdayScore < 40) return ('mindset', '🌱 Yesterday was tough. Fresh start today.');
  return null;
}
