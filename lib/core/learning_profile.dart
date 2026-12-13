import 'dart:convert';

import 'package:englishak_core/englishak_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'services.dart';

typedef WeeklyChallenge = ({String title, String description, int goal, int done, bool review});
typedef LearningBadge = ({String title, String description, String icon, bool earned});

class LearningProfile {
  final int mastered, xp, record;
  final int? next;
  final String mastery;
  final WeeklyChallenge weekly;
  final List<LearningBadge> badges;

  const LearningProfile(this.mastered, this.xp, this.record, this.next, this.mastery, this.weekly, this.badges);
}

final _rules = rootBundle.loadString('assets/effects/learning.json').then((data) => jsonDecode(data) as Map);

Future<String?> levelMilestone(int mastered) async {
  final tiers = (await _rules)['mastery'] as List;
  for (final List tier in tiers) {
    if (mastered > 0 && tier[0] == mastered) return tier[1] as String;
  }
  return null;
}

final learningProfileProvider = FutureProvider.autoDispose<LearningProfile>((ref) async {
  ref.watch(refreshProvider);
  final service = ref.read(servicesProvider);
  final store = service.store;
  final engine = service.engine;
  final rules = await _rules;
  final week = await engine.week();
  final today = engine.today;
  final scores = (await store.progressRows()).map((row) => row.best);
  final mastered = scores.where((value) => value >= 90).length;
  final aggregates = (await store.db.rawQuery(
    "SELECT (SELECT COALESCE(MAX(n),0) FROM (SELECT COUNT(*) AS n FROM events WHERE kind='item_correct' GROUP BY day)) AS record,"
    ' (SELECT COALESCE(MAX(n),0) FROM (SELECT COUNT(*) AS n FROM user_days '
    "GROUP BY date(day, '-' || ((CAST(strftime('%w',day) AS INTEGER)+1)%7) || ' days'))) AS weeklyDays",
  ))
      .single;
  final counts = await store.db.rawQuery(
    "SELECT kind,COUNT(DISTINCT item_id) AS n FROM events WHERE day>=? AND day<=? AND kind IN ('review_first','item_correct') GROUP BY kind",
    [week.weekStart, today],
  );
  final weekly = {for (final row in counts) row['kind']: row['n'] as int};
  final record = aggregates['record'] as int;
  final metrics = {
    'passed': scores.where(lessonPassed).length,
    'mastered': mastered,
    'stamps': (await store.stamps()).length,
    'record': record,
    'weeklyDays': aggregates['weeklyDays'] as int,
  };
  final badges = [
    for (final List row in rules['badges'] as List)
      (title: row[2] as String, description: row[3] as String, icon: row[4] as String, earned: (metrics[row[0]] ?? 0) >= (row[1] as int)),
  ];
  final tiers = rules['mastery'] as List;
  final index = tiers.lastIndexWhere((row) => mastered >= (row[0] as int));
  final weeks = DateTime.parse('${week.weekStart}T00:00:00Z').difference(DateTime.utc(2024, 1, 6)).inDays ~/ 7;
  final schedule = rules['weekly'] as List;
  final task = schedule[weeks % schedule.length] as List;
  final done = switch (task[0]) { 'review' => (weekly['review_first'] ?? 0), 'days' => week.days, _ => (weekly['item_correct'] ?? 0) };
  return LearningProfile(
      mastered,
      await store.totalXp(),
      record,
      index + 1 < tiers.length ? tiers[index + 1][0] as int : null,
      tiers[index][1] as String,
      (title: task[2] as String, description: task[3] as String, goal: task[1] as int, done: done, review: task[4] == 'review'),
      badges);
});
