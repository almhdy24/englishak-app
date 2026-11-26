/// Weekly goal without anxiety, ported from week_progress() in src/learning.php.
/// Days are Khartoum calendar days ("YYYY-MM-DD"); the week starts on Saturday.
library;

import 'arabic.dart';

const weekGoalDays = 4;

String dayKey(DateTime khartoumWall) =>
    '${khartoumWall.year.toString().padLeft(4, '0')}-${khartoumWall.month.toString().padLeft(2, '0')}-${khartoumWall.day.toString().padLeft(2, '0')}';

/// Today's day key in Khartoum for a UTC instant.
String todayKey(DateTime utcNow) => dayKey(toKhartoum(utcNow));

DateTime _parse(String d) => DateTime.utc(int.parse(d.substring(0, 4)), int.parse(d.substring(5, 7)), int.parse(d.substring(8, 10)));
String _shift(String d, int days) => dayKey(_parse(d).add(Duration(days: days)));

/// Saturday that starts the week containing [day].
String weekStart(String day) {
  final dow = _parse(day).weekday % 7; // Sunday 0 … Saturday 6 (PHP date('w'))
  final sinceSat = (dow + 1) % 7;
  return _shift(day, -sinceSat);
}

class WeekProgress {
  final int days, goal, weeks;
  final bool met;
  final String weekStart;
  final List<String> practised;
  const WeekProgress(this.days, this.goal, this.met, this.weeks, this.weekStart, this.practised);
}

/// [allDays] = practice days (any order). One missed week is frozen automatically; we never show loss.
WeekProgress weekProgress(Iterable<String> allDays, String today) {
  final start = weekStart(today);
  final days = allDays.toSet();
  final thisWeek = days.where((d) => d.compareTo(start) >= 0 && d.compareTo(today) <= 0).toList()..sort();
  var weeks = 0;
  var freezeUsed = false;
  for (var w = 1; w <= 12; w++) {
    final ws = _shift(start, -7 * w);
    final we = _shift(start, -7 * (w - 1));
    final n = days.where((d) => d.compareTo(ws) >= 0 && d.compareTo(we) < 0).length;
    if (n >= weekGoalDays) {
      weeks++;
      continue;
    }
    if (!freezeUsed) {
      freezeUsed = true;
      continue;
    }
    break;
  }
  final met = thisWeek.length >= weekGoalDays;
  if (met) weeks++;
  return WeekProgress(thisWeek.length, weekGoalDays, met, weeks, start, thisWeek);
}
