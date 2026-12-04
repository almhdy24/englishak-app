import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:englishak/core/db.dart';
import 'package:englishak_core/englishak_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// The same engine scenarios as packages/englishak_core/test/engine_test.dart, on real SQLite,
/// to prove the UPSERT-free SqliteStore behaves like MemoryStore (Android 8–10 have SQLite < 3.24).
void main() {
  sqfliteFfiInit();
  late ContentIndex content;
  setUpAll(() {
    content = ContentIndex();
    final b = jsonDecode(File('packages/englishak_core/test/fixtures/smile1.json').readAsStringSync()) as Map<String, dynamic>;
    content.addBook({
      ...b,
      'units': [
        for (final u in (b['units'] as List).cast<Map<String, dynamic>>())
          {
            ...u,
            'lessons': [
              for (final l in (u['lessons'] as List).cast<Map<String, dynamic>>()) {...l}..remove('items')
            ]
          }
      ]
    });
    for (final u in (b['units'] as List).cast<Map<String, dynamic>>()) {
      content.addUnitItems('smile1', u['id'] as String, {for (final l in (u['lessons'] as List).cast<Map<String, dynamic>>()) l['id'] as String: l['items']});
    }
  });

  Future<(Engine, SqliteStore, AppDb)> make(int now, {bool paid = true}) async {
    final db = await AppDb.open(inMemoryDatabasePath, factory: databaseFactoryFfi);
    final store = SqliteStore(db.db);
    return (Engine(content, store, (no) => paid || no <= 1, rng: Random(1), clock: () => now), store, db);
  }

  const now = 1800000000;
  test('notebook, Leitner and events on SQLite', () async {
    final (e, store, db) = await make(now, paid: false);
    final r = await e.recordAnswers([('s1u1l1-07', 1), ('s1u1l1-08', 0), ('s1u2l1-07', 1)], now: now);
    expect([r.total, r.correct], [2, 1]);
    expect((await store.review('s1u1l1-07'))!.box, 2);
    expect(await store.mistakesCount(), 1);
    for (var d = 1; d <= 3; d++) {
      await e.recordAnswers([('s1u1l1-08', 1)], now: now + d * 86400);
    }
    expect(await store.mistakesCount(), 0);
    await e.recordAnswers([('s1u1l2-02', 0)], now: now);
    await e.recordAnswers([('s1u1l2-02', 0)], now: now + 1);
    final rows = await db.db.query('mistakes', where: 'item_id = ?', whereArgs: ['s1u1l2-02']);
    expect(rows.single['count'], 2, reason: 'update-then-insert increments');
    final ev = await store.events(sinceDay: '2000-01-01', kinds: {'item_wrong'});
    expect(ev.fold<int>(0, (a, x) => a + x.n), 3);
  });

  test('progress best/attempts, stamps, games, days on SQLite', () async {
    final (e, store, db) = await make(now);
    await store.saveProgress('smile1-u1-l1', 70, now);
    await store.saveProgress('smile1-u1-l1', 50, now + 1);
    final p = (await store.progressRows()).single;
    expect([p.best, p.attempts], [70, 2]);
    for (var i = 1; i <= 8; i++) {
      await store.saveProgress('smile1-u1-l$i', 80, now);
    }
    expect((await e.unitState('smile1-u1'))!.challengeOpen, isTrue);
    expect(await e.awardStamp('smile1-u1', 75), isTrue);
    expect(await e.awardStamp('smile1-u1', 90), isFalse);
    expect((await store.stamp('smile1-u1'))!.best, 90);
    expect(await store.recordGame('memory', 100), (best: 100, plays: 1));
    expect(await store.recordGame('memory', 60), (best: 100, plays: 2));
    await store.addDayXp('2026-11-25', 10);
    await store.addDayXp('2026-11-25', 5);
    expect(await store.totalXp(), 15);
    expect(await store.practiceDays(sinceDay: '2026-11-01'), ['2026-11-25']);
    final c = (await e.buildSession('challenge', 'smile1-u1'))!;
    expect(c.items.length, inInclusiveRange(12, 15));
  });
}
