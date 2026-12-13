import 'dart:convert';

import 'package:englishak_core/englishak_core.dart';
import 'package:sqflite/sqflite.dart';

/// Local SQLite (sqflite): same tables as the web, one local learner. Versioned migrations below.
class AppDb {
  final Database db;
  AppDb(this.db);

  static const version = 1;
  static final _migrations = <int, List<String>>{
    1: [
      'CREATE TABLE progress (lesson_id TEXT PRIMARY KEY, best_score INTEGER NOT NULL DEFAULT 0, attempts INTEGER NOT NULL DEFAULT 0, last_at INTEGER NOT NULL DEFAULT 0)',
      'CREATE TABLE user_days (day TEXT PRIMARY KEY, xp INTEGER NOT NULL DEFAULT 0)',
      'CREATE TABLE review_items (item_id TEXT PRIMARY KEY, box INTEGER NOT NULL DEFAULT 1, due_at INTEGER NOT NULL DEFAULT 0, correct_streak INTEGER NOT NULL DEFAULT 0, last_seen INTEGER NOT NULL DEFAULT 0)',
      'CREATE INDEX review_due ON review_items(due_at)',
      'CREATE TABLE mistakes (item_id TEXT PRIMARY KEY, count INTEGER NOT NULL DEFAULT 1, last_at INTEGER NOT NULL DEFAULT 0)',
      'CREATE TABLE stamps (unit_key TEXT PRIMARY KEY, best INTEGER NOT NULL DEFAULT 0, earned_at INTEGER NOT NULL DEFAULT 0)',
      'CREATE TABLE game_scores (game TEXT PRIMARY KEY, best INTEGER NOT NULL DEFAULT 0, plays INTEGER NOT NULL DEFAULT 0)',
      'CREATE TABLE events (day TEXT NOT NULL, kind TEXT NOT NULL, item_id TEXT NOT NULL DEFAULT \'\', n INTEGER NOT NULL DEFAULT 0, PRIMARY KEY (day, kind, item_id))',
      'CREATE TABLE kv (k TEXT PRIMARY KEY, v TEXT NOT NULL)',
    ],
    // 2: ['ALTER TABLE ...'],  ← add new versions here; never edit an old one.
  };

  /// [factory] lets tests use sqflite_common_ffi; the app uses the default factory.
  static Future<AppDb> open(String path, {DatabaseFactory? factory}) async {
    final db = await (factory ?? databaseFactory).openDatabase(path,
        options: OpenDatabaseOptions(
            version: version,
            onCreate: (d, v) async {
              for (var i = 1; i <= v; i++) {
                for (final sql in _migrations[i]!) {
                  await d.execute(sql);
                }
              }
            },
            onUpgrade: (d, from, to) async {
              for (var i = from + 1; i <= to; i++) {
                for (final sql in _migrations[i] ?? const <String>[]) {
                  await d.execute(sql);
                }
              }
            }));
    return AppDb(db);
  }

  Future<String?> get(String k) async => (await db.query('kv', where: 'k = ?', whereArgs: [k])).firstOrNull?['v'] as String?;
  Future<void> set(String k, String v) => db.insert('kv', {'k': k, 'v': v}, conflictAlgorithm: ConflictAlgorithm.replace);
  Future<void> remove(String k) => db.delete('kv', where: 'k = ?', whereArgs: [k]);
  Future<Map<String, dynamic>?> getJson(String k) async {
    final v = await get(k);
    return v == null ? null : jsonDecode(v) as Map<String, dynamic>;
  }

  Future<void> setJson(String k, Map<String, dynamic> v) => set(k, jsonEncode(v));
}

/// LearningStore over sqflite. progress.last_at is stored in milliseconds (ordering of quick successive saves).
class SqliteStore implements LearningStore {
  final Database db;
  SqliteStore(this.db);

  /// UPDATE, then INSERT when nothing was updated. Avoids SQLite UPSERT syntax
  /// (needs SQLite 3.24 = Android 11+; many students use Android 8–10).
  Future<void> _upsert(String updateSql, List<Object?> args, String table, Map<String, Object?> row) => db.transaction((t) async {
        if (await t.rawUpdate(updateSql, args) == 0) await t.insert(table, row);
      });

  @override
  Future<ReviewRow?> review(String itemId) async {
    final r = (await db.query('review_items', where: 'item_id = ?', whereArgs: [itemId])).firstOrNull;
    return r == null ? null : ReviewRow(r['box'] as int, r['due_at'] as int, r['correct_streak'] as int, r['last_seen'] as int);
  }

  @override
  Future<void> upsertReview(String itemId, int box, int dueAt, int streak, int lastSeen) =>
      db.insert('review_items', {'item_id': itemId, 'box': box, 'due_at': dueAt, 'correct_streak': streak, 'last_seen': lastSeen},
          conflictAlgorithm: ConflictAlgorithm.replace);

  @override
  Future<List<String>> dueIds(int now) async => [
        for (final r
            in await db.query('review_items', columns: ['item_id'], where: 'due_at <= ?', whereArgs: [now], orderBy: 'box ASC, due_at ASC', limit: 300))
          r['item_id'] as String
      ];

  @override
  Future<int> dueCount(int now) async => Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM review_items WHERE due_at <= ?', [now])) ?? 0;
  @override
  Future<int> reviewCount() async => Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM review_items')) ?? 0;

  @override
  Future<void> mistakeInc(String itemId, int now) => _upsert(
      'UPDATE mistakes SET count = count + 1, last_at = ? WHERE item_id = ?', [now, itemId], 'mistakes', {'item_id': itemId, 'count': 1, 'last_at': now});
  @override
  Future<void> mistakeDelete(String itemId) => db.delete('mistakes', where: 'item_id = ?', whereArgs: [itemId]);
  @override
  Future<List<String>> mistakeIds() async => [
        for (final r in await db.query('mistakes', columns: ['item_id'], orderBy: 'last_at ASC', limit: 400)) r['item_id'] as String
      ];
  @override
  Future<int> mistakesCount() async => Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM mistakes')) ?? 0;

  @override
  Future<void> eventInc(String day, String kind, String itemId, int n) => _upsert('UPDATE events SET n = n + ? WHERE day = ? AND kind = ? AND item_id = ?',
      [n, day, kind, itemId], 'events', {'day': day, 'kind': kind, 'item_id': itemId, 'n': n});
  @override
  Future<List<EventRow>> events({required String sinceDay, required Set<String> kinds}) async {
    final rows = await db.query('events', where: 'day >= ? AND kind IN (${List.filled(kinds.length, '?').join(',')})', whereArgs: [sinceDay, ...kinds]);
    return [for (final r in rows) EventRow(r['day'] as String, r['kind'] as String, r['item_id'] as String, r['n'] as int)];
  }

  @override
  Future<int?> bestScore(String lessonId) async =>
      (await db.query('progress', where: 'lesson_id = ?', whereArgs: [lessonId])).firstOrNull?['best_score'] as int?;
  @override
  Future<void> saveProgress(String lessonId, int score, int now) {
    final at = now * 1000 + DateTime.now().millisecond; // ms: keeps quick successive saves ordered
    return _upsert('UPDATE progress SET best_score = MAX(best_score, ?), attempts = attempts + 1, last_at = ? WHERE lesson_id = ?', [score, at, lessonId],
        'progress', {'lesson_id': lessonId, 'best_score': score, 'attempts': 1, 'last_at': at});
  }

  @override
  Future<List<ProgressRow>> progressRows() async =>
      [for (final r in await db.query('progress')) ProgressRow(r['lesson_id'] as String, r['best_score'] as int, r['attempts'] as int, r['last_at'] as int)];

  Future<void> mergeBestScores(Map<String, dynamic> remote) => db.transaction((transaction) async {
        for (final row in remote.entries) {
          final score = row.value;
          if (score is! int || score < 0 || score > 100 || !RegExp(r'^smile[1-3]-u[1-8]-l[1-8]$').hasMatch(row.key)) continue;
          final count = await transaction.rawUpdate('UPDATE progress SET best_score = MAX(best_score, ?) WHERE lesson_id = ?', [score, row.key]);
          if (count == 0) {
            await transaction.insert('progress', {'lesson_id': row.key, 'best_score': score, 'attempts': 0, 'last_at': 0});
          }
        }
      });

  @override
  Future<Map<String, StampRow>> stamps() async =>
      {for (final r in await db.query('stamps')) r['unit_key'] as String: StampRow(r['unit_key'] as String, r['best'] as int, r['earned_at'] as int)};
  @override
  Future<StampRow?> stamp(String unitKey) async {
    final r = (await db.query('stamps', where: 'unit_key = ?', whereArgs: [unitKey])).firstOrNull;
    return r == null ? null : StampRow(r['unit_key'] as String, r['best'] as int, r['earned_at'] as int);
  }

  @override
  Future<void> insertStamp(String unitKey, int best, int now) => db.insert('stamps', {'unit_key': unitKey, 'best': best, 'earned_at': now});
  @override
  Future<void> updateStampBest(String unitKey, int best) => db.update('stamps', {'best': best}, where: 'unit_key = ?', whereArgs: [unitKey]);

  @override
  Future<void> addDayXp(String day, int xp) => _upsert('UPDATE user_days SET xp = xp + ? WHERE day = ?', [xp, day], 'user_days', {'day': day, 'xp': xp});
  @override
  Future<List<String>> practiceDays({required String sinceDay}) async => [
        for (final r in await db.query('user_days', columns: ['day'], where: 'day >= ?', whereArgs: [sinceDay], orderBy: 'day')) r['day'] as String
      ];
  @override
  Future<int> totalXp() async => Sqflite.firstIntValue(await db.rawQuery('SELECT COALESCE(SUM(xp),0) FROM user_days')) ?? 0;

  @override
  Future<({int best, int plays})> recordGame(String game, int points) async {
    await _upsert('UPDATE game_scores SET best = MAX(best, ?), plays = plays + 1 WHERE game = ?', [points, game], 'game_scores',
        {'game': game, 'best': points, 'plays': 1});
    final r = (await db.query('game_scores', where: 'game = ?', whereArgs: [game])).first;
    return (best: r['best'] as int, plays: r['plays'] as int);
  }

  @override
  Future<Map<String, ({int best, int plays})>> gameScores() async =>
      {for (final r in await db.query('game_scores')) r['game'] as String: (best: r['best'] as int, plays: r['plays'] as int)};
}
