import 'dart:async';
import 'dart:convert';
import 'dart:math' show Random;

import 'package:englishak_core/englishak_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services.dart';
import '../../core/feedback.dart';
import '../../core/hudhud.dart';
import '../../core/learning_profile.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../games/games_screen.dart';
import '../journey/journey_screen.dart';
import 'challenge_screen.dart';
import 'item_views.dart';
import 'exercise_views.dart';

Map<String, dynamic>? _catalog;
Future<Map<String, dynamic>> _loadCatalog() async => _catalog ??=
    jsonDecode(await rootBundle.loadString('assets/studio/activities.json'))
        as Map<String, dynamic>;

String bookOfItem(Map<String, dynamic> it, String fallback) {
  final id = it['id'] as String?;
  return id != null && id.length > 1 && RegExp('[1-3]').hasMatch(id[1])
      ? 'smile${id[1]}'
      : fallback;
}

/// One runner for every mode, ported from public/assets/js/lesson.js.
/// mode: lesson | review | mistakes | challenge | warmup | skipcheck ; keyId: lesson id / unit key.
class LessonScreen extends ConsumerStatefulWidget {
  final String mode;
  final String keyId;
  final bool timer;
  const LessonScreen(
      {super.key, required this.mode, this.keyId = '', this.timer = false});
  @override
  ConsumerState<LessonScreen> createState() => _LessonScreenState();
}

enum _Phase { loading, answer, checked, info, saving, done, empty, locked }

class _LessonScreenState extends ConsumerState<LessonScreen> {
  late final AppServices s = ref.read(servicesProvider);
  final List<Map<String, dynamic>> _all = [];
  final List<Map<String, dynamic>> _queue = [];
  final Map<String, int> _answers = {};
  final List<String> _mistakes = [];
  _Phase _phase = _Phase.loading;
  int _total = 0,
      _graded = 0,
      _cleared = 0,
      _gradedFirst = 0,
      _tries = 0,
      _combo = 0;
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
  int? _shuffleSeed;
  final _assisted = <String>{};
  final _evidence = <String, dynamic>{};
  void _note(String stage) {
    if (!_isLesson) return;
    if (stage == 'assisted') _assisted.add(_cur!['id']);
    _evidence["${_cur!['id']}:$stage"] = true;
    unawaited(s.db.setJson('practice:${widget.keyId}', Map.of(_evidence)));
  }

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
      if (found == null ||
          !s.canOpenUnit(found.unit.no) ||
          !s.packs.content.hasUnitItems(found.unit.key)) {
        setState(() => _phase = _Phase.locked);
        return;
      }
      _book = found.unit.book['id'] as String;
      _title = found.lesson['title_ar'] as String;
      items = s.packs.content
          .lessonItems(found.unit.key, found.lesson['id'] as String);
      await s.db.set('resume_lesson', widget.keyId);
      if (!mounted) return;
    } else {
      final sess = await e.buildSession(widget.mode, widget.keyId);
      if (sess == null) {
        setState(() => _phase = _Phase.locked);
        return;
      }
      _title = sess.titleAr;
      _then = sess.then;
      if (widget.keyId.startsWith('smile')) {
        _book = widget.keyId.substring(0, 6);
      }
      if (sess.items.isEmpty) {
        setState(() => _phase = _Phase.empty);
        return;
      }
      items = sess.items;
      if (widget.mode == 'challenge' && widget.timer) _startTimer(sess.timer);
    }
    final partial = _isLesson ? await s.db.getJson(_partialKey) : null;
    if (_isLesson) {
      _evidence.addAll(await s.db.getJson('practice:${widget.keyId}') ?? {});
    }
    _shuffleSeed = partial?['seed'] as int? ?? s.rng.nextInt(1 << 30);
    final shuffle = _isLesson ? Random(_shuffleSeed) : s.rng;
    final catalog = await _loadCatalog();
    if (!mounted) return;
    for (var i = 0; i < items.length; i++) {
      final item = studioItem(
          catalog, jsonDecode(jsonEncode(items[i])) as Map<String, dynamic>);
      if (item['_from'] == 'flash') {
        item.remove('img');
      }
      final c = shuffledOptions(item, shuffle);
      c['_idx'] = i;
      _all.add(c);
    }
    _queue.addAll(studioSequence(catalog, _isLesson ? widget.keyId : '', _all));
    _total = _all.length;
    _graded = _all.where(isGraded).length;
    if (partial != null && _restorePartial(partial)) return;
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

  /* ---------- partial save (lessons only) ---------- */
  Future<void> _savePartial() async {
    if (!_isLesson || _queue.isEmpty) return;
    await s.db.setJson(_partialKey, {
      'seed': _shuffleSeed,
      if (_cur?['_selection'] != null) 'selection': _cur?['_selection'],
      'errors': _cur?['_errors'],
      'retryNow': _cur?['_retryNow'],
      'checked': _phase == _Phase.checked && _cur?['_done'] == true,
      'feedback': _feedback,
      'ok': _feedbackOk,
      'hint': _hintUsed,
      'cleared': _cleared,
      'gradedFirst': _gradedFirst,
      'assisted': _assisted.toList(),
      'answers': _answers,
      'mistakes': _mistakes.take(12).toList(),
      'remaining': [
        for (final q in _queue)
          {
            'done': q['_done'] == true,
            'id': q['id'],
            'idx': q['_idx'],
            'retry': q['_retry'] == true,
            'skipped': q['_skipped'] == true
          }
      ],
      'ts': DateTime.now().millisecondsSinceEpoch,
    });
  }

  bool _restorePartial(Map<String, dynamic> j) {
    final rem = <Map<String, dynamic>>[];
    for (final r in (j['remaining'] as List).cast<Map<String, dynamic>>()) {
      final idx = r['id'] is String
          ? _all.indexWhere((it) => it['id'] == r['id'])
          : r['idx'] as int;
      if (idx < 0 || idx >= _all.length) continue;
      rem.add({
        ..._all[idx],
        '_done': r['done'] == true,
        '_retry': r['retry'] == true,
        '_skipped': r['skipped'] == true
      });
    }
    if (rem.isEmpty) return false;
    _queue
      ..clear()
      ..addAll(rem);
    _cleared = (j['cleared'] as num?)?.toInt() ?? (_all.length - rem.length);
    _gradedFirst = (j['gradedFirst'] as num?)?.toInt() ?? 0;
    _assisted.addAll((j['assisted'] as List? ?? const []).cast<String>());
    _answers.addAll(((j['answers'] as Map?) ?? const {})
        .map((k, v) => MapEntry(k as String, (v as num).toInt())));
    _mistakes.addAll(((j['mistakes'] as List?) ?? const []).cast<String>());
    final selection = j['selection'];
    _cur!['_selection'] = selection is List && _cur!['t'] != 'sort'
        ? selection.cast<int>()
        : selection;
    _cur!['_errors'] = j['errors'];
    _cur!['_retryNow'] = j['retryNow'];
    if (_cur?['_done'] == true && j['checked'] == true) {
      setState(() {
        _phase = _Phase.checked;
        _feedback = j['feedback'] as String?;
        _feedbackOk = j['ok'] == true;
        _render++;
      });
      return true;
    }
    _show();
    if (j['hint'] == true) {
      setState(() {
        _hintUsed = true;
        _hintLevel = 1;
      });
    }
    return true;
  }

  /* ---------- flow ---------- */
  void _show() {
    if (!mounted) return;
    if (_queue.isEmpty) {
      _finish();
      return;
    }
    setState(() {
      _phase = infoTypes.contains(_cur!['t']) ? _Phase.info : _Phase.answer;
      _tries = 0;
      _hintUsed = false;
      _hintLevel = 0;
      _selected = _cur?['_selection'];
      if ((_cur?['_errors'] ?? 0) >= 2) {
        _hintLevel = 1;
        _hintUsed = true;
      }
      _feedback = null;
      _render++;
    });
  }

  void _award(Map<String, dynamic> it, bool firstOk) {
    final id = it['id'] as String?;
    if (id != null && isGraded(it) && !_answers.containsKey(id)) {
      _answers[id] = firstOk ? (_hintUsed ? 2 : 1) : 0;
    }
    if (firstOk) {
      _gradedFirst++;
      _combo++;
    } else {
      _combo = 0;
    }
  }

  String _correctText(Map<String, dynamic> it) {
    if (it['t'] == 'tiles' || it['t'] == 'sort') return studioCorrect(it);
    if (it['t'] == 'order' || it['t'] == 'type') return it['a'].toString();
    if (it['o'] is List && it['a'] is int) {
      return (it['o'] as List)[it['a'] as int].toString();
    }
    if (it['pairs'] is List && (it['pairs'] as List).isNotEmpty) {
      return ((it['pairs'] as List).first as List).first.toString();
    }
    return '';
  }

  void _check() {
    final it = _cur!;
    bool ok;
    switch (it['t']) {
      case 'tiles':
      case 'sort':
        ok = studioChecks(it, _selected);
      case 'order':
        ok = checkOrder(it, (_selected as List<int>?) ?? const []);
      case 'type':
        ok = checkTyped(it, (_selected as String?) ?? '');
      default:
        ok = _selected == it['a'];
    }
    _tries++;
    ref.read(feedbackProvider).play(ok ? Cue.correct : Cue.incorrect);
    _resolve(ok);
  }

  /// Shared by check() and the match widget.
  void _resolve(bool ok) {
    final it = _cur!;
    final bread = it['id'] == 's2u1l1-07' && _isLesson;
    if (bread && !ok) {
      final errors = (it['_errors'] as int? ?? 0) + 1;
      final library = it['o'][_selected] == 'At the library';
      if (errors == 1) {
        _award(it, false);
        _mistakes.add(_correctText(it));
      }
      setState(() {
        it.addAll({
          '_errors': errors,
          '_retryNow': true,
          '_done': true,
          '_retry': true
        });
        _phase = _Phase.checked;
        _feedbackOk = false;
        _feedback = errors >= 2
            ? _all.firstWhere((v) => v['id'] == 's2u1l1-02')['ex_ar']
            : library
                ? 'المكتبة مكان لاستعارة الكتب. أين يصنع الخبّاز الخبز؟'
                : 'نشتري الدواء من الصيدلية. أين يصنع الخبّاز الخبز؟';
      });
      _savePartial();
      return;
    }
    if (ok) {
      _note(_hintUsed || it['_retry'] == true ? 'assisted' : 'independent');
    }
    if (ok &&
        it['id'] == 's2u1l1-10' &&
        _evidence['s2u1l1-08:independent'] == true &&
        !_hintUsed &&
        it['_retry'] != true) {
      _note('later');
    }
    final explanation = bread ? 'نشتري الخبز من المخبز.' : it['why_ar'];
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
        if (widget.mode == 'exam') {
          _cleared++;
        } else {
          _queue.add({...it, '_retry': true, '_selection': null});
        }
        _queue.insert(0, {...it, '_done': true});
      }
      if (explanation is String) _feedback = '$_feedback\n$explanation';
    });
    _savePartial();
  }

  void _matchDone(bool firstOk) {
    ref.read(feedbackProvider).play(Cue.match);
    _tries = 1;
    if (firstOk) {
      _resolve(true);
    } else {
      _note('assisted');
      // match: finished but with mistakes → counts as not first-try, does not repeat (lesson.js)
      final it = _cur!;
      setState(() {
        _phase = _Phase.checked;
        _feedbackOk = true;
        _feedback = 'أكملت المطابقة';
        final explanation = it['why_ar'];
        if (explanation is String) _feedback = '$_feedback\n$explanation';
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
      if (widget.mode != 'exam' && it['_skipped'] != true) {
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
    ref.read(feedbackProvider).play(Cue.tap);
    if (_cur?['_retryNow'] == true) {
      _cur!
        ..remove('_selection')
        ..remove('_retryNow')
        ..remove('_done');
      _show();
      _savePartial();
      return;
    }
    if (_phase == _Phase.info) {
      _note('seen');
      _queue.removeAt(0);
      _cleared++;
      _savePartial();
    } else if (_cur?['_done'] == true) {
      _queue.removeAt(0);
      _hintUsed = false;
      _savePartial();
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
    _savePartial();
  }

  Future<void> _finish() async {
    if (_phase == _Phase.saving || _phase == _Phase.done) return;
    setState(() => _phase = _Phase.saving);
    _ticker?.cancel();
    final score = lessonScore(_gradedFirst, _graded);
    final effects = ref.read(feedbackProvider);
    final list = [for (final e in _answers.entries) (e.key, e.value)];
    Map<String, dynamic> r = {
      'score': score,
      'independent': _answers.values.where((v) => v == 1).length,
      'assisted': _assisted.length,
    };
    try {
      if (_isLesson) {
        final before = await s.store.bestScore(widget.keyId);
        final x = await s.engine.saveLesson(widget.keyId, score, list);
        r['newMastery'] = score >= 90 && (before ?? 0) < 90;
        if (r['newMastery'] == true) {
          final mastered = (await s.store.progressRows())
              .where((row) => row.best >= 90)
              .length;
          r['newLevel'] = await levelMilestone(mastered);
        }
        r.addAll({
          'xp': x.xp,
          'stars': x.stars,
          'offerSkip': x.offerSkip,
          'challengeOpen': x.challengeOpen,
          'stamp': x.stamp,
          'warmup': x.warmup
        });
      } else {
        final x = await s.engine.finishSession(widget.mode, widget.keyId, list);
        r.addAll({
          'passed': x.passed,
          'stampNew': x.stampNew,
          'skipped': x.skipped,
          'weak': x.weak,
          'correct': x.correct,
          'total': x.total
        });
        r['dueLeft'] = await s.store.dueCount(s.license.now());
      }
      r['week'] = await s.engine.week();
      if (_isLesson) {
        await s.db.remove(_partialKey);
        if (await s.db.get('resume_lesson') == widget.keyId) {
          await s.db.remove('resume_lesson');
        }
      }
    } catch (_) {
      r['error'] = true;
    }
    if (!mounted) return;
    final cue = r['stampNew'] == true
        ? Cue.achievement
        : r['newMastery'] == true
            ? Cue.milestone
            : widget.mode == 'exam'
                ? Cue.results
                : score >= 90
                    ? Cue.celebration
                    : Cue.complete;
    effects.play(cue, then: ((r['xp'] as int?) ?? 0) > 0 ? Cue.xp : null);
    bumpRefresh(ref);
    setState(() {
      _result = r;
      _phase = _Phase.done;
    });
  }

  Future<bool> _confirmExit() async {
    if (_phase == _Phase.saving) return false;
    if (_phase == _Phase.done || _queue.isEmpty) return true;
    final leave = await confirmDialog(context, 'هل تريد الخروج من الدرس؟',
        'تقدّمك الجزئي محفوظ على هذا الجهاز.',
        yes: 'خروج', no: 'تابع');
    if (leave) await _savePartial();
    return leave;
  }

  /* ---------- UI ---------- */
  @override
  Widget build(BuildContext context) {
    final progress = _total == 0 ? 0.0 : (_cleared / _total).clamp(0.0, 1.0);
    return Theme(
        data: studioTheme(Theme.of(context)),
        child: Builder(
            builder: (context) => PopScope(
                  canPop: false,
                  onPopInvokedWithResult: (didPop, _) async {
                    if (didPop) return;
                    if (await _confirmExit() && context.mounted) {
                      Navigator.of(context).pop();
                    }
                  },
                  child: Scaffold(
                    appBar: AppBar(
                      title: Text(
                          _total > 0 && _phase != _Phase.done
                              ? 'نشاط ${arNum((_cleared + 1).clamp(1, _total))} من ${arNum(_total)}'
                              : _title,
                          style: const TextStyle(fontSize: 16)),
                      actions: [
                        const AudioSpeedMenu(),
                        if (_ticker != null ||
                            (widget.timer &&
                                _timeLeft == 0 &&
                                _phase != _Phase.done))
                          TextButton(
                            onPressed: () =>
                                setState(() => _timerHidden = !_timerHidden),
                            child: Text(
                                _timerHidden
                                    ? '⏱'
                                    : (_timeLeft > 0
                                        ? '${_timeLeft ~/ 60}:${(_timeLeft % 60).toString().padLeft(2, '0')}'
                                        : 'انتهى الوقت. يمكنك المتابعة'),
                                textDirection: TextDirection.ltr),
                          ),
                      ],
                      bottom: PreferredSize(
                        preferredSize: const Size.fromHeight(18),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 3),
                          child: TweenAnimationBuilder<double>(
                            tween: Tween(end: progress),
                            duration: reduceFeedbackMotion(context, ref)
                                ? Duration.zero
                                : const Duration(milliseconds: 220),
                            builder: (context, value, _) =>
                                LinearProgressIndicator(
                              semanticsLabel: 'تقدم الدرس',
                              value: value,
                              minHeight: 11,
                              borderRadius: BorderRadius.circular(30),
                              backgroundColor:
                                  Theme.of(context).colorScheme.outlineVariant,
                            ),
                          ),
                        ),
                      ),
                    ),
                    body: SafeArea(child: _body(context)),
                    bottomNavigationBar: ConstrainedBox(
                        constraints: BoxConstraints(
                            maxHeight: MediaQuery.sizeOf(context).height * .52),
                        child: SingleChildScrollView(child: _footer(context))),
                  ),
                )));
  }

  Widget _body(BuildContext context) {
    switch (_phase) {
      case _Phase.loading:
      case _Phase.saving:
        return const Center(child: CircularProgressIndicator());
      case _Phase.locked:
        return _Message(widget.mode == 'challenge'
            ? 'التحدي يفتح بعد اجتياز كل دروس الوحدة (٦٠٪ فأكثر).'
            : s.strings.lockedUnit);
      case _Phase.empty:
        return _Message(
            widget.mode == 'mistakes'
                ? 'دفترك نظيف! أي سؤال تخطئ فيه يظهر هنا لتتدرب عليه.'
                : 'أتممت مراجعة اليوم. يمكنك متابعة درسك أو تجربة لعبة قصيرة.',
            action: FilledButton(
                onPressed: () => Navigator.of(context).pushReplacement(
                    MaterialPageRoute(builder: (_) => const GamesScreen())),
                child: const Text('العب لعبة')));
      case _Phase.done:
        return _ResultView(
            mode: widget.mode,
            keyId: widget.keyId,
            result: _result!,
            mistakes: _mistakes,
            book: _book,
            then: _then);
      default:
        final it = _cur!;
        final book = bookOfItem(it, _book);
        final exampleId = switch (it['id']) {
          's2u1l1-07' => 's2u1l1-02',
          's2u1l1-08' || 's2u1l1-10' => 's2u1l1-03',
          _ => it['_from'] == 'flash' ? it['id'] as String? : null,
        };
        final model = exampleId == null
            ? null
            : s.packs.content.itemFind(exampleId)?.item;
        return Center(
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: ListView(
                  key: ValueKey(_render),
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
                  children: [
                    if (_hintUsed && _phase == _Phase.answer)
                      const Hudhud(HudhudPose.hint)
                    else if (it['say'] != null && _phase == _Phase.answer)
                      const Hudhud(HudhudPose.listen),
                    ItemView(
                      key: ValueKey('item$_render'),
                      item: it,
                      book: book,
                      locked: _phase == _Phase.checked,
                      hintLevel: _hintLevel,
                      onSelect: (v) {
                        setState(() => _selected = v);
                        it['_selection'] = v;
                        _savePartial();
                      },
                      onMatchDone: _matchDone,
                    ),
                    if (model != null &&
                        model['ex'] is String &&
                        _phase == _Phase.checked &&
                        (it['_retryNow'] != true || (it['_errors'] ?? 0) >= 2))
                      Card(
                          child: ListTile(
                              title: Text(model['ex'],
                                  textDirection: TextDirection.ltr,
                                  style: en(context)),
                              trailing: HearButton(book, model['audio_ex']))),
                    if (_combo >= 3 && _phase == _Phase.checked && _feedbackOk)
                      Center(
                          child: Text('${arNum(_combo)} إجابات صحيحة متتالية',
                              style: TextStyle(color: context.c.success))),
                  ],
                )));
    }
  }

  Widget? _footer(BuildContext context) {
    if (_phase == _Phase.done ||
        _phase == _Phase.loading ||
        _phase == _Phase.saving ||
        _phase == _Phase.locked ||
        _phase == _Phase.empty) {
      return null;
    }
    final it = _cur!;
    final checked = _phase == _Phase.checked;
    final canCheck = switch (it['t']) {
      'tiles' || 'sort' => studioReady(it, _selected),
      'order' => (_selected as List<int>?)?.length == (it['w'] as List).length,
      'type' => norm((_selected as String?) ?? '').isNotEmpty,
      'match' => false,
      _ => _selected != null,
    };
    final bg = checked
        ? (_feedbackOk ? context.c.successC : context.c.errorC)
        : Theme.of(context).colorScheme.surface;
    return Container(
      color: bg,
      padding: EdgeInsets.fromLTRB(
          16, 10, 16, 10 + MediaQuery.of(context).padding.bottom),
      child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_feedback != null)
              ConstrainedBox(
                  constraints: BoxConstraints(
                      maxHeight: MediaQuery.sizeOf(context).height * .34),
                  child: SingleChildScrollView(
                      child: TweenAnimationBuilder<double>(
                    key: ValueKey(_render),
                    duration: reduceFeedbackMotion(context, ref)
                        ? Duration.zero
                        : const Duration(milliseconds: 220),
                    tween: Tween(begin: .65, end: 1),
                    builder: (context, opacity, child) =>
                        Opacity(opacity: opacity, child: child),
                    child: Semantics(
                      liveRegion: true,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(children: [
                          Hudhud(
                              _feedbackOk ? HudhudPose.cheer : HudhudPose.hint,
                              message: false),
                          const SizedBox(width: 7),
                          Expanded(
                              child: Text(_feedback!,
                                  style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 16,
                                      height: 1.5,
                                      color: _feedbackOk
                                          ? context.c.onSuccessC
                                          : context.c.onErrorC))),
                        ]),
                      ),
                    ),
                  ))),
            if (_hintUsed && !checked)
              Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text('ستُسجّل هذه المحاولة بمساعدة.',
                      style: TextStyle(color: context.c.text2, fontSize: 15))),
            if (MediaQuery.textScalerOf(context).scale(16) > 20 &&
                !checked &&
                _phase == _Phase.answer &&
                it['t'] != 'match')
              Wrap(children: [
                TextButton(onPressed: _skip, child: const Text('تخطّ')),
                if (!['tiles', 'sort'].contains(it['t']))
                  TextButton(
                      onPressed: _hintUsed ? null : _hint,
                      child: const Text('تلميح'))
              ]),
            Row(children: [
              if (MediaQuery.textScalerOf(context).scale(16) <= 20 &&
                  !checked &&
                  _phase == _Phase.answer &&
                  it['t'] != 'match') ...[
                TextButton(onPressed: _skip, child: const Text('تخطّ')),
                if (!['tiles', 'sort'].contains(it['t']))
                  TextButton(
                      onPressed: _hintUsed ? null : _hint,
                      child: const Text('تلميح')),
                const SizedBox(width: 4),
              ],
              Expanded(
                child: FilledButton(
                  onPressed: _phase == _Phase.info || checked
                      ? _next
                      : (canCheck ? _check : null),
                  child: Text(_phase == _Phase.info
                      ? ('التالي')
                      : (checked
                          ? (it['_retryNow'] == true
                              ? ((it['_errors'] ?? 0) >= 2
                                  ? 'جرّب خيارين'
                                  : 'حاول مجددًا')
                              : 'التالي')
                          : 'تحقق')),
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
            Text(text,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 16),
            if (action != null) action!,
            TextButton(
                onPressed: () => Navigator.of(context).maybePop(),
                child: const Text('رجوع')),
          ]),
        ),
      );
}

class _ResultView extends ConsumerWidget {
  final String mode, keyId, book;
  final Map<String, dynamic> result;
  final List<String> mistakes;
  final String? then;
  const _ResultView(
      {required this.mode,
      required this.keyId,
      required this.result,
      required this.mistakes,
      required this.book,
      this.then});

  void _go(BuildContext context, Widget page) => Navigator.of(context)
      .pushReplacement(MaterialPageRoute(builder: (_) => page));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(servicesProvider);
    final score = result['score'] as int;
    final stars = starsFor(score);
    final isLesson = mode == 'lesson';
    final head = switch (mode) {
      'lesson' => score >= 90
          ? 'ممتاز، أكملت الدرس!'
          : (score >= 70
              ? 'أحسنت!'
              : (score >= 60
                  ? 'جيد، أكملت الدرس!'
                  : 'لنراجع الأسئلة ثم نعيد الدرس.')),
      'challenge' => result['passed'] == true
          ? 'نجحت في التحدي!'
          : 'محاولة جيدة! راجع النقاط الضعيفة وجرّب مرة ثانية',
      'skipcheck' => result['passed'] == true
          ? 'ممتاز! يمكنك تخطّي الدروس المتبقية'
          : 'تابع الدروس بالترتيب، تقدمك ممتاز',
      'warmup' => 'لنعِد الدرس!',
      'review' => 'أنهيت مراجعة اليوم',
      _ => 'أنهيت دفتر الأخطاء',
    };
    final week = result['week'] as WeekProgress?;
    final weak = (result['weak'] as List?)?.cast<WeakTopic>() ?? const [];
    final next = isLesson ? s.packs.content.parseLessonId(keyId)?.next : null;
    final unitKey =
        isLesson ? keyId.substring(0, keyId.lastIndexOf('-')) : keyId;
    final uniq = mistakes.toSet().where((m) => m.isNotEmpty).take(8).toList();
    final view = ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (isLesson || mode == 'challenge')
            Center(child: Stars(stars, size: 48)),
          const SizedBox(height: 8),
          Center(
              child: Hudhud(score >= 70 ? HudhudPose.done : HudhudPose.hint,
                  message: false)),
          Text(head,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall),
          Text('النتيجة: ${arNum(score)}٪',
              textAlign: TextAlign.center,
              style: TextStyle(color: context.c.text2)),
          if (isLesson) ...[
            Text('أجبت دون مساعدة عن ${arNum(result['independent'])} أسئلة.',
                textAlign: TextAlign.center),
            if (result['assisted'] > 0)
              Text('أجبت بمساعدة عن ${arNum(result['assisted'])} من الأسئلة.',
                  textAlign: TextAlign.center),
          ],
          if (result['newLevel'] case final String level)
            _Banner('وصلت لمستوى $level!', context.c.rewardC),
          if (result['xp'] != null)
            Text('+${arNum(result['xp'] as int)} ${s.strings.s('MC_POINTS')}',
                textAlign: TextAlign.center),
          if (week != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                  week.met
                      ? 'حققت هدف الأسبوع (${arNum(week.days)} أيام)، ما شاء الله!'
                      : 'هذا الأسبوع: ${arNum(week.days)} من ${arNum(week.goal)} أيام تدريب',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: context.c.success, fontWeight: FontWeight.w700)),
            ),
          if (result['error'] == true)
            const Text('تعذّر الحفظ، جرّب مرة ثانية.',
                textAlign: TextAlign.center),
          if (mode == 'challenge' && result['stampNew'] == true)
            _Banner('كسبت ختم الوحدة في رحلتك عبر السودان!', context.c.rewardC),
          if (mode == 'skipcheck' && result['passed'] == true)
            _Banner(
                'تم اعتماد ${arNum(result['skipped'] as int)} دروس. يمكنك العودة إليها في أي وقت.',
                context.c.primaryC),
          if (isLesson && result['offerSkip'] == true)
            _Banner('يمكنك إجراء اختبار قصير لتخطّي الدروس المتبقية.',
                context.c.primaryC),
          if (isLesson &&
              result['challengeOpen'] == true &&
              result['stamp'] != true)
            _Banner('أكملت كل دروس الوحدة! تحدي الوحدة مفتوح الآن.',
                context.c.rewardC),
          if (weak.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text('نقاط تحتاج مراجعة',
                style: TextStyle(fontWeight: FontWeight.w700)),
            for (final w in weak) Text('• ${w.titleAr} (${arNum(w.n)})'),
          ],
          if (uniq.isNotEmpty && mode != 'challenge') ...[
            const SizedBox(height: 12),
            const Text('راجع هذه الكلمات',
                style: TextStyle(fontWeight: FontWeight.w700)),
            Wrap(spacing: 8, children: [
              for (final m in uniq)
                Chip(
                    label: Text(m,
                        textDirection: TextDirection.ltr,
                        style: en(context, size: 16)))
            ]),
          ],
          const SizedBox(height: 20),
          if (isLesson && score < lessonPassScore)
            FilledButton(
                onPressed: () =>
                    _go(context, LessonScreen(mode: 'warmup', keyId: keyId)),
                child: const Text('مراجعة قصيرة ثم إعادة')),
          if (isLesson && result['offerSkip'] == true)
            OutlinedButton(
                onPressed: () => _go(
                    context, LessonScreen(mode: 'skipcheck', keyId: unitKey)),
                child: const Text('اختبار سريع للتقدم')),
          if (isLesson &&
              result['challengeOpen'] == true &&
              result['stamp'] != true)
            FilledButton(
                onPressed: () =>
                    _go(context, ChallengeScreen(unitKey: unitKey)),
                child: const Text('تحدي الوحدة')),
          if (isLesson && score >= lessonPassScore && next != null)
            FilledButton(
                onPressed: () =>
                    _go(context, LessonScreen(mode: 'lesson', keyId: next)),
                child: const Text('الدرس التالي')),
          if (mode == 'warmup' && then != null)
            FilledButton(
                onPressed: () =>
                    _go(context, LessonScreen(mode: 'lesson', keyId: then!)),
                child: const Text('ابدأ الدرس الآن')),
          if ((mode == 'challenge' || mode == 'exam') && weak.isNotEmpty)
            OutlinedButton(
                onPressed: () =>
                    _go(context, LessonScreen(mode: 'mistakes', keyId: keyId)),
                child: const Text('راجع نقاط الضعف')),
          if (mode == 'challenge' && result['passed'] == true)
            FilledButton(
                onPressed: () => _go(context, JourneyScreen(book: book)),
                child: const Text('اعرض رحلتك')),
          if ((mode == 'review' || mode == 'mistakes') &&
              result['dueLeft'] != null)
            Text(
                (result['dueLeft'] as int) > 0
                    ? 'باقي ${arNum(result['dueLeft'] as int)} للمراجعة لاحقاً'
                    : 'أنهيت مراجعة اليوم!',
                textAlign: TextAlign.center),
          const SizedBox(height: 8),
          OutlinedButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('رجوع')),
        ]
            .map((w) => w is FilledButton || w is OutlinedButton
                ? Padding(padding: const EdgeInsets.only(top: 8), child: w)
                : w)
            .toList());
    return Stack(children: [
      view,
      if (score >= 70 && !reduceFeedbackMotion(context, ref))
        const Positioned.fill(child: _LessonConfetti())
    ]);
  }
}

class _LessonConfetti extends StatelessWidget {
  const _LessonConfetti();
  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: RepaintBoundary(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 850),
            builder: (context, value, _) => CustomPaint(
                painter: _ConfettiPaint(value), size: Size.infinite),
          ),
        ),
      );
}

class _ConfettiPaint extends CustomPainter {
  final double t;
  const _ConfettiPaint(this.t);
  @override
  void paint(Canvas canvas, Size size) {
    if (t >= 1) return;
    const colors = [
      Color(0xFF8865E5),
      Color(0xFFE2804E),
      Color(0xFF198C77),
      Color(0xFFF7B935)
    ];
    final pen = Paint();
    for (var i = 0; i < 24; i++) {
      final vx = ((i * 37) % 31 - 15) * .033;
      final px = size.width * (.5 + vx * t);
      final py = size.height *
          (.18 - (.16 + (i % 4) * .02) * t + (.5 + (i % 5) * .035) * t * t);
      pen.color = colors[i % colors.length].withAlpha((255 * (1 - t)).round());
      canvas.save();
      canvas.translate(px, py);
      canvas.rotate(i + t * 6);
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              const Rect.fromLTWH(-3, -4, 6, 8), const Radius.circular(1)),
          pen);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPaint oldDelegate) =>
      oldDelegate.t != t;
}

class _Banner extends StatelessWidget {
  final String text;
  final Color color;
  const _Banner(this.text, this.color);
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: color, borderRadius: BorderRadius.circular(12)),
        child: Text(text, style: const TextStyle(fontWeight: FontWeight.w700)),
      );
}
