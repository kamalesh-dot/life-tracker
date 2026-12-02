import 'package:flutter_test/flutter_test.dart';
import 'package:life_tracker/util/dates.dart';

void main() {
  test('day keys round-trip', () {
    final k = dayKey(DateTime(2026, 12, 1));
    expect(k, 20261201);
    expect(addDays(k, -1), 20261130);
    expect(monthLastDay(202602), 20260228);
  });
}
