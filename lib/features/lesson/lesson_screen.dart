import 'dart:async';
import 'dart:convert';

import 'package:englishak_core/englishak_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../games/games_screen.dart';
import '../journey/journey_screen.dart';
import 'challenge_screen.dart';
import 'item_views.dart';

String bookOfItem(Map<String, dynamic> it, String fallback) {
  final id = it['id'] as String?;
  return id != null && id.length > 1 && RegExp('[1-3]').hasMatch(id[1]) ? 'smile${id[1]}' : fallback;
}

/// One runner for every mode, ported from public/assets/js/lesson.js.
/// mode: lesson | review | mistakes | challenge | warmup | skipcheck ; keyId: lesson id / unit key.
class LessonScreen extends ConsumerStatefulWidget {
  final String mode;
  final String keyId;
  final bool timer;
  const LessonScreen({super.key, required this.mode, this.keyId = '', this.timer = false});
  @override
  ConsumerState<LessonScreen> createState() => _LessonScreenState();
}

enum _Phase { loading, answer, checked, info, done, empty, locked }

class _LessonScreenState extends ConsumerState<LessonScreen> {
  late final AppServices s = ref.read(servicesProvider);
  final List<Map<String, dynamic>> _all = [];
  final List<Map<String, dynamic>> _queue = [];
  final Map<String, int> _answers = {};
  final List<String> _mistakes = [];
  _Phase _phase = _Phase.loading;
  int _total = 0, _graded = 0, _cleared = 0, _gradedFirst = 0, _tries = 0, _combo = 0;
  bool _hintUsed = false;
  dynamic _selected; // int (choice), List<int> (order), String (type)
  int _hintLevel = 0;
  String? _feedback;
  bool _feedbackOk = false;
  String _title = '';
  String _book = 'smile1';
  String? _then; // warm-up → lesson id
  Timer? _ticker;
  int _timeLeft = 0;
  bool _timerHidden = false;
  Map<String, dynamic>? _result;
  int _render = 0; // forces item widgets to rebuild for a new item

  bool get _isLesson => widget.mode == 'lesson';
  Map<String, dynamic>? get _cur => _queue.isEmpty ? null : _queue.first;
  String get _partialKey => 'partial:${widget.keyId}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    s.audio.stop();
    super.dispose();
  }

  Future<void> _load() async {
    final e = s.engine;
    List<Map<String, dynamic>> items;
    if (_isLesson) {
      final found = s.packs.content.parseLessonId(widget.keyId);
      if (found == null || !s.canOpenUnit(found.unit.no) || !s.packs.content.hasUnitItems(found.unit.key)) {
        setState(() => _phase = _Phase.locked);
        return;
      }
      _book = found.unit.book['id'] as String;
      _title = found.lesson['title_ar'] as String;
      items = s.packs.content.lessonItems(found.unit.key, found.lesson['id'] as String);
    } else {
      final sess = await e.buildSession(widget.mode, widget.keyId);
      if (sess == null) {
        setState(() => _phase = _Phase.locked);
        return;
      }
      _title = sess.titleAr;
      _then = sess.then;
      if (widget.keyId.startsWith('smile')) _book = widget.keyId.substring(0, 6);
      if (sess.items.isEmpty) {
        setState(() => _phase = _Phase.empty);
        return;
      }
      items = sess.items;
      if (widget.mode == 'challenge' && widget.timer) _startTimer(sess.timer);
    }
    for (var i = 0; i < items.length; i++) {
      final c = shuffledOptions(jsonDecode(jsonEncode(items[i])) as Map<String, dynamic>, s.rng);
      c['_idx'] = i;
      _all.add(c);
    }
    _queue.addAll(_all);
    _total = _all.length;
    _graded = _all.where(isGraded).length;
    if (_isLesson) await _restorePartial();
    _show();
  }

  void _startTimer(int sec) {
    _timeLeft = sec;
    _ticker = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _timeLeft = _timeLeft > 0 ? _timeLeft - 1 : 0);
      if (_timeLeft == 0) t.cancel();
    });
  }

  /* ---------- partial save (lessons only, 7 days) ---------- */
  Future<void> _savePartial() async {
    if (!_isLesson || _cleared == 0 || _queue.where((q) => q['_done'] != true).isEmpty) return;
    await s.db.setJson(_partialKey, {
      'cleared': _cleared,
      'gradedFirst': _gradedFirst,
      'answers': _answers,
      'mistakes': _mistakes.take(12).toList(),
      'remaining': [
        for (final q in _queue)
          if (q['_done'] != true) {'idx': q['_idx'], 'retry': q['_retry'] == true, 'skipped': q['_skipped'] == true}
      ],
      'ts': DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<void> _restorePartial() async {
    final j = await s.db.getJson(_partialKey);
    if (j == null) return;
    if (DateTime.now().millisecondsSinceEpoch - ((j['ts'] as num?) ?? 0) > 7 * 86400000) {
      await s.db.remove(_partialKey);
      return;
    }
    final rem = <Map<String, dynamic>>[];
    for (final r in (j['remaining'] as List).cast<Map<String, dynamic>>()) {
      final idx = r['idx'] as int;
      if (idx < 0 || idx >= _all.length) continue;
      rem.add({..._all[idx], '_retry': r['retry'] == true, '_skipped': r['skipped'] == true});
    }
    if (rem.isEmpty || rem.length >= _all.length) return;
    _queue
      ..clear()
      ..addAll(rem);
    _cleared = (j['cleared'] as num?)?.toInt() ?? (_all.length - rem.length);
    _gradedFirst = (j['gradedFirst'] as num?)?.toInt() ?? 0;
    _answers.addAll(((j['answers'] as Map?) ?? const {}).map((k, v) => MapEntry(k as String, (v as num).toInt())));
    _mistakes.addAll(((j['mistakes'] as List?) ?? const []).cast<String>());
  }

  /* ---------- flow ---------- */
  void _show() {
    if (_queue.isEmpty) {
      _finish();
      return;
    }
    setState(() {
      _phase = infoTypes.contains(_cur!['t']) ? _Phase.info : _Phase.answer;
      _tries = 0;
      _hintUsed = false;
      _hintLevel = 0;
      _selected = null;
      _feedback = null;
      _render++;
    });
  }

  void _award(Map<String, dynamic> it, bool firstOk) {
    final id = it['id'] as String?;
    if (id != null && isGraded(it) && !_answers.containsKey(id)) _answers[id] = firstOk ? (_hintUsed ? 2 : 1) : 0;
    if (firstOk) {
      _gradedFirst++;
      _combo++;
    } else {
      _combo = 0;
    }
  }

  String _correctText(Map<String, dynamic> it) {
    if (it['t'] == 'order' || it['t'] == 'type') return it['a'].toString();
    if (it['o'] is List && it['a'] is int) return (it['o'] as List)[it['a'] as int].toString();
    if (it['pairs'] is List && (it['pairs'] as List).isNotEmpty) return ((it['pairs'] as List).first as List).first.toString();
    return '';
  }

  void _check() {
    final it = _cur!;
    bool ok;
    switch (it['t']) {
      case 'order':
        ok = checkOrder(it, (_selected as List<int>?) ?? const []);
      case 'type':
        ok = checkTyped(it, (_selected as String?) ?? '');
      default:
        ok = _selected == it['a'];
    }
    _tries++;
    _resolve(ok);
  }

  /// Shared by check() and the match widget.
  void _resolve(bool ok) {
    final it = _cur!;
    setState(() {
      _phase = _Phase.checked;
      _feedbackOk = ok;
      if (ok) {
        _feedback = s.strings.okMsg(s.rng);
        _queue.removeAt(0);
        _cleared++;
        _award(it, _tries <= 1 && it['_retry'] != true);
        // re-insert a placeholder so the checked item stays visible until "التالي"
        _queue.insert(0, {...it, '_done': true});
      } else {
        _feedback = '${s.strings.s('MC_ANSWER_BAD')} ${_correctText(it)}';
        _award(it, false);
        _mistakes.add(_correctText(it));
        _queue.removeAt(0);
        _queue.add({...it, '_retry': true});
        _queue.insert(0, {...it, '_done': true});
      }
    });
    _savePartial();
  }

  void _matchDone(bool firstOk) {
    _tries = 1;
    if (firstOk) {
      _resolve(true);
    } else {
      // match: finished but with mistakes → counts as not first-try, does not repeat (lesson.js)
      final it = _cur!;
      setState(() {
        _phase = _Phase.checked;
        _feedbackOk = true;
        _feedback = 'أكملت المطابقة';
        _award(it, false);
        _queue.removeAt(0);
        _cleared++;
        _queue.insert(0, {...it, '_done': true});
      });
      _savePartial();
    }
  }

  void _skip() {
    final it = _cur!;
    setState(() {
      _mistakes.add(_correctText(it));
      _queue.removeAt(0);
      if (it['_skipped'] != true) {
        _queue.add({...it, '_skipped': true, '_retry': true});
      } else {
        _cleared++; // second skip: move on so the student is never stuck
      }
      _award(it, false);
      _phase = _Phase.checked;
      _feedbackOk = false;
      _feedback = s.strings.s('MC_ANSWER_SKIP');
      _queue.insert(0, {...it, '_done': true});
    });
    _savePartial();
  }

  void _next() {
    if (_phase == _Phase.info) {
      _queue.removeAt(0);
      _cleared++;
      _savePartial();
    } else if (_cur?['_done'] == true) {
      _queue.removeAt(0);
    }
    s.audio.stop();
    _show();
  }

  void _hint() {
    if (_hintUsed) return;
    setState(() {
      _hintUsed = true;
      _hintLevel = 1;
    });
  }

  Future<void> _finish() async {
    _ticker?.cancel();
    await s.db.remove(_partialKey);
    final score = lessonScore(_gradedFirst, _graded);
    final list = [for (final e in _answers.entries) (e.key, e.value)];
    Map<String, dynamic> r = {'score': score};
    try {
      if (_isLesson) {
        final x = await s.engine.saveLesson(widget.keyId, score, list);
        r.addAll({'xp': x.xp, 'stars': x.stars, 'offerSkip': x.offerSkip, 'challengeOpen': x.challengeOpen, 'stamp': x.stamp, 'warmup': x.warmup});
      } else {
        final x = await s.engine.finishSession(widget.mode, widget.keyId, list);
        r.addAll({'passed': x.passed, 'stampNew': x.stampNew, 'skipped': x.skipped, 'weak': x.weak, 'correct': x.correct, 'total': x.total});
        r['dueLeft'] = await s.store.dueCount(s.license.now());
      }
      r['week'] = await s.engine.week();
    } catch (_) {
      r['error'] = true;
    }
    if (!mounted) return;
    bumpRefresh(ref);
    setState(() {
      _result = r;
      _phase = _Phase.done;
    });
  }

  Future<bool> _confirmExit() async {
    if (_phase == _Phase.done || _cleared == 0 || _queue.isEmpty) return true;
    final leave = await confirmDialog(context, 'تخرج من الدرس؟', 'تقدّمك الجزئي محفوظ على هذا الجهاز.', yes: 'خروج', no: 'كمّل');
    if (leave) await _savePartial();
    return leave;
  }

  /* ---------- UI ---------- */
  @override
  Widget build(BuildContext context) {
    final progress = _total == 0 ? 0.0 : (_cleared / _total).clamp(0.0, 1.0);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmExit() && context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_title, style: const TextStyle(fontSize: 18)),
          actions: [
            if (_ticker != null || (widget.timer && _timeLeft == 0 && _phase != _Phase.done))
              TextButton(
                onPressed: () => setState(() => _timerHidden = !_timerHidden),
                child: Text(
                    _timerHidden ? '⏱' : (_timeLeft > 0 ? '${_timeLeft ~/ 60}:${(_timeLeft % 60).toString().padLeft(2, '0')}' : 'انتهى الوقت، أكمل براحتك'),
                    textDirection: TextDirection.ltr),
              ),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(8),
            child: Semantics(
              label: 'تقدم الدرس ${(progress * 100).round()}٪',
              child: LinearProgressIndicator(value: progress, minHeight: 8, backgroundColor: context.c.surface2),
            ),
          ),
        ),
        body: SafeArea(child: _body(context)),
        bottomNavigationBar: _footer(context),
      ),
    );
  }

  Widget _body(BuildContext context) {
    switch (_phase) {
      case _Phase.loading:
        return const Center(child: CircularProgressIndicator());
      case _Phase.locked:
        return _Message(widget.mode == 'challenge' ? 'التحدي يفتح بعد اجتياز كل دروس الوحدة (٦٠٪ فأكثر).' : s.strings.s('MC_LOCKED_UNIT'));
      case _Phase.empty:
        return _Message(
            widget.mode == 'mistakes'
                ? 'دفترك نظيف! أي سؤال تخطئ فيه يظهر هنا لتتدرب عليه.'
                : 'ما في مراجعة اليوم. راجعت كل المطلوب، ممتاز! جرّب لعبة قصيرة أو كمّل درسك.',
            action: FilledButton(
                onPressed: () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const GamesScreen())),
                child: const Text('العب لعبة')));
      case _Phase.done:
        return _ResultView(mode: widget.mode, keyId: widget.keyId, result: _result!, mistakes: _mistakes, book: _book, then: _then);
      default:
        final it = _cur!;
        final book = bookOfItem(it, _book);
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            ItemView(
              key: ValueKey('item$_render'),
              item: it,
              book: book,
              locked: _phase == _Phase.checked,
              hintLevel: _hintLevel,
              onSelect: (v) => setState(() => _selected = v),
              onMatchDone: _matchDone,
            ),
            if (_combo >= 3 && _phase == _Phase.checked && _feedbackOk)
              Center(child: Text('${arNum(_combo)} صح متتالية', style: TextStyle(color: context.c.success))),
          ],
        );
    }
  }

  Widget? _footer(BuildContext context) {
    if (_phase == _Phase.done || _phase == _Phase.loading || _phase == _Phase.locked || _phase == _Phase.empty) return null;
    final it = _cur!;
    final checked = _phase == _Phase.checked;
    final canCheck = switch (it['t']) {
      'order' => (_selected as List<int>?)?.length == (it['w'] as List).length,
      'type' => norm((_selected as String?) ?? '').isNotEmpty,
      'match' => false,
      _ => _selected != null,
    };
    final bg = checked ? (_feedbackOk ? context.c.successC : context.c.errorC) : Theme.of(context).colorScheme.surface;
    return Container(
      color: bg,
      padding: EdgeInsets.fromLTRB(16, 10, 16, 10 + MediaQuery.of(context).padding.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_feedback != null)
          Semantics(
            liveRegion: true,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child:
                  Text(_feedback!, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17, color: _feedbackOk ? context.c.onSuccessC : context.c.onErrorC)),
            ),
          ),
        if (_hintUsed && !checked)
          Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child:
                  Text('تلميح: الإجابة الصحيحة بعده لا تُرقّي الكلمة في المراجعة، لكنها تُحسب صحيحة.', style: TextStyle(color: context.c.text2, fontSize: 15))),
        Row(children: [
          if (!checked && _phase == _Phase.answer && it['t'] != 'match') ...[
            OutlinedButton(onPressed: _skip, child: const Text('تخطي')),
            const SizedBox(width: 8),
            OutlinedButton(onPressed: _hintUsed ? null : _hint, child: const Text('تلميح')),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: FilledButton(
              onPressed: _phase == _Phase.info || checked ? _next : (canCheck ? _check : null),
              child: Text(_phase == _Phase.info ? (it['t'] == 'flash' ? 'فهمت' : 'التالي') : (checked ? 'التالي' : 'تحقق')),
            ),
          ),
        ]),
      ]),
    );
  }
}

class _Message extends StatelessWidget {
  final String text;
  final Widget? action;
  const _Message(this.text, {this.action});
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(text, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 16),
            if (action != null) action!,
            TextButton(onPressed: () => Navigator.of(context).maybePop(), child: const Text('رجوع')),
          ]),
        ),
      );
}

class _ResultView extends ConsumerWidget {
  final String mode, keyId, book;
  final Map<String, dynamic> result;
  final List<String> mistakes;
  final String? then;
  const _ResultView({required this.mode, required this.keyId, required this.result, required this.mistakes, required this.book, this.then});

  void _go(BuildContext context, Widget page) => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => page));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(servicesProvider);
    final score = result['score'] as int;
    final stars = starsFor(score);
    final isLesson = mode == 'lesson';
    final head = switch (mode) {
      'lesson' => score >= 90 ? 'ممتاز، أتقنت الدرس!' : (score >= 70 ? 'أحسنت!' : (score >= 60 ? 'جيد، أكملت الدرس!' : 'قرّبت! مراجعة قصيرة ثم نعيد الدرس')),
      'challenge' => result['passed'] == true ? 'نجحت في التحدي!' : 'محاولة جيدة! راجع النقاط الضعيفة وجرّب مرة ثانية',
      'skipcheck' => result['passed'] == true ? 'ممتاز! تقدر تتخطى الدروس الباقية' : 'كمّل الدروس بالترتيب، تقدمك ممتاز',
      'warmup' => 'يلا نعيد الدرس!',
      'review' => 'أنهيت مراجعة اليوم',
      _ => 'أنهيت دفتر الأخطاء',
    };
    final week = result['week'] as WeekProgress?;
    final weak = (result['weak'] as List?)?.cast<WeakTopic>() ?? const [];
    final next = isLesson ? s.packs.content.parseLessonId(keyId)?.next : null;
    final unitKey = isLesson ? keyId.substring(0, keyId.lastIndexOf('-')) : keyId;
    final uniq = mistakes.toSet().where((m) => m.isNotEmpty).take(8).toList();
    return ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (isLesson || mode == 'challenge') Center(child: Stars(stars, size: 48)),
          const SizedBox(height: 8),
          Text(head, textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
          Text('النتيجة: ${arNum(score)}٪', textAlign: TextAlign.center, style: TextStyle(color: context.c.text2)),
          if (result['xp'] != null) Text('+${arNum(result['xp'] as int)} ${s.strings.s('MC_POINTS')}', textAlign: TextAlign.center),
          if (week != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                  week.met ? 'حققت هدف الأسبوع (${arNum(week.days)} أيام)، ما شاء الله!' : 'هذا الأسبوع: ${arNum(week.days)} من ${arNum(week.goal)} أيام تدريب',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: context.c.success, fontWeight: FontWeight.w700)),
            ),
          if (result['error'] == true) const Text('تعذّر الحفظ، جرّب مرة ثانية.', textAlign: TextAlign.center),
          if (mode == 'challenge' && result['stampNew'] == true) _Banner('كسبت ختم الوحدة في رحلتك عبر السودان!', context.c.rewardC),
          if (mode == 'skipcheck' && result['passed'] == true)
            _Banner('تم اعتماد ${arNum(result['skipped'] as int)} دروس. تقدر ترجع لها في أي وقت.', context.c.primaryC),
          if (isLesson && result['offerSkip'] == true) _Banner('مستواك عالي في الوحدة دي! جرّب اختبار سريع لتتخطى الدروس الباقية.', context.c.primaryC),
          if (isLesson && result['challengeOpen'] == true && result['stamp'] != true)
            _Banner('أكملت كل دروس الوحدة! تحدي الوحدة مفتوح الآن.', context.c.rewardC),
          if (weak.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text('نقاط تحتاج مراجعة', style: TextStyle(fontWeight: FontWeight.w700)),
            for (final w in weak) Text('• ${w.titleAr} (${arNum(w.n)})'),
          ],
          if (uniq.isNotEmpty && mode != 'challenge') ...[
            const SizedBox(height: 12),
            const Text('راجع هذه الكلمات', style: TextStyle(fontWeight: FontWeight.w700)),
            Wrap(spacing: 8, children: [for (final m in uniq) Chip(label: Text(m, textDirection: TextDirection.ltr, style: en(context, size: 16)))]),
          ],
          const SizedBox(height: 20),
          if (isLesson && score < lessonPassScore)
            FilledButton(onPressed: () => _go(context, LessonScreen(mode: 'warmup', keyId: keyId)), child: const Text('مراجعة قصيرة ثم إعادة')),
          if (isLesson && result['offerSkip'] == true)
            OutlinedButton(onPressed: () => _go(context, LessonScreen(mode: 'skipcheck', keyId: unitKey)), child: const Text('اختبار سريع للتقدم')),
          if (isLesson && result['challengeOpen'] == true && result['stamp'] != true)
            FilledButton(onPressed: () => _go(context, ChallengeScreen(unitKey: unitKey)), child: const Text('تحدي الوحدة')),
          if (isLesson && score >= lessonPassScore && next != null)
            FilledButton(onPressed: () => _go(context, LessonScreen(mode: 'lesson', keyId: next)), child: const Text('الدرس التالي')),
          if (mode == 'warmup' && then != null)
            FilledButton(onPressed: () => _go(context, LessonScreen(mode: 'lesson', keyId: then!)), child: const Text('ابدأ الدرس الآن')),
          if (mode == 'challenge' && weak.isNotEmpty)
            OutlinedButton(onPressed: () => _go(context, LessonScreen(mode: 'mistakes', keyId: keyId)), child: const Text('راجع نقاط الضعف')),
          if (mode == 'challenge' && result['passed'] == true)
            FilledButton(onPressed: () => _go(context, JourneyScreen(book: book)), child: const Text('شوف رحلتك')),
          if ((mode == 'review' || mode == 'mistakes') && result['dueLeft'] != null)
            Text((result['dueLeft'] as int) > 0 ? 'باقي ${arNum(result['dueLeft'] as int)} للمراجعة لاحقاً' : 'خلصت مراجعة اليوم كلها!',
                textAlign: TextAlign.center),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: () => Navigator.of(context).pop(), child: const Text('رجوع')),
        ].map((w) => w is FilledButton || w is OutlinedButton ? Padding(padding: const EdgeInsets.only(top: 8), child: w) : w).toList());
  }
}

class _Banner extends StatelessWidget {
  final String text;
  final Color color;
  const _Banner(this.text, this.color);
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(12)),
        child: Text(text, style: const TextStyle(fontWeight: FontWeight.w700)),
      );
}
