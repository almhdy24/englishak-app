import 'dart:async';
import 'dart:math';

import 'package:englishak_core/englishak_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services.dart';
import '../../core/feedback.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

const games = {
  'match-race': ('سباق المطابقة', 'Word Match Race', 'طابق الصورة بالكلمة واهزم وقتك السابق', 'game-race'),
  'memory': ('بطاقات الذاكرة', 'Memory Cards', 'اقلب البطاقات واجمع الصورة مع كلمتها', 'game-memory'),
  'spelling': ('بنّاء الكلمات', 'Spelling Builder', 'اسمع الكلمة وركّبها حرفاً حرفاً', 'game-spell'),
  'train': ('قطار الجمل', 'Sentence Train', 'رتّب عربات القطار لتكوين جملة صحيحة', 'game-train'),
  'listen': ('اسمع واختر', 'Listen and Tap', 'اسمع الكلمة واضغط على صورتها', 'game-listen'),
  'fix': ('صحّح الجملة', 'Fix the Sentence', 'اكتشف الخطأ الشائع وصحّحه', 'game-fix'),
};

final _poolProvider = FutureProvider.autoDispose<GamePool>((ref) async {
  final s = ref.watch(servicesProvider);
  final key = await s.engine.currentUnitKey() ?? 'smile1-u1';
  final due = await s.engine.dueItemIds(limit: 40);
  final book = key.substring(0, 6);
  return buildGamePool(s.packs.content, key, due, imagePath: (n) => s.packs.imagePath(book, n));
});

class GamesScreen extends ConsumerWidget {
  const GamesScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(servicesProvider);
    ref.watch(refreshProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('العب لعبة')),
      body: FutureBuilder<Map<String, ({int best, int plays})>>(
        future: s.store.gameScores(),
        builder: (context, snap) => GridView.count(
          padding: const EdgeInsets.all(16),
          crossAxisCount: MediaQuery.of(context).size.width > 600 ? 3 : 2,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: .82,
          children: [
            for (final g in games.entries)
              Card(
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => GameScreen(game: g.key))).then((_) => bumpRefresh(ref)),
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      CommonImage('icons/${g.value.$4}.webp', size: 64),
                      Text(g.value.$1, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
                      Text(g.value.$2, textDirection: TextDirection.ltr, style: en(context, size: 13).copyWith(color: context.c.text2)),
                      Text(g.value.$3, textAlign: TextAlign.center, style: TextStyle(fontSize: 15, color: context.c.text2)),
                      if (snap.data?[g.key] != null)
                        Text('لعبت ${arNum(snap.data![g.key]!.plays)} مرة', style: TextStyle(fontSize: 15, color: context.c.success)),
                    ]),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Shared game frame: progress, gentle feedback, first-try answers → review items, stars at the end.
class GameScreen extends ConsumerStatefulWidget {
  final String game;
  const GameScreen({super.key, required this.game});
  @override
  ConsumerState<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends ConsumerState<GameScreen> {
  late final AppServices s = ref.read(servicesProvider);
  final Map<String, int> answers = {};
  int correct = 0, total = 0;
  double progress = 0;
  String info = '';
  bool infoGood = true;
  ({int best, int plays})? best;
  int? points;
  final sw = Stopwatch()..start();

  void mark(String id, bool ok) {
    ref.read(feedbackProvider).play(ok ? (['match-race', 'memory'].contains(widget.game) ? Cue.match : Cue.correct) : Cue.incorrect);
    if (answers.containsKey(id)) return;
    answers[id] = ok ? 1 : 0;
    total++;
    if (ok) correct++;
  }

  void say(String text, {bool good = true}) => setState(() {
        info = text;
        infoGood = good;
      });

  /// Deferred: children call these from initState/_setup, i.e. during the parent's build.
  void setProgress(int done, int all) => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => progress = all == 0 ? 0 : done / all);
      });
  void sayLater(String text) => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) say(text);
      });

  Future<void> finish(int pts) async {
    ref.read(feedbackProvider).play(Cue.results);
    sw.stop();
    await s.engine.finishSession('game', '', [for (final e in answers.entries) (e.key, e.value)], game: widget.game, points: pts);
    final scores = await s.store.gameScores();
    if (mounted) {
      setState(() {
        points = pts;
        best = scores[widget.game];
        progress = 1;
      });
    }
  }

  @override
  void dispose() {
    s.audio.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final meta = games[widget.game]!;
    final pool = ref.watch(_poolProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(meta.$1),
        bottom: PreferredSize(preferredSize: const Size.fromHeight(8), child: LinearProgressIndicator(value: progress, minHeight: 8)),
      ),
      body: pool.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const Center(child: Text('تعذّر تحميل اللعبة.')),
        data: (p) {
          if (points != null) return _done(context);
          final need = switch (widget.game) {
            'train' => p.sentences.length >= 3,
            'fix' => p.fixes.length >= 3,
            'spelling' => p.words.length >= 3,
            _ => p.words.length >= 4
          };
          if (!need) {
            return const Center(
                child: Padding(padding: EdgeInsets.all(24), child: Text('لا توجد كلمات كافية لهذه اللعبة في وحدتك الحالية. جرّب لعبة ثانية.')));
          }
          return Column(children: [
            Semantics(
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(info, style: TextStyle(fontWeight: FontWeight.w700, color: infoGood ? context.c.success : context.c.onRewardC)),
              ),
            ),
            Expanded(
              child: switch (widget.game) {
                'match-race' => _MatchRace(p, this),
                'memory' => _Memory(p, this),
                'spelling' => _Spelling(p, this),
                'train' => _Train(p, this),
                'listen' => _Listen(p, this),
                _ => _Fix(p, this),
              },
            ),
          ]);
        },
      ),
    );
  }

  Widget _done(BuildContext context) {
    final acc = total == 0 ? 1.0 : correct / total;
    final stars = acc >= .9 ? 3 : (acc >= .7 ? 2 : 1);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Stars(stars, size: 52),
          Text(stars == 3 ? 'ممتاز!' : (stars == 2 ? 'أحسنت!' : 'كل لعبة تقوّيك أكثر'), style: Theme.of(context).textTheme.headlineSmall),
          Text('صح: ${arNum(correct)} من ${arNum(total)}'),
          if (best != null)
            Text(widget.game == 'match-race'
                ? 'أفضل وقت لك: ${((1000 - best!.best) / 5).toStringAsFixed(1)} ثانية'
                : 'أفضل نتيجة لك: ${arNum(best!.best)}'),
          const SizedBox(height: 16),
          FilledButton(
              onPressed: () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => GameScreen(game: widget.game))),
              child: const Text('العب مرة ثانية')),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: () => Navigator.of(context).pop(), child: const Text('كل الألعاب')),
        ]),
      ),
    );
  }
}

List<T> _pick<T>(List<T> l, int n, Random r) => (List<T>.of(l)..shuffle(r)).take(n).toList();
String _book(String id) => 'smile${id[1]}';

Widget _face(GameWord w, {double size = 72}) => w.img != null
    ? PackImage(_book(w.id), w.img!.split('/').last.split('.').first, size: size)
    : Text(w.ar, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18));

Widget _bigButton(BuildContext c, Widget child, VoidCallback? onTap, {Color? color}) => Padding(
      padding: const EdgeInsets.all(5),
      child: Material(
        color: color ?? Theme.of(c).colorScheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: c.c.border, width: 2)),
        child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(12),
            child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 64, minWidth: 56),
                child: Center(child: Padding(padding: const EdgeInsets.all(6), child: child)))),
      ),
    );

/* 1) Word Match Race: two rounds of 4 pairs, beat your own time */
class _MatchRace extends StatefulWidget {
  final GamePool p;
  final _GameScreenState g;
  const _MatchRace(this.p, this.g);
  @override
  State<_MatchRace> createState() => _MatchRaceState();
}

class _MatchRaceState extends State<_MatchRace> {
  late final List<List<GameWord>> rounds;
  int r = 0, done = 0;
  final Set<String> gone = {};
  String? selL, selR;
  late List<GameWord> left, right;
  Timer? t;

  @override
  void initState() {
    super.initState();
    final pics = widget.p.words.where((w) => w.img != null).toList();
    final src = pics.length >= 4 ? pics : widget.p.words;
    rounds = [_pick(src, 4, widget.g.s.rng), _pick(src, 4, widget.g.s.rng)];
    _round();
    t = Timer.periodic(const Duration(milliseconds: 200), (_) => mounted ? setState(() {}) : null);
    widget.g.sayLater('طابق الكلمة مع صورتها أو معناها');
  }

  void _round() {
    left = _pick(rounds[r], 4, widget.g.s.rng);
    right = _pick(rounds[r], 4, widget.g.s.rng);
    gone.clear();
  }

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  void _tap(bool isLeft, GameWord w) {
    if (gone.contains(w.id)) return;
    if (!isLeft) widget.g.s.audio.play(_book(w.id), w.audio);
    setState(() => isLeft ? selL = w.id : selR = w.id);
    if (selL == null || selR == null) return;
    if (selL == selR) {
      widget.g.mark(w.id, true);
      gone.add(w.id);
      done++;
      widget.g.setProgress(done, 8);
      selL = selR = null;
      if (gone.length == rounds[r].length) {
        if (++r < rounds.length) {
          setState(_round);
        } else {
          t?.cancel();
          widget.g.finish(max(10, 1000 - (widget.g.sw.elapsedMilliseconds / 200).round()));
        }
      }
    } else {
      widget.g.mark(selL!, false);
      widget.g.mark(selR!, false);
      Future.delayed(const Duration(milliseconds: 350), () => mounted ? setState(() => selL = selR = null) : null);
    }
  }

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(12), children: [
        Center(
            child: Text('${(widget.g.sw.elapsedMilliseconds / 1000).toStringAsFixed(1)} s',
                textDirection: TextDirection.ltr, style: en(context, size: 22, weight: FontWeight.w700))),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
              child: Column(children: [
            for (final w in left)
              Opacity(
                  opacity: gone.contains(w.id) ? .25 : 1,
                  child: _bigButton(context, _face(w, size: 64), () => _tap(true, w), color: selL == w.id ? context.c.primaryC : null)),
          ])),
          Expanded(
              child: Column(children: [
            for (final w in right)
              Opacity(
                  opacity: gone.contains(w.id) ? .25 : 1,
                  child: _bigButton(context, Text(w.en, style: en(context, size: 19)), () => _tap(false, w),
                      color: selR == w.id ? context.c.primaryC : null)),
          ])),
        ]),
      ]);
}

/* 2) Memory cards: 6 pairs, picture ↔ word with audio */
class _Memory extends StatefulWidget {
  final GamePool p;
  final _GameScreenState g;
  const _Memory(this.p, this.g);
  @override
  State<_Memory> createState() => _MemoryState();
}

class _MemoryState extends State<_Memory> {
  late final List<(GameWord, bool)> cards; // (word, isPicture)
  final Set<int> up = {}, done = {}, seen = {};
  final List<int> open = [];
  int moves = 0, matched = 0;
  late final int pairs;

  @override
  void initState() {
    super.initState();
    final words = _pick(widget.p.words, 6, widget.g.s.rng);
    pairs = words.length;
    cards = [
      for (final w in words) ...[(w, true), (w, false)]
    ]..shuffle(widget.g.s.rng);
    widget.g.sayLater('اقلب بطاقتين: الصورة وكلمتها');
  }

  void _flip(int i) {
    if (up.contains(i) || done.contains(i) || open.length == 2) return;
    setState(() {
      up.add(i);
      open.add(i);
    });
    if (!cards[i].$2) widget.g.s.audio.play(_book(cards[i].$1.id), cards[i].$1.audio);
    if (open.length < 2) return;
    moves++;
    final a = open[0], b = open[1];
    if (cards[a].$1.id == cards[b].$1.id && cards[a].$2 != cards[b].$2) {
      widget.g.mark(cards[a].$1.id, true);
      setState(() {
        done.addAll([a, b]);
        open.clear();
      });
      matched++;
      widget.g.setProgress(matched, pairs);
      if (matched == pairs) widget.g.finish(max(10, 500 - moves * 10));
    } else {
      if (seen.contains(a) && seen.contains(b) && cards[a].$2 != cards[b].$2) widget.g.mark(cards[a].$1.id, false); // knowledge error only
      seen.addAll([a, b]);
      Future.delayed(Duration(milliseconds: context.reduceMotion ? 500 : 900), () {
        if (mounted) {
          setState(() {
            up.removeAll([a, b]);
            open.clear();
          });
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) => GridView.count(
        padding: const EdgeInsets.all(12),
        crossAxisCount: MediaQuery.of(context).size.width > 520 ? 4 : 3,
        children: [
          for (var i = 0; i < cards.length; i++)
            Semantics(
              button: true,
              label: up.contains(i) || done.contains(i) ? (cards[i].$2 ? cards[i].$1.ar : cards[i].$1.en) : 'بطاقة ${arNum(i + 1)}',
              child: _bigButton(
                context,
                up.contains(i) || done.contains(i)
                    ? (cards[i].$2 ? _face(cards[i].$1, size: 64) : Text(cards[i].$1.en, style: en(context, size: 18)))
                    : Text('?', style: TextStyle(fontSize: 28, color: Theme.of(context).colorScheme.onPrimary)),
                () => _flip(i),
                color: done.contains(i) ? context.c.successC : (up.contains(i) ? null : Theme.of(context).colorScheme.primary),
              ),
            ),
        ],
      );
}

/* 3) Spelling builder: audio first, letter tiles */
class _Spelling extends StatefulWidget {
  final GamePool p;
  final _GameScreenState g;
  const _Spelling(this.p, this.g);
  @override
  State<_Spelling> createState() => _SpellingState();
}

class _SpellingState extends State<_Spelling> {
  late final List<GameWord> list;
  int i = 0;
  late List<String> tiles;
  final List<int> built = [];
  bool locked = false, hint = false;

  @override
  void initState() {
    super.initState();
    list = _pick(widget.p.words.where((w) => RegExp(r'^[a-zA-Z]{3,9}$').hasMatch(w.en)).toList(), 6, widget.g.s.rng);
    _setup();
  }

  void _setup() {
    final target = list[i].en.toLowerCase();
    final extra = 'aeioustrnl'.split('').where((c) => !target.contains(c)).toList()..shuffle(widget.g.s.rng);
    tiles = [...target.split(''), ...extra.take(2)]..shuffle(widget.g.s.rng);
    built.clear();
    locked = hint = false;
    widget.g.sayLater(list[i].audio != null ? 'اسمع وركّب الكلمة' : 'ركّب الكلمة الإنجليزية');
    widget.g.setProgress(i, list.length);
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.g.s.audio.play(_book(list[i].id), list[i].audio));
  }

  void _tap(int k) {
    if (locked || built.contains(k)) return;
    setState(() => built.add(k));
    final target = list[i].en.toLowerCase();
    if (built.length == target.length) {
      final ok = built.map((x) => tiles[x]).join() == target;
      widget.g.mark(list[i].id, ok);
      widget.g.say(ok ? 'صح!' : 'الكلمة الصحيحة: ${list[i].en}', good: ok);
      widget.g.s.audio.play(_book(list[i].id), list[i].audio);
      setState(() => locked = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final w = list.isEmpty ? null : list[i];
    if (w == null) return const SizedBox.shrink();
    return ListView(padding: const EdgeInsets.all(16), children: [
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        HearButton(_book(w.id), w.audio, big: true),
        const SizedBox(width: 12),
        OutlinedButton(onPressed: hint ? null : () => setState(() => hint = true), child: Text(hint ? w.ar : 'تلميح: المعنى')),
      ]),
      const SizedBox(height: 16),
      Directionality(
        textDirection: TextDirection.ltr,
        child: Wrap(alignment: WrapAlignment.center, children: [
          for (var k = 0; k < w.en.length; k++)
            GestureDetector(
              onTap: locked || k >= built.length ? null : () => setState(() => built.removeRange(k, built.length)),
              child: Container(
                width: 46,
                height: 56,
                margin: const EdgeInsets.all(3),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    color: locked
                        ? (built.map((x) => tiles[x]).join() == w.en.toLowerCase() ? context.c.successC : context.c.rewardC)
                        : context.c.surface2,
                    borderRadius: BorderRadius.circular(10)),
                child: Text(k < built.length ? tiles[built[k]] : '', style: en(context, size: 24, weight: FontWeight.w700)),
              ),
            ),
        ]),
      ),
      const SizedBox(height: 16),
      Directionality(
        textDirection: TextDirection.ltr,
        child: Wrap(alignment: WrapAlignment.center, children: [
          for (var k = 0; k < tiles.length; k++)
            Opacity(
                opacity: built.contains(k) ? .3 : 1,
                child: SizedBox(width: 64, child: _bigButton(context, Text(tiles[k], style: en(context, size: 24)), () => _tap(k)))),
        ]),
      ),
      if (locked) ...[
        if (w.img != null) Center(child: _face(w, size: 100)),
        FilledButton(
          onPressed: () {
            if (i + 1 < list.length) {
              setState(() {
                i++;
                _setup();
              });
            } else {
              widget.g.finish(widget.g.correct * 100);
            }
          },
          child: Text(i + 1 < list.length ? 'التالي' : 'النتيجة'),
        ),
      ],
    ]);
  }
}

/* 4) Sentence train: tap the cars in order */
class _Train extends StatefulWidget {
  final GamePool p;
  final _GameScreenState g;
  const _Train(this.p, this.g);
  @override
  State<_Train> createState() => _TrainState();
}

class _TrainState extends State<_Train> {
  late final List<GameSentence> list = _pick(widget.p.sentences, 5, widget.g.s.rng);
  int i = 0;
  late List<int> bank;
  final List<int> chosen = [];
  bool locked = false;

  @override
  void initState() {
    super.initState();
    _setup();
  }

  void _setup() {
    bank = List.generate(list[i].w.length, (k) => k)..shuffle(widget.g.s.rng);
    chosen.clear();
    locked = false;
    widget.g.sayLater('رتّب العربات: ${list[i].tr}');
    widget.g.setProgress(i, list.length);
  }

  void _tap(int k) {
    if (locked) return;
    setState(() => chosen.contains(k) ? chosen.remove(k) : chosen.add(k));
    if (chosen.length == list[i].w.length) {
      final ok = norm(chosen.map((x) => list[i].w[x]).join(' ')) == norm(list[i].a);
      widget.g.mark(list[i].id, ok);
      widget.g.say(ok ? 'صح!' : 'الترتيب الصحيح: ${list[i].a}', good: ok);
      setState(() => locked = true);
    }
  }

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
        Container(
          constraints: const BoxConstraints(minHeight: 80),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: context.c.text2, width: 4))),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
              Container(
                  width: 52,
                  height: 44,
                  margin: const EdgeInsets.all(3),
                  decoration: BoxDecoration(color: Theme.of(context).colorScheme.primary, borderRadius: BorderRadius.circular(10))),
              for (final k in chosen)
                _bigButton(context, Text(list[i].w[k], style: en(context, size: 18)), () => _tap(k), color: locked ? context.c.successC : null),
            ]),
          ),
        ),
        const SizedBox(height: 16),
        Directionality(
          textDirection: TextDirection.ltr,
          child: Wrap(children: [
            for (final k in bank)
              if (!chosen.contains(k)) _bigButton(context, Text(list[i].w[k], style: en(context, size: 18)), () => _tap(k))
          ]),
        ),
        if (locked)
          FilledButton(
            onPressed: () {
              if (i + 1 < list.length) {
                setState(() {
                  i++;
                  _setup();
                });
              } else {
                widget.g.finish(widget.g.correct * 100);
              }
            },
            child: Text(i + 1 < list.length ? 'القطار التالي' : 'النتيجة'),
          ),
      ]);
}

/* 5) Listen and tap: audio → pick the picture */
class _Listen extends StatefulWidget {
  final GamePool p;
  final _GameScreenState g;
  const _Listen(this.p, this.g);
  @override
  State<_Listen> createState() => _ListenState();
}

class _ListenState extends State<_Listen> {
  late final List<GameWord> src, list;
  late final bool pics;
  int i = 0;
  late List<GameWord> opts;
  String? picked;

  @override
  void initState() {
    super.initState();
    final withAudio = widget.p.words.where((w) => w.audio != null).toList();
    final withPics = withAudio.where((w) => w.img != null).toList();
    pics = withPics.length >= 4;
    src = pics ? withPics : withAudio;
    list = _pick(src, 8, widget.g.s.rng);
    _setup();
  }

  void _setup() {
    final w = list[i];
    opts = [w, ..._pick(src.where((x) => x.id != w.id && x.en != w.en).toList(), 2, widget.g.s.rng)]..shuffle(widget.g.s.rng);
    picked = null;
    widget.g.sayLater(pics ? 'اسمع واضغط على الصورة' : 'اسمع واختر المعنى');
    widget.g.setProgress(i, list.length);
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.g.s.audio.play(_book(w.id), w.audio));
  }

  @override
  Widget build(BuildContext context) {
    final w = list[i];
    return ListView(padding: const EdgeInsets.all(16), children: [
      Center(child: HearButton(_book(w.id), w.audio, big: true)),
      const SizedBox(height: 16),
      Row(children: [
        for (final o in opts)
          Expanded(
            child: _bigButton(
              context,
              pics ? _face(o, size: 84) : Text(o.ar, textAlign: TextAlign.center),
              picked != null
                  ? null
                  : () {
                      final ok = o.id == w.id;
                      widget.g.mark(w.id, ok);
                      widget.g.say(ok ? 'صح!' : 'الكلمة: ${w.en}', good: ok);
                      setState(() => picked = o.id);
                    },
              color: picked == null ? null : (o.id == w.id ? context.c.successC : (picked == o.id ? context.c.rewardC : null)),
            ),
          ),
      ]),
      if (picked != null)
        FilledButton(
          onPressed: () {
            if (i + 1 < list.length) {
              setState(() {
                i++;
                _setup();
              });
            } else {
              widget.g.finish(widget.g.correct * 100);
            }
          },
          child: Text(i + 1 < list.length ? 'التالي' : 'النتيجة'),
        ),
    ]);
  }
}

/* 6) Fix the sentence: common learner errors (tap the wrong word / choose the right sentence) */
class _Fix extends StatefulWidget {
  final GamePool p;
  final _GameScreenState g;
  const _Fix(this.p, this.g);
  @override
  State<_Fix> createState() => _FixState();
}

class _FixState extends State<_Fix> {
  late final List<Fix> list = _pick(widget.p.fixes, 8, widget.g.s.rng);
  int i = 0;
  bool? ok;
  int? tapped;
  late List<(String, bool)> choose;

  @override
  void initState() {
    super.initState();
    _setup();
  }

  void _setup() {
    final f = list[i];
    ok = null;
    tapped = null;
    choose = [(f.right, true), (f.wrong, false)]..shuffle(widget.g.s.rng);
    widget.g.sayLater(f.kind == 'tap' ? 'اضغط على الكلمة الغلط' : 'أي جملة صحيحة؟');
    widget.g.setProgress(i, list.length);
  }

  void _answer(bool r) {
    widget.g.mark(list[i].id, r);
    widget.g.say(r ? 'صح! اكتشفت الخطأ' : 'الخطأ اتصحح تحت', good: r);
    setState(() => ok = r);
  }

  @override
  Widget build(BuildContext context) {
    final f = list[i];
    return ListView(padding: const EdgeInsets.all(16), children: [
      if (f.kind == 'tap')
        Directionality(
          textDirection: TextDirection.ltr,
          child: Wrap(children: [
            for (var k = 0; k < f.words.length; k++)
              _bigButton(
                context,
                Text(f.words[k] + (k == f.words.length - 1 ? f.end : ''), style: en(context, size: 19)),
                ok != null
                    ? null
                    : () {
                        tapped = k;
                        _answer(k == f.idx);
                      },
                color: ok == null ? null : (k == f.idx ? context.c.successC : (k == tapped ? context.c.rewardC : null)),
              ),
          ]),
        )
      else
        for (final c in choose)
          _bigButton(context, Text(c.$1, textDirection: TextDirection.ltr, style: en(context, size: 19)), ok != null ? null : () => _answer(c.$2),
              color: ok == null ? null : (c.$2 ? context.c.successC : null)),
      if (ok != null) ...[
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(f.right, textDirection: TextDirection.ltr, style: en(context, weight: FontWeight.w700).copyWith(color: context.c.success)),
              Text(f.rule),
            ]),
          ),
        ),
        FilledButton(
          onPressed: () {
            if (i + 1 < list.length) {
              setState(() {
                i++;
                _setup();
              });
            } else {
              widget.g.finish(widget.g.correct * 100);
            }
          },
          child: Text(i + 1 < list.length ? 'التالي' : 'النتيجة'),
        ),
      ],
    ]);
  }
}
