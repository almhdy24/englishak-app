/// Leitner scheduling, ported from src/learning.php leitner_next().
library;

/// Box → days until next review.
const leitnerDays = {1: 1, 2: 2, 3: 4, 4: 7, 5: 14};
const mistakeClear = 3;
const reviewSize = 12;

/// Answer values: 1 = first-try correct, 2 = correct with hint (keeps box), 0 = wrong or skipped.
class Leitner {
  final int box;
  final int dueAt; // unix seconds
  final int streak;
  const Leitner(this.box, this.dueAt, this.streak);

  @override
  String toString() => 'Leitner(box: $box, due: $dueAt, streak: $streak)';
}

Leitner leitnerNext({int? prevBox, int? prevStreak, required int ok, required int now}) {
  int box, streak;
  if (prevBox == null) {
    box = ok == 1 ? 2 : 1;
    streak = ok == 1 ? 1 : 0;
  } else {
    box = prevBox;
    streak = prevStreak ?? 0;
    if (ok == 1) {
      box = box + 1 > 5 ? 5 : box + 1;
      streak++;
    } else if (ok == 0) {
      box = 1;
      streak = 0;
    } else {
      box = box < 1 ? 1 : box;
    }
  }
  return Leitner(box, now + leitnerDays[box]! * 86400, streak);
}

/// Round-robin across groups (units) — interleaving. Mirrors interleave() in learning.php.
List<T> interleave<T>(Map<String, List<T>> groups, int limit) {
  final g = {
    for (final e in groups.entries)
      if (e.value.isNotEmpty) e.key: List<T>.of(e.value)
  };
  final out = <T>[];
  while (out.length < limit && g.isNotEmpty) {
    for (final k in g.keys.toList()) {
      out.add(g[k]!.removeAt(0));
      if (g[k]!.isEmpty) g.remove(k);
      if (out.length >= limit) break;
    }
  }
  return out;
}
