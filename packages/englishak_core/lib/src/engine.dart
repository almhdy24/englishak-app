/// Learning engine: a 1:1 port of src/learning.php (record_answers, sessions, stamps, adaptive rules,
/// weekly summary). Same constants and the same test fixtures as bin/test-learning.php.
library;

import 'dart:math';

import 'content.dart';
import 'leitner.dart';
import 'scoring.dart';
import 'store.dart';
import 'week.dart';

class Session {
  final String mode, key, titleAr;
  final List<Json> items;
  final bool empty, fresh;
  final int timer;
  final String? then;
  const Session(this.mode, this.key, this.titleAr, this.items, {this.empty = false, this.fresh = false, this.timer = 0, this.then});
}

class UnitState {
  final UnitRef ref;
  final bool open;
  final int passed, total;
  final List<String> unpassed;
  final StampRow? stamp;
  const UnitState(this.ref, this.open, this.passed, this.total, this.unpassed, this.stamp);
  bool get challengeOpen => total > 0 && passed == total;
}

class RecordResult {
  final int correct, total;
  final List<String> wrong;
  const RecordResult(this.correct, this.total, this.wrong);
  int get score => total == 0 ? 0 : (100 * correct / total).round();
}

class WeakTopic {
  final String lessonId, titleAr, titleEn;
  final int n;
  const WeakTopic(this.lessonId, this.titleAr, this.titleEn, this.n);
}

class Engine {
  final ContentIndex content;
  final LearningStore store;

  /// can_open_unit: free units or a valid license.
  final bool Function(int unitNo) canOpenUnit;
  final Random rng;

  /// Current time in unix seconds (UTC). Injected for tests and for the clock guard.
  final int Function() clock;

  Engine(this.content, this.store, this.canOpenUnit, {Random? rng, int Function()? clock})
      : rng = rng ?? Random(),
        clock = clock ?? (() => DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000);

  String get today => todayKey(DateTime.fromMillisecondsSinceEpoch(clock() * 1000, isUtc: true));

  static bool isReviewable(Json it) => isGraded(it) || (it['t'] == 'flash' && (it['en'] ?? '').toString().isNotEmpty && (it['ar'] ?? '').toString().isNotEmpty);

  /* ---------------- answers ---------------- */

  /// answers: [(itemId, ok)] with ok 1 / 2 / 0. Invalid, info-only, locked, duplicate entries are ignored.
  Future<RecordResult> recordAnswers(List<(String, int)> answers, {int? now, String source = ''}) async {
    final t = now ?? clock();
    final day = todayKey(DateTime.fromMillisecondsSinceEpoch(t * 1000, isUtc: true));
    final isReview = source == 'review' || source == 'mistakes';
    final seen = <String>{};
    var ok = 0, tot = 0;
    final wrong = <String>[];
    for (final (id, v) in answers.take(200)) {
      if (!(v == 0 || v == 1 || v == 2) || seen.contains(id)) continue;
      final f = content.itemFind(id);
      if (f == null || !isReviewable(f.item) || !canOpenUnit(f.unitNo)) continue;
      seen.add(id);
      final row = await store.review(id);
      final n = leitnerNext(prevBox: row?.box, prevStreak: row?.streak, ok: v, now: t);
      await store.upsertReview(id, n.box, n.dueAt, n.streak, t);
      tot++;
      if (v == 0) {
        await store.mistakeInc(id, t);
        wrong.add(id);
        await store.eventInc(day, 'item_wrong', id, 1);
        if (isReview) await store.eventInc(day, 'review_wrong', '', 1);
      } else {
        if (v == 1) ok++;
        if (n.streak >= mistakeClear) await store.mistakeDelete(id);
        await store.eventInc(day, 'item_correct', id, 1);
        if (isReview) {
          await store.eventInc(day, 'review_correct', '', 1);
          if (v == 1) await store.eventInc(day, 'review_first', id, 1);
        }
      }
    }
    return RecordResult(ok, tot, wrong);
  }

  Future<void> markPracticeDay(int xp) => store.addDayXp(today, xp < 0 ? 0 : xp);

  /* ---------------- lesson result (api/progress.php) ---------------- */

  Future<({int xp, int stars, bool offerSkip, bool challengeOpen, bool stamp, bool warmup})> saveLesson(
      String lessonId, int score, List<(String, int)> answers) async {
    final found = content.parseLessonId(lessonId);
    if (found == null) throw ArgumentError('unknown lesson $lessonId');
    final graded = content.lessonItems(found.unit.key, found.lesson['id'] as String).where(isGraded).length;
    final prev = await store.bestScore(lessonId);
    final xp = lessonXp(gradedItems: graded, score: score, previousBest: prev);
    final now = clock();
    await store.saveProgress(lessonId, score.clamp(0, 100), now);
    await store.addDayXp(today, xp);
    final prefix = 's${found.unit.key.substring(5, 6)}${found.unit.unit['id']}${found.lesson['id']}-';
    await recordAnswers(answers.where((a) => a.$1.startsWith(prefix)).toList(), now: now);
    await store.eventInc(today, 'lesson_complete', '', 1);
    final st = await unitState(found.unit.key);
    return (
      xp: xp,
      stars: starsFor(max(score, prev ?? 0)),
      offerSkip: score >= 90 && await offerSkipCheck(found.unit.key),
      challengeOpen: st?.challengeOpen ?? false,
      stamp: st?.stamp != null,
      warmup: score < lessonPassScore,
    );
  }

  /* ---------------- selection ---------------- */

  Future<List<String>> dueItemIds({int limit = reviewSize, int? now}) async {
    final byUnit = <String, List<String>>{};
    for (final id in await store.dueIds(now ?? clock())) {
      final f = content.itemFind(id);
      if (f == null || !canOpenUnit(f.unitNo)) continue;
      (byUnit[f.unitKey] ??= []).add(id);
    }
    return interleave(byUnit, limit);
  }

  Future<List<String>> mistakeItemIds({int limit = reviewSize, String? unitKey}) async {
    final out = <String>[];
    for (final id in (await store.mistakeIds()).take(400)) {
      final f = content.itemFind(id);
      if (f == null || !canOpenUnit(f.unitNo)) continue;
      if (unitKey != null && f.unitKey != unitKey) continue;
      out.add(id);
      if (out.length >= limit) break;
    }
    return out;
  }

  List<Json> itemsByIds(List<String> ids) => [
        for (final id in ids)
          if (content.itemFind(id) case final f?) f.item
      ];

  /// flash card → "What does X mean?" with two other glosses from the unit.
  Json flashToChoice(Json it, List<Json> pool) {
    final ans = it['ar'].toString();
    final c = <String>{
      for (final p in pool)
        if (p['t'] == 'flash' && p['en'] != it['en'] && (p['ar'] ?? '').toString().isNotEmpty && p['ar'] != ans) p['ar'].toString()
    }.toList()
      ..shuffle(rng);
    return {
      't': 'choice',
      'id': it['id'],
      'say': it['en'],
      'q': 'What does "${it['en']}" mean?',
      'o': [ans, ...c.take(2)],
      'a': 0,
      '_from': 'flash',
      if (it['img'] != null) 'img': it['img'],
      if (it['audio'] != null) 'audio': it['audio'],
    };
  }

  List<Json> reviewReady(List<Json> items) {
    final out = <Json>[];
    for (var it in items) {
      if (it['t'] == 'flash') {
        final f = content.itemFind(it['id'] as String);
        it = flashToChoice(it, f == null ? const [] : content.unitAllItems(f.unitKey));
        if ((it['o'] as List).length < 2) continue;
      }
      out.add(it);
    }
    return out;
  }

  /// type/order → multiple choice (easier warm-up).
  Json toChoice(Json it, List<Json> pool) {
    if (it['t'] == 'type') {
      final ans = it['a'].toString();
      final alts = ((it['alt'] as List?) ?? const []).map((e) => e.toString().toLowerCase()).toSet();
      final cands = <String, String>{};
      for (final p in pool) {
        final w = p['t'] == 'type' ? p['a'].toString() : (p['t'] == 'flash' ? p['en'].toString() : '');
        if (w.isNotEmpty && w.toLowerCase() != ans.toLowerCase() && !alts.contains(w.toLowerCase())) cands[w.toLowerCase()] = w;
      }
      final c = cands.values.toList()..shuffle(rng);
      final o = [ans, ...c.take(2)];
      if (o.length < 2) return it;
      return {'t': 'choice', 'id': it['id'], 'q': (it['tr'] ?? '').toString(), 'o': o, 'a': 0, '_from': 'type'};
    }
    if (it['t'] == 'order') {
      final w = (it['w'] as List).map((e) => e.toString()).toList();
      final good = it['a'].toString();
      final o = [good];
      for (var i = 0; i < 12 && o.length < 3; i++) {
        final s = List.of(w)..shuffle(rng);
        final cand = s.join(' ');
        if (cand.toLowerCase() != good.toLowerCase() && !o.contains(cand)) o.add(cand);
      }
      if (o.length < 2) return it;
      return {'t': 'choice', 'id': it['id'], 'q': (it['tr'] ?? 'اختر الجملة الصحيحة').toString(), 'o': o, 'a': 0, '_from': 'order'};
    }
    return it;
  }

  /* ---------------- unit state, stamps ---------------- */

  Future<Map<String, int>> progressMap() async => {for (final p in await store.progressRows()) p.lessonId: p.best};

  Future<UnitState?> unitState(String unitKey, {Map<String, int>? progress}) async {
    final p = content.parseUnitKey(unitKey);
    if (p == null) return null;
    final prog = progress ?? await progressMap();
    var passed = 0, total = 0;
    final unpassed = <String>[];
    for (final l in (p.unit['lessons'] as List).cast<Json>()) {
      total++;
      final sc = prog['$unitKey-${l['id']}'];
      if (sc != null && sc >= lessonPassScore) {
        passed++;
      } else {
        unpassed.add(l['id'] as String);
      }
    }
    return UnitState(p, canOpenUnit(p.no), passed, total, unpassed, await store.stamp(unitKey));
  }

  /// true when this is a new stamp.
  Future<bool> awardStamp(String unitKey, int score) async {
    final s = await store.stamp(unitKey);
    if (s == null) {
      await store.insertStamp(unitKey, score, clock());
      return true;
    }
    if (score > s.best) await store.updateStampBest(unitKey, score);
    return false;
  }

  /// Adaptive rule 1: the two most recent results in the unit are both 90+ and lessons remain.
  Future<bool> offerSkipCheck(String unitKey) async {
    final rows = (await store.progressRows()).where((r) => r.lastAt > 0 && r.lessonId.startsWith('$unitKey-l')).toList()..sort((a, b) => b.lastAt.compareTo(a.lastAt));
    if (rows.length < 2 || rows[0].best < 90 || rows[1].best < 90) return false;
    final s = await unitState(unitKey);
    return s != null && s.open && s.unpassed.isNotEmpty;
  }

  /* ---------------- sessions (build_session) ---------------- */

  Future<String?> currentBook() async {
    final rows = (await store.progressRows())..sort((a, b) => b.lastAt.compareTo(a.lastAt));
    if (rows.isEmpty) return null;
    final m = RegExp(r'^(smile[1-3])-').firstMatch(rows.first.lessonId);
    return m?.group(1);
  }

  Future<String?> currentUnitKey([String? bookId]) async {
    final prog = await progressMap();
    final b = bookId ?? await currentBook() ?? 'smile1';
    final book = content.books[b];
    if (book == null) return null;
    String? last;
    for (final u in (book['units'] as List).cast<Json>()) {
      final no = int.parse((u['id'] as String).substring(1));
      if (!canOpenUnit(no)) continue;
      last = '$b-${u['id']}';
      for (final l in (u['lessons'] as List).cast<Json>()) {
        final sc = prog['$b-${u['id']}-${l['id']}'];
        if (sc == null || sc < lessonPassScore) return '$b-${u['id']}';
      }
    }
    return last;
  }

  Future<Session?> buildSession(String mode, [String key = '']) async {
    switch (mode) {
      case 'review':
        var items = reviewReady(itemsByIds(await dueItemIds()));
        var fresh = false;
        if (items.isEmpty) {
          if (await store.reviewCount() > 0) return Session(mode, '', 'مراجعة اليوم', const [], empty: true);
          final cu = await currentUnitKey();
          if (cu != null) {
            final g = content.unitGradedItems(cu, exclude: {'match'})..shuffle(rng);
            items = g.take(8).toList();
            fresh = true;
          }
        }
        return Session(mode, '', 'مراجعة اليوم', items, fresh: fresh, empty: items.isEmpty);
      case 'mistakes':
        final uk = content.parseUnitKey(key) != null ? key : null;
        final items = reviewReady(itemsByIds(await mistakeItemIds(unitKey: uk)));
        return Session(mode, uk ?? '', 'دفتر الأخطاء', items, empty: items.isEmpty);
      case 'challenge':
      case 'exam':
        final s = await unitState(key);
        if (s == null || !s.open || (mode == 'challenge' && !s.challengeOpen)) return null;
        final all = content.unitGradedItems(key, exclude: {'match'});
        const want = {'choice': 4, 'fill': 4, 'order': 3, 'type': 3};
        final by = <String, List<Json>>{};
        for (final it in all) (by[it['t'] as String] ??= []).add(it);
        var items = <Json>[];
        want.forEach((t, n) => items.addAll(((by[t] ?? [])..shuffle(rng)).take(n)));
        if (items.length < 12) {
          final ids = items.map((e) => e['id']).toSet();
          final rest = all.where((e) => !ids.contains(e['id'])).toList()..shuffle(rng);
          items.addAll(rest.take(14 - items.length));
        }
        items.shuffle(rng);
        final title = mode == 'exam' ? 'امتحان تدريب · الوحدة' : 'تحدي الوحدة';
        return Session(mode, key, '$title ${s.ref.no}: ${s.ref.unit['title_ar']}', items, timer: 600);
      case 'skipcheck':
        final s = await unitState(key);
        if (s == null || !s.open || s.unpassed.isEmpty) return null;
        final pool = <Json>[
          for (final l in s.unpassed)
            for (final it in content.lessonItems(key, l))
              if (isGraded(it) && it['t'] != 'match' && it['id'] != null) it
        ]..shuffle(rng);
        return Session(mode, key, 'اختبار سريع للتقدم', pool.take(8).toList());
      case 'warmup':
        final found = content.parseLessonId(key);
        if (found == null || !canOpenUnit(found.unit.no)) return null;
        final lessonItems = content.lessonItems(found.unit.key, found.lesson['id'] as String);
        final cards = lessonItems.where((it) => it['t'] == 'flash' || it['t'] == 'learn').toList();
        final prefix = 's${found.unit.key.substring(5, 6)}${found.unit.unit['id']}${found.lesson['id']}-';
        var missed = itemsByIds((await store.mistakeIds()).where((id) => id.startsWith(prefix)).toList().reversed.take(6).toList());
        if (missed.isEmpty) {
          final g = lessonItems.where((it) => isGraded(it) && it['t'] != 'match').toList()..shuffle(rng);
          missed = g.take(4).toList();
        }
        final unitPool = [...lessonItems, ...content.unitAllItems(found.unit.key)];
        final conv = missed.map((it) => toChoice(it, unitPool));
        final items = [...cards.take(3), ...conv].take(8).toList();
        return Session(mode, key, 'تمهيد قبل الإعادة', items, then: key);
    }
    return null;
  }

  /* ---------------- session results (api/session-done.php) ---------------- */

  Future<({int score, int correct, int total, List<WeakTopic> weak, bool passed, bool stampNew, int skipped})> finishSession(
      String mode, String key, List<(String, int)> answers,
      {String? game, int points = 0}) async {
    UnitState? s;
    var ans = answers;
    if (['challenge', 'exam', 'skipcheck'].contains(mode)) {
      s = await unitState(key);
      if (s == null || !s.open) throw StateError('locked');
      ans = answers.where((a) => content.itemFind(a.$1)?.unitKey == key).toList();
    }
    final r = await recordAnswers(ans, source: mode);
    var passed = false, stampNew = false, skipped = 0;
    switch (mode) {
      case 'review':
      case 'mistakes':
        if (r.total > 0) {
          await store.eventInc(today, 'review_complete', '', 1);
          await markPracticeDay(r.correct * 5);
        }
      case 'challenge':
        if (r.total >= 10 && s!.challengeOpen) {
          await markPracticeDay(r.correct * 10);
          await store.eventInc(today, 'challenge_complete', '', 1);
          passed = r.score >= challengePass;
          if (passed) stampNew = await awardStamp(key, r.score);
        }
      case 'skipcheck':
        passed = r.total >= 6 && r.score >= skipcheckPass;
        if (passed) {
          final cap = min(89, r.score);
          for (final l in s!.unpassed) {
            await store.saveProgress('$key-$l', cap, clock());
          }
          skipped = s.unpassed.length;
        }
        await markPracticeDay(r.correct * 5);
      case 'exam':
        if (r.total > 0) await markPracticeDay(r.correct * 5);
      case 'warmup':
        if (r.total > 0) await markPracticeDay(0);
      case 'game':
        await store.recordGame(game ?? 'game', points.clamp(0, 100000));
        await store.eventInc(today, 'game_complete', '', 1);
        await markPracticeDay(r.correct * 3);
    }
    return (
      score: r.score,
      correct: r.correct,
      total: r.total,
      weak: weakTopics(r.wrong).take(4).toList(),
      passed: passed,
      stampNew: stampNew,
      skipped: skipped
    );
  }

  List<WeakTopic> weakTopics(List<String> wrongIds) {
    final t = <String, WeakTopic>{};
    for (final id in wrongIds) {
      final f = content.itemFind(id);
      if (f == null) continue;
      final w = t[f.lessonId];
      t[f.lessonId] = WeakTopic(f.lessonId, f.lesson['title_ar'] as String, f.lesson['title_en'] as String, (w?.n ?? 0) + 1);
    }
    return t.values.toList()..sort((a, b) => b.n.compareTo(a.n));
  }

  /* ---------------- week + parent summary ---------------- */

  Future<WeekProgress> week() async {
    final since = weekStart(today);
    final from =
        DateTime.utc(int.parse(since.substring(0, 4)), int.parse(since.substring(5, 7)), int.parse(since.substring(8))).subtract(const Duration(days: 84));
    return weekProgress(await store.practiceDays(sinceDay: dayKey(from)), today);
  }

  Future<WeeklySummary> weeklySummary() async {
    final wk = await week();
    final passedThisWeek = (await store.progressRows()).where((p) {
      final d = todayKey(DateTime.fromMillisecondsSinceEpoch((p.lastAt ~/ 1000) * 1000, isUtc: true));
      return d.compareTo(wk.weekStart) >= 0 && p.best >= lessonPassScore;
    }).length;
    final stamps = await store.stamps();
    final newStamps =
        stamps.values.where((s) => todayKey(DateTime.fromMillisecondsSinceEpoch(s.earnedAt * 1000, isUtc: true)).compareTo(wk.weekStart) >= 0).length;
    final by = <String, ({String title, String unit, int ok, int bad})>{};
    for (final e in await store.events(sinceDay: wk.weekStart, kinds: {'item_correct', 'item_wrong'})) {
      final f = content.itemFind(e.itemId);
      if (f == null) continue;
      final v = by[f.lessonId] ?? (title: f.lesson['title_ar'] as String, unit: f.unit['title_ar'] as String, ok: 0, bad: 0);
      by[f.lessonId] =
          e.kind == 'item_correct' ? (title: v.title, unit: v.unit, ok: v.ok + e.n, bad: v.bad) : (title: v.title, unit: v.unit, ok: v.ok, bad: v.bad + e.n);
    }
    final strong = <TopicAccuracy>[], weak = <TopicAccuracy>[];
    var answers = 0;
    for (final v in by.values) {
      final tot = v.ok + v.bad;
      answers += tot;
      if (tot < 3) continue;
      final acc = (100 * v.ok / tot).round();
      final row = TopicAccuracy(v.title, v.unit, acc);
      if (v.ok / tot >= 0.8) {
        strong.add(row);
      } else if (v.ok / tot < 0.6) {
        weak.add(row);
      }
    }
    strong.sort((a, b) => b.accuracy.compareTo(a.accuracy));
    weak.sort((a, b) => a.accuracy.compareTo(b.accuracy));
    return WeeklySummary(wk, passedThisWeek, stamps.length, newStamps, strong.take(3).toList(), weak.take(3).toList(), answers);
  }
}

class TopicAccuracy {
  final String titleAr, unitAr;
  final int accuracy;
  const TopicAccuracy(this.titleAr, this.unitAr, this.accuracy);
}

class WeeklySummary {
  final WeekProgress week;
  final int lessonsPassed, stampsTotal, stampsNew, answers;
  final List<TopicAccuracy> strong, weak;
  const WeeklySummary(this.week, this.lessonsPassed, this.stampsTotal, this.stampsNew, this.strong, this.weak, this.answers);

  /// Prefilled share text (same lines as the web parent-summary page).
  String shareText(String name) {
    final l = [
      'ملخص أسبوع $name في إنجليزك:',
      '• أيام التدريب: ${week.days} من 7 (الهدف ${week.goal})',
      '• دروس اجتازها هذا الأسبوع: $lessonsPassed',
      '• أختام الوحدات: $stampsTotal${stampsNew > 0 ? ' (جديد هذا الأسبوع: $stampsNew)' : ''}',
      if (strong.isNotEmpty) '• نقاط قوة: ${strong.map((e) => e.titleAr).join('، ')}',
      if (weak.isNotEmpty) '• يحتاج مراجعة: ${weak.map((e) => e.titleAr).join('، ')}',
    ];
    return l.join('\n');
  }
}
