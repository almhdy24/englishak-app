/// Storage interface (implemented by sqflite in the app, in memory for tests).
/// Tables mirror the web: progress, user_days, review_items, mistakes, stamps, game_scores, events.
library;

class ReviewRow {
  final int box, dueAt, streak, lastSeen;
  const ReviewRow(this.box, this.dueAt, this.streak, this.lastSeen);
}

class ProgressRow {
  final String lessonId;
  final int best, attempts, lastAt;
  const ProgressRow(this.lessonId, this.best, this.attempts, this.lastAt);
}

class StampRow {
  final String unitKey;
  final int best, earnedAt;
  const StampRow(this.unitKey, this.best, this.earnedAt);
}

class EventRow {
  final String day, kind, itemId;
  final int n;
  const EventRow(this.day, this.kind, this.itemId, this.n);
}

abstract class LearningStore {
  Future<ReviewRow?> review(String itemId);
  Future<void> upsertReview(String itemId, int box, int dueAt, int streak, int lastSeen);
  /// item ids with due_at <= now ordered by box ASC, due_at ASC (max 300)
  Future<List<String>> dueIds(int now);
  Future<int> dueCount(int now);
  Future<int> reviewCount();

  Future<void> mistakeInc(String itemId, int now);
  Future<void> mistakeDelete(String itemId);
  /// ordered by last_at ASC
  Future<List<String>> mistakeIds();
  Future<int> mistakesCount();

  Future<void> eventInc(String day, String kind, String itemId, int n);
  Future<List<EventRow>> events({required String sinceDay, required Set<String> kinds});

  Future<int?> bestScore(String lessonId);
  /// best = max(best, score), attempts + 1, last_at = now
  Future<void> saveProgress(String lessonId, int score, int now);
  Future<List<ProgressRow>> progressRows();

  Future<Map<String, StampRow>> stamps();
  Future<StampRow?> stamp(String unitKey);
  Future<void> insertStamp(String unitKey, int best, int now);
  Future<void> updateStampBest(String unitKey, int best);

  Future<void> addDayXp(String day, int xp);
  Future<List<String>> practiceDays({required String sinceDay});
  Future<int> totalXp();

  Future<({int best, int plays})> recordGame(String game, int points);
  Future<Map<String, ({int best, int plays})>> gameScores();
}

/// In-memory store for tests and previews.
class MemoryStore implements LearningStore {
  final reviews = <String, ReviewRow>{};
  final mistakes = <String, (int, int)>{}; // count, lastAt
  final eventsMap = <String, int>{}; // "day|kind|item" → n
  final progress = <String, ProgressRow>{};
  final stampMap = <String, StampRow>{};
  final days = <String, int>{};
  final games = <String, ({int best, int plays})>{};
  int _seq = 0; // keeps insertion order stable for equal timestamps

  @override
  Future<ReviewRow?> review(String itemId) async => reviews[itemId];
  @override
  Future<void> upsertReview(String itemId, int box, int dueAt, int streak, int lastSeen) async =>
      reviews[itemId] = ReviewRow(box, dueAt, streak, lastSeen);
  @override
  Future<List<String>> dueIds(int now) async {
    final l = reviews.entries.where((e) => e.value.dueAt <= now).toList()
      ..sort((a, b) {
        final c = a.value.box.compareTo(b.value.box);
        return c != 0 ? c : a.value.dueAt.compareTo(b.value.dueAt);
      });
    return l.take(300).map((e) => e.key).toList();
  }

  @override
  Future<int> dueCount(int now) async => reviews.values.where((r) => r.dueAt <= now).length;
  @override
  Future<int> reviewCount() async => reviews.length;
  @override
  Future<void> mistakeInc(String itemId, int now) async {
    final m = mistakes[itemId];
    mistakes[itemId] = ((m?.$1 ?? 0) + 1, now);
  }

  @override
  Future<void> mistakeDelete(String itemId) async => mistakes.remove(itemId);
  @override
  Future<List<String>> mistakeIds() async {
    final l = mistakes.entries.toList()..sort((a, b) => a.value.$2.compareTo(b.value.$2));
    return l.map((e) => e.key).toList();
  }

  @override
  Future<int> mistakesCount() async => mistakes.length;
  @override
  Future<void> eventInc(String day, String kind, String itemId, int n) async {
    final k = '$day|$kind|$itemId';
    eventsMap[k] = (eventsMap[k] ?? 0) + n;
  }

  @override
  Future<List<EventRow>> events({required String sinceDay, required Set<String> kinds}) async => [
        for (final e in eventsMap.entries)
          if (e.key.split('|')[0].compareTo(sinceDay) >= 0 && kinds.contains(e.key.split('|')[1]))
            EventRow(e.key.split('|')[0], e.key.split('|')[1], e.key.split('|')[2], e.value)
      ];
  @override
  Future<int?> bestScore(String lessonId) async => progress[lessonId]?.best;
  @override
  Future<void> saveProgress(String lessonId, int score, int now) async {
    final p = progress[lessonId];
    progress[lessonId] = ProgressRow(lessonId, p == null ? score : (score > p.best ? score : p.best), (p?.attempts ?? 0) + 1, now * 1000 + (_seq++ % 1000));
  }

  @override
  Future<List<ProgressRow>> progressRows() async => progress.values.toList();
  @override
  Future<Map<String, StampRow>> stamps() async => Map.of(stampMap);
  @override
  Future<StampRow?> stamp(String unitKey) async => stampMap[unitKey];
  @override
  Future<void> insertStamp(String unitKey, int best, int now) async => stampMap[unitKey] = StampRow(unitKey, best, now);
  @override
  Future<void> updateStampBest(String unitKey, int best) async {
    final s = stampMap[unitKey]!;
    stampMap[unitKey] = StampRow(unitKey, best, s.earnedAt);
  }

  @override
  Future<void> addDayXp(String day, int xp) async => days[day] = (days[day] ?? 0) + xp;
  @override
  Future<List<String>> practiceDays({required String sinceDay}) async =>
      (days.keys.where((d) => d.compareTo(sinceDay) >= 0).toList()..sort());
  @override
  Future<int> totalXp() async => days.values.fold<int>(0, (a, b) => a + b);
  @override
  Future<({int best, int plays})> recordGame(String game, int points) async {
    final g = games[game];
    return games[game] = (best: g == null || points > g.best ? points : g.best, plays: (g?.plays ?? 0) + 1);
  }

  @override
  Future<Map<String, ({int best, int plays})>> gameScores() async => Map.of(games);
}
