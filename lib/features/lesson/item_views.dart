import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:englishak_core/englishak_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../../core/services.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'exercise_views.dart';

typedef Json = Map<String, dynamic>;

/// Renders one item of any type (lesson.js render*). Calls [onSelect] with the current answer
/// (int option index, List<int> order indexes, String typed text) and [onMatchDone] for match items.
class ItemView extends StatelessWidget {
  final Json item;
  final String book;
  final bool locked;
  final int hintLevel;
  final ValueChanged<dynamic> onSelect;
  final ValueChanged<bool> onMatchDone;
  const ItemView(
      {super.key,
      required this.item,
      required this.book,
      required this.locked,
      required this.hintLevel,
      required this.onSelect,
      required this.onMatchDone});

  @override
  Widget build(BuildContext context) => switch (item['t']) {
        'flash' => _Flash(item, book),
        'read' => _Read(item, book),
        'learn' => _Learn(item, book),
        'dialogue' => _Dialogue(item, book),
        'order' => _Order(item, locked, hintLevel, onSelect),
        'type' => _Type(item, book, locked, hintLevel, onSelect),
        'tiles' => TileExercise(item, onSelect, locked: locked),
        'sort' => SortExercise(item, onSelect, locked: locked),
        'match' when item['activity'] == 'memory' =>
          MemoryExercise(item, book, onMatchDone, onSelect),
        'match' => _Match(item, book, onMatchDone, onSelect),
        _ => _Choice(item, book, locked, hintLevel, onSelect),
      };
}

Widget _kind(BuildContext c, String t) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(t,
        style: TextStyle(color: c.c.text2, fontWeight: FontWeight.w700)));

String? _audio(AppServices s, String book, Json it, String field, String text,
        String type) =>
    it[field] is String
        ? s.packs.audioPath(book, it[field] as String)
        : s.packs.audioPath(book, text, type: type);

/* ---------------- flash ---------------- */
class _Flash extends ConsumerStatefulWidget {
  final Json it;
  final String book;
  const _Flash(this.it, this.book);
  @override
  ConsumerState<_Flash> createState() => _FlashState();
}

class _FlashState extends ConsumerState<_Flash> {
  bool _revealed = true;

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(servicesProvider);
    final it = widget.it;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Row(children: [
        Expanded(child: ExerciseHeading('استكشف الكلمة')),
        SizedBox(width: 12),
        Icon(Icons.auto_stories_outlined),
      ]),
      Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            if (it['en'] == 'cousin')
              const KinshipTree()
            else if (it['en'] == 'bakery')
              ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.asset('assets/studio/town.png',
                      excludeFromSemantics: true))
            else if (const ['library', 'pharmacy'].contains(it['en']))
              PlaceSign(it['en'])
            else if (it['img'] != null)
              PackImage(widget.book, it['img'] as String?, size: 128),
            const SizedBox(height: 8),
            Text(it['en'].toString(),
                textDirection: TextDirection.ltr,
                style: en(context, size: 34, weight: FontWeight.w700)),
            HearButton(
                widget.book,
                _audio(
                    s, widget.book, it, 'audio', it['en'].toString(), 'word'),
                big: true),
            TextButton(
                onPressed: () => setState(() => _revealed = !_revealed),
                child: Text(_revealed ? 'أخفِ المعنى' : 'أظهر المعنى')),
            if (_revealed)
              Text(
                  it['en'] == 'cousin'
                      ? 'ابن العم أو الخال أو ابن العمة أو الخالة، أو ابنة أحدهم'
                      : it['ar'].toString(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 22)),
            if ((it['ex'] ?? '').toString().isNotEmpty) ...[
              const Divider(height: 24),
              Row(textDirection: TextDirection.ltr, children: [
                Expanded(
                    child: Text(it['ex'].toString(),
                        textDirection: TextDirection.ltr, style: en(context))),
                HearButton(
                    widget.book,
                    _audio(s, widget.book, it, 'audio_ex', it['ex'].toString(),
                        'sentence')),
              ]),
              if (_revealed && it['ex_ar'] != null)
                Text(it['ex_ar'].toString(),
                    style: TextStyle(color: context.c.text2)),
            ],
            const SizedBox(height: 8),
            const RecorderButton(),
          ]),
        ),
      ),
      TipCard(text: it['en'].toString()),
    ]);
  }
}

/* ---------------- read (story page) ---------------- */
class _Read extends ConsumerStatefulWidget {
  final Json it;
  final String book;
  const _Read(this.it, this.book);
  @override
  ConsumerState<_Read> createState() => _ReadState();
}

class _ReadState extends ConsumerState<_Read> {
  bool _ar = false;
  String? _gloss;
  @override
  Widget build(BuildContext context) {
    final s = ref.watch(servicesProvider);
    final it = widget.it;
    final gl = {
      for (final g in ((it['glossary'] as List?) ?? const []))
        (g as List)[0].toString().toLowerCase(): g[1].toString()
    };
    final paras = (it['text'] is List ? it['text'] as List : [it['text']])
        .map((e) => e.toString())
        .toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _kind(context, 'اقرأ'),
      if (it['title'] != null)
        Text(it['title'].toString(),
            textDirection: TextDirection.ltr,
            style: en(context, size: 20, weight: FontWeight.w700)),
      const SizedBox(height: 8),
      Center(
          child: PackImage(widget.book, it['img'] as String?,
              size: 180, wide: true)),
      const SizedBox(height: 8),
      for (final para in paras)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Wrap(children: [
              for (final w in para.split(' '))
                GestureDetector(
                  onTap: () {
                    final k =
                        w.toLowerCase().replaceAll(RegExp(r'[^a-z\-]'), '');
                    if (gl.containsKey(k)) {
                      setState(() => _gloss = '$k: ${gl[k]}');
                    }
                  },
                  child: Text('$w ',
                      style: en(context, size: 20).copyWith(
                          decoration: gl.containsKey(w
                                  .toLowerCase()
                                  .replaceAll(RegExp(r'[^a-z\-]'), ''))
                              ? TextDecoration.underline
                              : null)),
                ),
            ]),
          ),
        ),
      if (_gloss != null)
        Container(
            padding: const EdgeInsets.all(10),
            color: context.c.rewardC,
            child: Text(_gloss!)),
      Wrap(spacing: 8, children: [
        if (it['audio'] != null)
          OutlinedButton.icon(
              onPressed: () => s.audio.play(widget.book, it['audio'] as String),
              icon: const Icon(Icons.volume_up_rounded),
              label: const Text('استمع للقصة')),
        OutlinedButton(
            onPressed: () => setState(() => _ar = !_ar),
            child: const Text('إظهار / إخفاء الترجمة')),
      ]),
      if (_ar)
        for (final t in (it['ar'] is List ? it['ar'] as List : [it['ar']]))
          Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(t.toString())),
      const SizedBox(height: 6),
      Text('اضغط على الكلمات المسطّرة لترى معناها.',
          style: TextStyle(color: context.c.text2, fontSize: 15)),
    ]);
  }
}

/* ---------------- learn (grammar rule) ---------------- */
class _Learn extends ConsumerWidget {
  final Json it;
  final String book;
  const _Learn(this.it, this.book);
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(servicesProvider);
    final ex = ((it['examples'] as List?) ?? const []).cast<List>();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _kind(context, 'قاعدة'),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text((it['title'] ?? '').toString(),
                style: Theme.of(context).textTheme.titleLarge),
            for (final r
                in (it['rule'] is List ? it['rule'] as List : [it['rule']]))
              if (r != null)
                Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(r.toString())),
            const SizedBox(height: 8),
            for (final e in ex)
              Row(children: [
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(e[0].toString(),
                            textDirection: TextDirection.ltr,
                            style: en(context)),
                        if (e.length > 1)
                          Text(e[1].toString(),
                              style: TextStyle(
                                  color: context.c.text2, fontSize: 15)),
                      ]),
                ),
                HearButton(book,
                    s.packs.audioPath(book, e[0].toString(), type: 'sentence')),
              ]),
          ]),
        ),
      ),
      TipCard(text: ex.map((e) => e[0].toString()).join(' '), grammar: true),
    ]);
  }
}

/* ---------------- dialogue ---------------- */
class _Dialogue extends ConsumerStatefulWidget {
  final Json it;
  final String book;
  const _Dialogue(this.it, this.book);
  @override
  ConsumerState<_Dialogue> createState() => _DialogueState();
}

class _DialogueState extends ConsumerState<_Dialogue> {
  bool _ar = false;
  int _playing = -1;
  @override
  Widget build(BuildContext context) {
    final s = ref.watch(servicesProvider);
    final lines = ((widget.it['lines'] as List?) ?? const []).cast<Json>();
    final who = <String>[];
    for (final l in lines) {
      if (!who.contains(l['who'])) who.add(l['who'].toString());
    }
    String? path(Json l) => l['audio'] is String
        ? s.packs.audioPath(widget.book, l['audio'] as String)
        : s.packs.audioPath(widget.book, l['en'].toString(), type: 'sentence');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _kind(context, 'حوار'),
      if (widget.it['title'] != null)
        Text(widget.it['title'].toString(),
            textDirection: TextDirection.ltr,
            style: en(context, size: 20, weight: FontWeight.w700)),
      Center(
          child: PackImage(widget.book, widget.it['img'] as String?,
              size: 160, wide: true)),
      for (var i = 0; i < lines.length; i++)
        Align(
          alignment: who.indexOf(lines[i]['who'].toString()) == 0
              ? Alignment.centerRight
              : Alignment.centerLeft,
          child: Semantics(
            button: true,
            label: '${lines[i]['who']}: ${lines[i]['en']}',
            child: GestureDetector(
              onTap: () => s.audio.play(widget.book, path(lines[i])),
              child: Container(
                margin: const EdgeInsets.symmetric(vertical: 4),
                padding: const EdgeInsets.all(12),
                constraints: const BoxConstraints(maxWidth: 320, minHeight: 56),
                decoration: BoxDecoration(
                  color: _playing == i
                      ? context.c.rewardC
                      : (who.indexOf(lines[i]['who'].toString()) == 0
                          ? context.c.primaryC
                          : context.c.surface2),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(lines[i]['who'].toString(),
                          style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontFamily: 'Andika')),
                      Text(lines[i]['en'].toString(),
                          textDirection: TextDirection.ltr, style: en(context)),
                      if (_ar && lines[i]['ar'] != null)
                        Text(lines[i]['ar'].toString(),
                            style: TextStyle(color: context.c.text2)),
                    ]),
              ),
            ),
          ),
        ),
      Wrap(spacing: 8, children: [
        OutlinedButton.icon(
          onPressed: () => s.audio.playSequence(
              widget.book, [for (final l in lines) path(l)], onLine: (i) {
            if (mounted) setState(() => _playing = i);
          }),
          icon: const Icon(Icons.play_arrow_rounded),
          label: const Text('استمع للحوار كاملاً'),
        ),
        OutlinedButton(
            onPressed: () => setState(() => _ar = !_ar),
            child: const Text('إظهار / إخفاء الترجمة')),
      ]),
    ]);
  }
}

/* ---------------- choice / fill ---------------- */
class _Choice extends ConsumerStatefulWidget {
  final Json it;
  final String book;
  final bool locked;
  final int hint;
  final ValueChanged<dynamic> onSelect;
  const _Choice(this.it, this.book, this.locked, this.hint, this.onSelect);
  @override
  ConsumerState<_Choice> createState() => _ChoiceState();
}

class _ChoiceState extends ConsumerState<_Choice> {
  late int? _sel = widget.it['_selection'] as int?;
  @override
  Widget build(BuildContext context) {
    final s = ref.watch(servicesProvider);
    final it = widget.it;
    final options = (it['o'] as List).cast<String>();
    final answer = it['a'] as int;
    final hidden = widget.hint > 0 && options.length > 2
        ? options.indexWhere((text) => text != options[answer])
        : -1;
    final path = it['say'] == null
        ? null
        : _audio(s, widget.book, it, 'audio', it['say'].toString(), 'say');
    final visuals = it['visuals'] as Map?;
    Widget option(int i) {
      if (i == hidden && (it['_errors'] ?? 0) >= 2) {
        return const SizedBox.shrink();
      }
      final text = options[i];
      final visual = visuals?[text] as List?;
      final arabic = RegExp('[؀-ۿ]').hasMatch(text);
      return Opacity(
        opacity: i == hidden ? .35 : 1,
        child: ExerciseTile(
          selected: _sel == i,
          correct:
              widget.locked && i == answer && widget.it['_retryNow'] != true,
          incorrect: widget.locked && _sel == i && i != answer,
          semanticsLabel: visual?[1] as String?,
          onTap: widget.locked || i == hidden
              ? null
              : () {
                  setState(() => _sel = i);
                  widget.onSelect(i);
                },
          child: visual == null
              ? Row(
                  textDirection: arabic ? TextDirection.rtl : TextDirection.ltr,
                  children: [
                      Expanded(
                          child: Text(text,
                              textDirection: arabic
                                  ? TextDirection.rtl
                                  : TextDirection.ltr,
                              style: arabic
                                  ? const TextStyle(fontSize: 19)
                                  : en(context, size: 19))),
                      if (_sel == i) ...[
                        const SizedBox(width: 6),
                        Icon(
                            widget.locked && i != answer
                                ? Icons.cancel_outlined
                                : widget.locked
                                    ? Icons.check_circle_outline
                                    : Icons.radio_button_checked,
                            color: widget.locked
                                ? (i != answer
                                    ? context.c.onErrorC
                                    : context.c.onSuccessC)
                                : Theme.of(context).colorScheme.primary),
                      ]
                    ])
              : Center(
                  child: (visual[0] as String).startsWith('studio:')
                      ? Image.asset(
                          'assets/studio/${(visual[0] as String).substring(7)}.webp',
                          width: 80,
                          height: 80,
                          excludeFromSemantics: true)
                      : PackImage(widget.book, visual[0] as String, size: 80)),
        ),
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ExerciseHeading(studioLabels[it['activity']] ??
          (it['t'] == 'fill'
              ? 'أكمل الجملة'
              : (it['q'] != null ? 'اختر الإجابة الصحيحة' : 'استمع واختر'))),
      if (it['img'] != null)
        Center(child: PackImage(widget.book, it['img'] as String?, size: 120)),
      if (it['speaker'] case final String speaker)
        Text('$speaker يقول:',
            style: TextStyle(
                color: Theme.of(context).colorScheme.primary,
                fontWeight: FontWeight.w700)),
      if (it['q'] != null)
        Container(
          padding: it['speaker'] == null ? null : const EdgeInsets.all(13),
          decoration: it['speaker'] == null
              ? null
              : BoxDecoration(
                  color: studioSoft(context),
                  borderRadius: BorderRadius.circular(19)),
          child: Text(it['q'].toString(),
              textDirection: TextDirection.ltr,
              style: en(context, size: 24, weight: FontWeight.w700)),
        ),
      if (path != null)
        it['activity'] == 'listen' || it['q'] == null
            ? ListeningClip(widget.book, path)
            : Align(
                alignment: AlignmentDirectional.centerStart,
                child: HearButton(widget.book, path)),
      const SizedBox(height: 12),
      if (visuals != null)
        Row(children: [
          for (var i = 0; i < options.length; i++)
            Expanded(
                child:
                    Padding(padding: const EdgeInsets.all(4), child: option(i)))
        ])
      else
        for (var i = 0; i < options.length; i++)
          Padding(padding: const EdgeInsets.only(bottom: 10), child: option(i)),
    ]);
  }
}

/* ---------------- order ---------------- */
class _Order extends StatefulWidget {
  final Json it;
  final bool locked;
  final int hint;
  final ValueChanged<dynamic> onSelect;
  const _Order(this.it, this.locked, this.hint, this.onSelect);
  @override
  State<_Order> createState() => _OrderState();
}

class _OrderState extends State<_Order> {
  late final List<String> w =
      (widget.it['w'] as List).map((e) => e.toString()).toList();
  late final List<int> bank;
  late final List<int> chosen =
      List<int>.of(widget.it['_selection'] ?? <int>[]);

  @override
  void initState() {
    super.initState();
    bank = List.generate(w.length, (i) => i);
    var guard = 0;
    do {
      bank.shuffle();
      guard++;
    } while (bank.length > 1 &&
        guard < 10 &&
        List.generate(bank.length, (i) => bank[i] == i).every((x) => x));
  }

  @override
  void didUpdateWidget(covariant _Order old) {
    super.didUpdateWidget(old);
    if (widget.hint > 0 && old.hint == 0 && chosen.isEmpty) {
      final first = norm(widget.it['a'].toString().split(' ').first);
      final idx = List.generate(w.length, (i) => i)
          .firstWhere((i) => norm(w[i]) == first, orElse: () => -1);
      if (idx >= 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && chosen.isEmpty) _tap(idx);
        });
      }
    }
  }

  void _tap(int i) {
    if (widget.locked) return;
    setState(() => chosen.contains(i) ? chosen.remove(i) : chosen.add(i));
    widget.onSelect(List<int>.of(chosen));
  }

  Widget _chip(int i, {bool ghost = false}) => Padding(
        padding: const EdgeInsets.all(4),
        child: ActionChip(
          label: Text(w[i], style: en(context, size: 19)),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          onPressed: ghost ? null : () => _tap(i),
        ),
      );

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _kind(context, 'رتّب الكلمات لتكوين جملة صحيحة'),
        if (widget.it['tr'] != null)
          Text(widget.it['tr'].toString(),
              style: const TextStyle(fontSize: 20)),
        const SizedBox(height: 10),
        Container(
          constraints: const BoxConstraints(minHeight: 72),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
              border: Border(
                  bottom: BorderSide(color: context.c.border, width: 2))),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: chosen.isEmpty
                ? Text('اضغط على الكلمات بالترتيب الصحيح',
                    textDirection: TextDirection.rtl,
                    style: TextStyle(color: context.c.text2))
                : Wrap(children: [for (final i in chosen) _chip(i)]),
          ),
        ),
        const SizedBox(height: 12),
        Directionality(
            textDirection: TextDirection.ltr,
            child: Wrap(children: [
              for (final i in bank)
                chosen.contains(i)
                    ? Opacity(opacity: .25, child: _chip(i, ghost: true))
                    : _chip(i)
            ])),
      ]);
}

/* ---------------- type ---------------- */
class _Type extends ConsumerWidget {
  final Json it;
  final String book;
  final bool locked;
  final int hint;
  final ValueChanged<dynamic> onSelect;
  const _Type(this.it, this.book, this.locked, this.hint, this.onSelect);
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = it['a'].toString();
    final path = it['activity'] == 'dictation'
        ? _audio(ref.read(servicesProvider), book, it, 'audio',
            it['say'].toString(), 'say')
        : null;
    final n = (a.length / 3).ceil().clamp(1, a.length);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ExerciseHeading(studioLabels[it['activity']] ?? 'اكتب الإجابة'),
      if (path != null) ListeningClip(book, path),
      if (it['img'] != null)
        Center(child: PackImage(book, it['img'] as String?, size: 120)),
      Text((it['tr'] ?? '').toString(), style: const TextStyle(fontSize: 20)),
      const SizedBox(height: 12),
      TextFormField(
        initialValue: it['_selection'],
        enabled: !locked,
        textDirection: TextDirection.ltr,
        autocorrect: false,
        enableSuggestions: false,
        textCapitalization: TextCapitalization.none,
        style: en(context, size: 22),
        decoration: InputDecoration(
            border: const OutlineInputBorder(),
            labelText: 'الإجابة بالإنجليزي',
            hintText: hint > 0 ? '${a.substring(0, n)}…' : null),
        onChanged: onSelect,
      ),
    ]);
  }
}

/* ---------------- match ---------------- */
class _Match extends ConsumerStatefulWidget {
  final Json it;
  final String book;
  final ValueChanged<bool> onDone;
  final ValueChanged<dynamic> save;
  const _Match(this.it, this.book, this.onDone, this.save);
  @override
  ConsumerState<_Match> createState() => _MatchState();
}

class _MatchState extends ConsumerState<_Match> {
  late final List<List<String>> pairs = ((widget.it['pairs'] as List)
      .map((p) => (p as List).map((e) => e.toString()).toList())).toList();
  late final List<int> left = List.generate(pairs.length, (i) => i)..shuffle();
  late final List<int> right = List.generate(pairs.length, (i) => i)..shuffle();
  final Set<int> done = {};
  int? selL, selR;
  int miss = 0;
  bool _pending = false;
  String _pairStatus = '';

  @override
  void initState() {
    super.initState();
    final state = widget.it['_selection'] as Map?;
    if (state == null) return;
    left.setAll(0, (state['left'] as List).cast<int>());
    right.setAll(0, (state['right'] as List).cast<int>());
    done.addAll((state['done'] as List).cast<int>());
    selL = state['selL'];
    selR = state['selR'];
    miss = state['miss'];
  }

  void _save() => widget.save({
        'left': left,
        'right': right,
        'done': done.toList(),
        'miss': miss,
        'selL': _pending ? null : selL,
        'selR': _pending ? null : selR
      });
  void _pick(bool isLeft, int id) {
    if (_pending) return;
    setState(() => isLeft ? selL = id : selR = id);
    if (isLeft) {
      ref.read(servicesProvider).audio.play(
          widget.book,
          ref
              .read(servicesProvider)
              .packs
              .audioPath(widget.book, pairs[id][0]));
    }
    if (selL == null || selR == null) {
      _save();
      return;
    }
    if (selL == selR) {
      setState(() {
        _pairStatus = 'صحيح، الزوج متطابق.';
        done.add(selL!);
        selL = selR = null;
      });
      _save();
      if (done.length == pairs.length) widget.onDone(miss == 0);
    } else {
      setState(() {
        miss++;
        _pending = true;
        _pairStatus = 'الكلمتان مختلفتان. جرّب كلمة أخرى.';
      });
      _save();
      Future.delayed(const Duration(milliseconds: 400), () {
        if (mounted) {
          setState(() {
            _pending = false;
            selL = selR = null;
          });
        }
      });
    }
  }

  Widget _btn(String text, bool on, bool gone, VoidCallback tap,
          {bool ltr = false}) =>
      Padding(
        padding: const EdgeInsets.all(4),
        child: ExerciseTile(
          selected: on,
          correct: gone,
          onTap: gone || _pending ? null : tap,
          child: Center(
              child: Text(text,
                  textAlign: TextAlign.center,
                  textDirection: ltr ? TextDirection.ltr : TextDirection.rtl,
                  style: ltr
                      ? en(context, size: 18)
                      : const TextStyle(fontSize: 18))),
        ),
      );

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const ExerciseHeading('صِل كل زوج'),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
              child: Column(children: [
            for (final i in left)
              _btn(pairs[i][0], selL == i, done.contains(i),
                  () => _pick(true, i),
                  ltr: true)
          ])),
          Expanded(
              child: Column(children: [
            for (final i in right)
              _btn(pairs[i][1], selR == i, done.contains(i),
                  () => _pick(false, i))
          ])),
        ]),
        if (_pairStatus.isNotEmpty)
          Semantics(liveRegion: true, child: Text(_pairStatus)),
      ]);
}

/* ---------------- pronunciation tips (draft) ---------------- */
final _tipsProvider = FutureProvider<Json>((ref) async {
  final b = await ref.read(servicesProvider).packs.readCommon('tips.json');
  return b == null ? const {} : jsonDecode(utf8.decode(b)) as Json;
});

class TipCard extends ConsumerStatefulWidget {
  final String text;
  final bool grammar;
  const TipCard({super.key, required this.text, this.grammar = false});
  @override
  ConsumerState<TipCard> createState() => _TipCardState();
}

class _TipCardState extends ConsumerState<TipCard> {
  Json? _tip;
  bool _picked = false;

  Future<void> _pick(Json data) async {
    _picked = true;
    final db = ref.read(servicesProvider).db;
    for (final t in ((data['tips'] as List?) ?? const []).cast<Json>()) {
      if (t['approved'] != true) {
        continue; // only teacher-approved tips are ever shown
      }
      if ((t['kind'] == 'grammar') != widget.grammar) continue;
      final seen = int.tryParse(await db.get('tip:${t['id']}') ?? '0') ?? 0;
      if (seen >= 3) continue;
      RegExp re;
      try {
        re = RegExp(t['match'].toString(), caseSensitive: false);
      } catch (_) {
        continue;
      }
      if (!re.hasMatch(widget.text)) continue;
      await db.set('tip:${t['id']}', '${seen + 1}');
      if (mounted) setState(() => _tip = t);
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(_tipsProvider).valueOrNull;
    if (data != null && !_picked) _pick(data);
    final t = _tip;
    if (t == null) return const SizedBox.shrink();
    return Card(
      color: context.c.rewardC,
      margin: const EdgeInsets.only(top: 12),
      child: ExpansionTile(
        title: Text(
            '${widget.grammar ? 'نصيحة' : 'نصيحة النطق'}: ${t['title_ar']}',
            style: const TextStyle(fontWeight: FontWeight.w700)),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t['tip_ar'].toString()),
          for (final p in ((t['pairs'] as List?) ?? const []).cast<List>())
            Text('${p[0]}  ·  ${p[1]}',
                textDirection: TextDirection.ltr, style: en(context, size: 16)),
        ],
      ),
    );
  }
}

/* ---------------- listen to yourself (local only) ---------------- */
class RecorderButton extends StatefulWidget {
  final Future<bool> Function()? permission;
  const RecorderButton({super.key, this.permission});
  @override
  State<RecorderButton> createState() => _RecorderButtonState();
}

class _RecorderButtonState extends State<RecorderButton> {
  AudioRecorder? _rec;
  String? _path;
  Future<void>? _operation;
  Timer? _limit;
  bool _recording = false, _denied = false;

  @override
  void dispose() {
    _limit?.cancel();
    unawaited(_releaseRecording());
    super.dispose();
  }

  Future<void> _releaseRecording() async {
    await _operation;
    try {
      await _rec?.dispose();
    } finally {
      final path = _path;
      if (path != null) await File(path).delete().catchError((_) => File(path));
    }
  }

  void _toggle() {
    if (_operation != null) return;
    setState(() {
      _operation = _recordOrStop().whenComplete(() {
        if (mounted) setState(() => _operation = null);
      });
    });
  }

  Future<void> _recordOrStop() async {
    try {
      if (!_recording &&
          widget.permission != null &&
          !await widget.permission!()) {
        if (mounted) setState(() => _denied = true);
        return;
      }
      final recorder = _rec ??= AudioRecorder();
      if (_recording) {
        _limit?.cancel();
        await recorder.stop();
        if (mounted) setState(() => _recording = false);
        return;
      }
      if (!await recorder.hasPermission()) {
        if (mounted) setState(() => _denied = true);
        return;
      }
      final dir = await getTemporaryDirectory();
      if (!mounted) return;
      _path ??= '${dir.path}/self-${DateTime.now().microsecondsSinceEpoch}.m4a';
      final clip = File(_path!);
      if (await clip.exists()) await clip.delete();
      if (!mounted) return;
      await recorder.start(
          const RecordConfig(
              encoder: AudioEncoder.aacLc, numChannels: 1, bitRate: 32000),
          path: _path!);
      if (!mounted) return;
      setState(() => _recording = true);
      _limit = Timer(const Duration(seconds: 4), _toggle);
    } catch (_) {
      if (mounted) {
        setState(() {
          _denied = true;
          _recording = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_denied) {
      return Text('تعذّر استخدام الميكروفون. يمكنك المتابعة دونه.',
          style: TextStyle(color: context.c.text2, fontSize: 15));
    }
    return Consumer(builder: (context, ref, _) {
      return Column(children: [
        Wrap(spacing: 8, alignment: WrapAlignment.center, children: [
          OutlinedButton.icon(
              onPressed: _operation == null ? _toggle : null,
              icon: Icon(_recording ? Icons.stop_rounded : Icons.mic_rounded),
              label: Text(_recording
                  ? 'إيقاف'
                  : (_path == null ? 'سجّل صوتك' : 'سجّل مرة ثانية'))),
          if (_path != null && !_recording && _operation == null)
            IconButton(
                tooltip: 'حذف التسجيل',
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  final file = File(_path!);
                  await ref.read(servicesProvider).audio.stop();
                  if (await file.exists()) await file.delete();
                  if (mounted) setState(() => _path = null);
                }),
          if (_path != null && !_recording && _operation == null)
            OutlinedButton.icon(
                onPressed: () =>
                    ref.read(servicesProvider).audio.playFile(_path!),
                icon: const Icon(Icons.hearing_rounded),
                label: const Text('استمع لنفسك')),
        ]),
        Text('التسجيل يبقى في جهازك فقط',
            style: TextStyle(color: context.c.text2, fontSize: 15)),
      ]);
    });
  }
}

class PlaceSign extends StatelessWidget {
  final String word;
  const PlaceSign(this.word, {super.key});
  @override
  Widget build(BuildContext context) {
    final symbol = switch (word) {
      'library' => Icons.menu_book_rounded,
      'pharmacy' => Icons.local_pharmacy_rounded,
      _ => Icons.bakery_dining_rounded
    };
    return ExcludeSemantics(
        child: Container(
            decoration: BoxDecoration(
                color: context.c.primaryC,
                borderRadius: BorderRadius.circular(20)),
            padding: const EdgeInsets.fromLTRB(30, 14, 30, 10),
            child: Column(children: [
              Row(mainAxisSize: MainAxisSize.min, children: [
                for (var i = 0; i < 7; i++)
                  Container(
                      width: 17,
                      height: 22,
                      decoration: BoxDecoration(
                          color: i.isEven
                              ? const Color(0xfffa795e)
                              : const Color(0xffffd370),
                          borderRadius: const BorderRadius.vertical(
                              bottom: Radius.circular(9))))
              ]),
              Container(
                  width: 108,
                  height: 72,
                  decoration: const BoxDecoration(
                      color: Color(0xfffff6e1),
                      border: Border(
                          bottom:
                              BorderSide(width: 5, color: Color(0xff263959)))),
                  child:
                      Icon(symbol, size: 54, color: const Color(0xff24395b))),
            ])));
  }
}

class KinshipTree extends StatelessWidget {
  const KinshipTree({super.key});
  @override
  Widget build(BuildContext context) {
    Widget branch(String parent, String child) => Expanded(
            child: Column(children: [
          Text(parent),
          const Icon(Icons.arrow_downward_rounded),
          Icon(Icons.face_rounded,
              size: 36, color: Theme.of(context).colorScheme.primary),
          Text(child)
        ]));
    return Container(
        decoration: BoxDecoration(
            color: context.c.primaryC, borderRadius: BorderRadius.circular(16)),
        padding: const EdgeInsets.all(12),
        child: Column(children: [
          const Text('جدّي وجدّتي'),
          const SizedBox(height: 6),
          const FractionallySizedBox(
              widthFactor: .5, child: Divider(height: 2, thickness: 2)),
          Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [branch('أبي', 'أنا'), branch('عمّي', 'ابن عمّي')])
        ]));
  }
}
