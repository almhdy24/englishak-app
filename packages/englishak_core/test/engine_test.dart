// Mirrors bin/test-learning.php in the web repo (same item ids, same expectations).
import 'dart:math';

import 'package:englishak_core/englishak_core.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  late ContentIndex content;
  const now = 1800000000;
  setUp(() {
    content = ContentIndex();
    addWebBook(content, 'test/fixtures/smile1.json');
    addWebBook(content, 'test/fixtures/smile2.json');
  });
  Engine free(MemoryStore s, [int t = now]) => Engine(content, s, (no) => no <= 1, rng: Random(1), clock: () => t);
  Engine paid(MemoryStore s, [int t = now]) => Engine(content, s, (no) => true, rng: Random(1), clock: () => t);

  group('Leitner', () {
    test('transitions and intervals 1,2,4,7,14', () {
      var l = leitnerNext(ok: 1, now: now);
      expect([l.box, l.dueAt, l.streak], [2, now + 2 * day, 1]);
      l = leitnerNext(ok: 0, now: now);
      expect([l.box, l.dueAt, l.streak], [1, now + day, 0]);
      l = leitnerNext(prevBox: 3, prevStreak: 2, ok: 1, now: now);
      expect([l.box, l.dueAt], [4, now + 7 * day]);
      l = leitnerNext(prevBox: 5, prevStreak: 9, ok: 1, now: now);
      expect([l.box, l.dueAt], [5, now + 14 * day]);
      l = leitnerNext(prevBox: 4, prevStreak: 3, ok: 0, now: now);
      expect([l.box, l.streak], [1, 0]);
      l = leitnerNext(prevBox: 3, prevStreak: 1, ok: 2, now: now);
      expect([l.box, l.dueAt], [3, now + 4 * day]);
      expect(leitnerDays, {1: 1, 2: 2, 3: 4, 4: 7, 5: 14});
    });
  });

  test('item ids', () {
    final f = content.itemFind('s1u1l1-07');
    expect(f!.item['t'], 'choice');
    expect(f.unitKey, 'smile1-u1');
    expect(content.itemFind('s1u1l1-99'), isNull);
    expect(content.itemFind('bogus'), isNull);
  });

  group('record answers + notebook', () {
    test('ignores info items, locked units, duplicates; notebook clears after 3 in a row', () async {
      final s = MemoryStore();
      final e = free(s);
      final r = await e.recordAnswers([('s1u1l1-07', 1), ('s1u1l1-08', 0), ('s1u1l2-01', 1), ('s1u2l1-07', 1), ('s1u1l1-07', 0)], now: now);
      expect([
        r.total,
        r.correct,
        r.wrong
      ], [
        2,
        1,
        ['s1u1l1-08']
      ]);
      expect(s.reviews['s1u1l1-07']!.box, 2);
      expect(s.reviews['s1u1l1-07']!.dueAt, now + 2 * day);
      expect(await s.mistakesCount(), 1);
      final flash = await e.recordAnswers([('s1u1l1-01', 1)], now: now);
      expect(flash.total, 1, reason: 'flash words from games are reviewable');
      await e.recordAnswers([('s1u1l1-08', 1)], now: now + day);
      await e.recordAnswers([('s1u1l1-08', 1)], now: now + 2 * day);
      expect(await s.mistakesCount(), 1);
      await e.recordAnswers([('s1u1l1-08', 1)], now: now + 3 * day);
      expect(await s.mistakesCount(), 0);
      await e.recordAnswers([('s1u1l2-02', 0)], now: now);
      await e.recordAnswers([('s1u1l2-02', 1)], now: now + day);
      await e.recordAnswers([('s1u1l2-02', 0)], now: now + 2 * day);
      expect(s.mistakes['s1u1l2-02']!.$1, 2);
      final wrongEvents = s.eventsMap.entries.where((x) => x.key.contains('|item_wrong|')).fold<int>(0, (a, x) => a + x.value);
      expect(wrongEvents, 3);
    });
    test('flash word shown in review as a meaning question', () {
      final e = free(MemoryStore());
      final fc = e.reviewReady([content.itemFind('s1u1l1-01')!.item]).single;
      expect(fc['t'], 'choice');
      expect((fc['o'] as List)[fc['a'] as int], content.itemFind('s1u1l1-01')!.item['ar']);
      expect((fc['o'] as List).length, 3);
    });
  });

  test('due items are interleaved across units', () async {
    final s = MemoryStore();
    final e = paid(s);
    await e.recordAnswers([('s1u1l1-07', 0), ('s1u1l1-08', 0), ('s1u1l1-09', 0), ('s1u2l1-07', 0), ('s1u2l1-08', 0), ('s2u1l1-07', 0)], now: now);
    final ids = await e.dueItemIds(now: now + day);
    expect(ids.length, 6);
    expect(ids.take(3).map((i) => content.itemFind(i)!.unitKey).toSet().length, 3);
    expect(await e.dueItemIds(now: now), isEmpty);
  });

  group('stamps and challenge', () {
    test('unlocks only when all 8 lessons ≥ 60; 12–15 questions, no match', () async {
      final s = MemoryStore();
      final e = paid(s);
      expect((await e.unitState('smile1-u1'))!.challengeOpen, isFalse);
      expect(await e.buildSession('challenge', 'smile1-u1'), isNull);
      for (var i = 1; i <= 7; i++) {
        await s.saveProgress('smile1-u1-l$i', 75, now);
      }
      expect((await e.unitState('smile1-u1'))!.challengeOpen, isFalse);
      await s.saveProgress('smile1-u1-l8', 59, now);
      expect((await e.unitState('smile1-u1'))!.challengeOpen, isFalse);
      await s.saveProgress('smile1-u1-l8', 60, now);
      expect((await e.unitState('smile1-u1'))!.challengeOpen, isTrue);
      final c = (await e.buildSession('challenge', 'smile1-u1'))!;
      expect(c.items.length, inInclusiveRange(12, 15));
      expect(c.items.where((i) => i['t'] == 'match'), isEmpty);
      expect(c.items.map((i) => i['id']).toSet().length, c.items.length);
      expect(await e.awardStamp('smile1-u1', 80), isTrue);
      expect(await e.awardStamp('smile1-u1', 95), isFalse);
      expect((await s.stamp('smile1-u1'))!.best, 95);
    });
    test('finishSession challenge: pass ≥ 70 gives a stamp, foreign items filtered', () async {
      final s = MemoryStore();
      final e = paid(s);
      for (var i = 1; i <= 8; i++) {
        await s.saveProgress('smile1-u1-l$i', 80, now);
      }
      final ans = [
        for (final id in ['s1u1l1-07', 's1u1l1-08', 's1u1l1-09', 's1u1l1-10', 's1u1l1-11', 's1u1l1-12', 's1u1l2-02', 's1u1l2-03', 's1u1l2-04', 's1u1l2-05'])
          (id, 1),
        ('s1u1l2-06', 0),
        ('s2u1l1-07', 1)
      ];
      final r = await e.finishSession('challenge', 'smile1-u1', ans);
      expect(r.total, 11);
      expect(r.passed, isTrue);
      expect(r.stampNew, isTrue);
      expect(r.weak.single.lessonId, 'smile1-u1-l2');
    });
  });

  group('adaptive', () {
    test('skip-check offered after two 90+ and covers only unpassed lessons', () async {
      final s = MemoryStore();
      final e = paid(s);
      await s.saveProgress('smile1-u2-l1', 92, now);
      await s.saveProgress('smile1-u2-l2', 95, now + 1);
      expect(await e.offerSkipCheck('smile1-u2'), isTrue);
      await s.saveProgress('smile1-u2-l3', 70, now + 2);
      expect(await e.offerSkipCheck('smile1-u2'), isFalse);
      final sk = (await e.buildSession('skipcheck', 'smile1-u2'))!;
      expect(sk.items.length, 8);
      expect(sk.items.any((i) => ['l1', 'l2', 'l3'].contains(content.itemFind(i['id'] as String)!.lesson['id'])), isFalse);
    });
    test('skip-check pass records lessons capped at 89', () async {
      final s = MemoryStore();
      final e = paid(s);
      final ids = [for (var l = 2; l <= 8; l++) 's1u2l$l-0${l == 2 ? 2 : 7}'];
      final r = await e.finishSession('skipcheck', 'smile1-u2', [for (final id in ids) (id, 1)]);
      expect(r.passed, r.total >= 6);
      if (r.passed) expect((await s.bestScore('smile1-u2-l5')), 89);
    });
    test('warm-up ≤ 8 items, type/order converted to choice', () async {
      final e = paid(MemoryStore());
      final w = (await e.buildSession('warmup', 'smile1-u1-l3'))!;
      expect(w.items.length, lessThanOrEqualTo(8));
      expect(w.items.where((i) => i['t'] == 'type' || i['t'] == 'order'), isEmpty);
      final conv = e.toChoice(content.itemFind('s1u1l1-12')!.item, content.unitAllItems('smile1-u1'));
      expect(conv['t'], 'choice');
      expect((conv['o'] as List)[conv['a'] as int], 'I play with my cousin');
      expect((conv['o'] as List).toSet().length, (conv['o'] as List).length);
    });
  });

  group('sessions', () {
    test('review empty for an existing learner with nothing due; starter review for a new learner', () async {
      final s = MemoryStore();
      final e = free(s);
      await e.recordAnswers([('s1u1l1-07', 1)], now: now);
      final r = (await e.buildSession('review'))!;
      expect(r.items, isEmpty);
      expect(r.empty, isTrue);
      final fresh = (await free(MemoryStore()).buildSession('review'))!;
      expect(fresh.items, isNotEmpty);
      expect(fresh.fresh, isTrue);
    });
    test('lesson save: XP, stars, warmup flag, answers filtered to the lesson', () async {
      final s = MemoryStore();
      final e = paid(s);
      final r = await e.saveLesson('smile1-u2-l1', 95, [('s1u2l1-07', 1), ('s1u2l1-08', 0), ('s1u1l1-07', 1)]);
      expect(r.stars, 3);
      expect(r.warmup, isFalse);
      expect(s.reviews.keys.toSet(), {'s1u2l1-07', 's1u2l1-08'});
      final low = await e.saveLesson('smile1-u2-l2', 40, const []);
      expect(low.warmup, isTrue);
      expect(await s.totalXp(), greaterThan(0));
    });
  });

  group('weekly goal (week starts Saturday)', () {
    test('3 then 4 days; missed week frozen', () {
      expect(weekStart('2026-11-25'), '2026-11-21');
      var w = weekProgress(['2026-11-21', '2026-11-22', '2026-11-24'], '2026-11-25');
      expect([w.days, w.met, w.weekStart], [3, false, '2026-11-21']);
      w = weekProgress(['2026-11-21', '2026-11-22', '2026-11-24', '2026-11-25'], '2026-11-25');
      expect(w.met, isTrue);
      w = weekProgress(['2026-11-21', '2026-11-22', '2026-11-24', '2026-11-25', '2026-11-07', '2026-11-08', '2026-11-09', '2026-11-10'], '2026-11-25');
      expect(w.weeks, 2);
    });
  });

  test('weekly summary: strong/weak topics, share text', () async {
    final s = MemoryStore();
    final t = DateTime.utc(2026, 11, 25, 9).millisecondsSinceEpoch ~/ 1000;
    final e = Engine(content, s, (no) => no <= 1, clock: () => t);
    await e.markPracticeDay(10);
    await s.saveProgress('smile1-u1-l1', 80, t);
    await s.saveProgress('smile1-u1-l2', 40, t);
    await e.recordAnswers([('s1u1l1-07', 1), ('s1u1l1-08', 1), ('s1u1l1-09', 1), ('s1u1l2-02', 0), ('s1u1l2-03', 0), ('s1u1l2-04', 0)]);
    final sum = await e.weeklySummary();
    expect([sum.week.days, sum.lessonsPassed], [1, 1]);
    expect(sum.strong.single.accuracy, 100);
    expect(sum.weak.single.accuracy, 0);
    expect(sum.shareText('منى'), contains('ملخص أسبوع منى'));
  });

  test('fix the sentence generator', () {
    expect(makeFix('The brain controls thought and movement.', 'x')!.words.join(' '), 'The brain it controls thought and movement');
    expect(makeFix('My mother cooks dinner.', 'x')!.words[2], 'she');
    final t = makeFix('She plays chess.', 'x')!;
    expect([t.kind, t.words[1], t.fix], ['tap', 'play', 'plays']);
    expect(makeFix('This house is very comfortable', 'x')!.wrong, 'This house very comfortable');
    expect(makeFix('She wrote a beautiful poem.', 'x')!.wrong, 'She wrote a poem beautiful.');
    expect(makeFix('مرحبا', 'x'), isNull);
    final pool = buildGamePool(content, 'smile1-u2', const []);
    expect(pool.words.length, greaterThanOrEqualTo(9));
    expect(pool.sentences.length, greaterThanOrEqualTo(3));
  });
}
