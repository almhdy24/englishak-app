import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services.dart';
import '../../core/feedback.dart';
import '../../core/theme.dart';

const studioLabels = {
  'pictures': 'اختر الصورة المطابقة',
  'identify': 'سمِّ ما تراه',
  'listen': 'استمع واختر الكلمة',
  'memory': 'ذاكرة الكلمات',
  'classify': 'صنّف العبارات',
  'spell': 'كوّن الكلمة من الحروف',
  'missing': 'اختر الحرف الناقص',
  'correct': 'صحّح الجملة',
  'conversation': 'ردّ في المحادثة',
  'dictation': 'إملاء',
};

Color studioInk(BuildContext context) =>
    Theme.of(context).colorScheme.onSurface;
Color studioSoft(BuildContext context) =>
    Theme.of(context).colorScheme.primaryContainer;

ThemeData studioTheme(ThemeData base) => base;

class ExerciseHeading extends StatelessWidget {
  final String text;
  const ExerciseHeading(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Semantics(
            header: true,
            child: Text(text,
                style: TextStyle(
                    fontSize: 24,
                    height: 1.35,
                    fontWeight: FontWeight.w700,
                    color: studioInk(context)))),
      );
}

class ExerciseTile extends ConsumerWidget {
  final Widget child;
  final VoidCallback? onTap;
  final bool selected, correct, incorrect;
  final String? semanticsLabel;
  const ExerciseTile(
      {super.key,
      required this.child,
      this.onTap,
      this.selected = false,
      this.correct = false,
      this.incorrect = false,
      this.semanticsLabel});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final action = onTap == null
        ? null
        : () {
            ref.read(feedbackProvider).play(Cue.tap);
            onTap!();
          };
    final scheme = Theme.of(context).colorScheme;
    final bg = incorrect
        ? context.c.errorC
        : correct
            ? context.c.successC
            : selected
                ? scheme.primaryContainer
                : scheme.surface;
    return Semantics(
      label: semanticsLabel,
      selected: selected,
      excludeSemantics: semanticsLabel != null,
      button: true,
      enabled: onTap != null,
      onTap: semanticsLabel == null ? null : action,
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: selected && !incorrect && !correct
              ? BorderSide(color: scheme.primary, width: 2)
              : BorderSide.none,
        ),
        elevation: onTap == null ? 0 : 2,
        shadowColor: scheme.outlineVariant,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          excludeFromSemantics: semanticsLabel != null,
          onTap: action,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 44, minHeight: 48),
            child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                child: child),
          ),
        ),
      ),
    );
  }
}

class TileExercise extends StatefulWidget {
  final Map<String, dynamic> item;
  final ValueChanged<List<int>> onChange;
  final bool locked;
  const TileExercise(this.item, this.onChange,
      {super.key, required this.locked});

  @override
  State<TileExercise> createState() => _TileExerciseState();
}

class _TileExerciseState extends State<TileExercise> {
  late final _selected = List<int>.of(widget.item['_selection'] ?? <int>[]);

  void _change(VoidCallback edit) {
    setState(edit);
    widget.onChange(List.of(_selected));
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final bank = (item['w'] as List).cast<String>();
    final slots = (item['a'] as String).runes.length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ExerciseHeading(studioLabels[item['activity']]!),
      Text(item['q'] as String, style: Theme.of(context).textTheme.titleLarge),
      if (item['pattern'] is String)
        Text(item['pattern'] as String,
            textDirection: TextDirection.ltr,
            textAlign: TextAlign.center,
            style: en(context, size: 38, weight: FontWeight.w700)),
      const SizedBox(height: 14),
      Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
            color: studioSoft(context),
            borderRadius: BorderRadius.circular(18)),
        child: Wrap(
            textDirection: TextDirection.ltr,
            alignment: WrapAlignment.center,
            spacing: 7,
            runSpacing: 7,
            children: [
              for (var i = 0; i < slots; i++)
                if (i < _selected.length)
                  ExerciseTile(
                    selected: true,
                    semanticsLabel: 'أرجع الحرف ${bank[_selected[i]]}',
                    onTap: widget.locked
                        ? null
                        : () => _change(() => _selected.removeAt(i)),
                    child:
                        Text(bank[_selected[i]], style: en(context, size: 24)),
                  )
                else
                  ExcludeSemantics(
                      child: Container(
                    width: 44,
                    height: 48,
                    decoration: BoxDecoration(
                        border: Border(
                            bottom: BorderSide(
                                color: Theme.of(context).colorScheme.primary,
                                width: 2))),
                  )),
            ]),
      ),
      const SizedBox(height: 16),
      Wrap(
          textDirection: TextDirection.ltr,
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var i = 0; i < bank.length; i++)
              Opacity(
                opacity: _selected.contains(i) ? .38 : 1,
                child: ExerciseTile(
                  onTap: widget.locked ||
                          _selected.length == slots ||
                          _selected.contains(i)
                      ? null
                      : () => _change(() => _selected.add(i)),
                  child: Text(bank[i], style: en(context, size: 24)),
                ),
              ),
          ]),
    ]);
  }
}

class SortExercise extends StatefulWidget {
  final Map<String, dynamic> item;
  final ValueChanged<List<int?>> onChange;
  final bool locked;
  const SortExercise(this.item, this.onChange,
      {super.key, required this.locked});

  @override
  State<SortExercise> createState() => _SortExerciseState();
}

class _SortExerciseState extends State<SortExercise> {
  late final _answers = (widget.item['_selection'] as List?)?.cast<int?>() ??
      List<int?>.filled((widget.item['o'] as List).length, null);
  int? _selected;

  void _assign(int row, int? group) {
    setState(() {
      _answers[row] = group;
      _selected = null;
    });
    widget.onChange(List.of(_answers));
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final words = (item['o'] as List).cast<String>();
    final groups = (item['groups'] as List).cast<String>();
    Widget word(int row) => Text(words[row],
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
        style: en(context, size: 16));
    Widget bankTile(int row) {
      final tile = ExerciseTile(
        selected: _selected == row,
        onTap: widget.locked
            ? null
            : () => setState(() => _selected = _selected == row ? null : row),
        child: word(row),
      );
      if (widget.locked) return tile;
      return LongPressDraggable<int>(
        data: row,
        feedback: Material(
          color: studioSoft(context),
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
              width: 147,
              child:
                  Padding(padding: const EdgeInsets.all(10), child: word(row))),
        ),
        child: tile,
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ExerciseHeading(studioLabels[item['activity']]!),
      Text(item['q'] as String),
      const SizedBox(height: 6),
      const Text('اسحب العبارة للمجموعة، أو اضغط العبارة وبعدها المجموعة.'),
      const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (var i = 0; i < words.length; i++)
          if (_answers[i] == null) bankTile(i),
      ]),
      const SizedBox(height: 16),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (var group = 0; group < groups.length; group++)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: DragTarget<int>(
                onWillAcceptWithDetails: (_) => !widget.locked,
                onAcceptWithDetails: (detail) => _assign(detail.data, group),
                builder: (context, hover, _) => Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: hover.isNotEmpty
                        ? Theme.of(context).colorScheme.outlineVariant
                        : group.isEven
                            ? studioSoft(context)
                            : context.c.successC,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ExerciseTile(
                          onTap: _selected == null || widget.locked
                              ? null
                              : () => _assign(_selected!, group),
                          child: Text(groups[group],
                              textAlign: TextAlign.center,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700)),
                        ),
                        for (var row = 0; row < words.length; row++)
                          if (_answers[row] == group)
                            Padding(
                              padding: const EdgeInsets.only(top: 7),
                              child: ExerciseTile(
                                semanticsLabel: 'أرجع ${words[row]} للخيارات',
                                onTap: widget.locked
                                    ? null
                                    : () => _assign(row, null),
                                child: word(row),
                              ),
                            ),
                      ]),
                ),
              ),
            ),
          ),
      ]),
    ]);
  }
}

class MemoryExercise extends ConsumerStatefulWidget {
  final Map<String, dynamic> item;
  final String book;
  final ValueChanged<bool> onDone;
  final ValueChanged<dynamic> save;
  const MemoryExercise(this.item, this.book, this.onDone, this.save,
      {super.key});

  @override
  ConsumerState<MemoryExercise> createState() => _MemoryExerciseState();
}

class _MemoryExerciseState extends ConsumerState<MemoryExercise> {
  late final List<({int pair, String text, bool english})> _cards;
  final Set<int> _cleared = {};
  int? _first, _second;
  int _mistakes = 0;
  bool _preview = true;
  Timer? _hide;
  String _message = '';

  @override
  void initState() {
    super.initState();
    final pairs = widget.item['pairs'] as List;
    _cards = [
      for (var i = 0; i < pairs.length; i++) ...[
        (pair: i, text: pairs[i][0] as String, english: true),
        (pair: i, text: pairs[i][1] as String, english: false),
      ],
    ];
    final previous = widget.item['_selection'] as Map?;
    if (previous == null) {
      _cards.shuffle(ref.read(servicesProvider).rng);
    } else {
      final original = List.of(_cards);
      _cards
          .setAll(0, [for (final index in previous['order']) original[index]]);
      _cleared.addAll((previous['cleared'] as List).cast<int>());
      _mistakes = previous['mistakes'];
      _first = previous['first'];
      _preview = false;
    }
  }

  void _save() {
    widget.save({
      'order': [
        for (final card in _cards) card.pair * 2 + (card.english ? 0 : 1)
      ],
      'first': _second == null ? _first : null,
      'cleared': _cleared.toList(),
      'mistakes': _mistakes,
    });
  }

  @override
  void dispose() {
    _hide?.cancel();
    super.dispose();
  }

  void _flip(int index) {
    if (_preview ||
        _first == index ||
        _second != null ||
        _cleared.contains(index)) {
      return;
    }
    final card = _cards[index];
    final services = ref.read(servicesProvider);
    final path = card.english
        ? services.packs.audioPath(widget.book, card.text, type: 'word')
        : null;
    if (path != null) unawaited(services.audio.play(widget.book, path));
    final first = _first;
    if (first == null) {
      setState(() => _first = index);
      _save();
      return;
    }
    if (card.pair == _cards[first].pair) {
      ref.read(feedbackProvider).play(Cue.match);
      setState(() {
        _cleared.addAll([first, index]);
        _first = null;
        _message =
            'طابقت ${_cleared.length ~/ 2} من ${_cards.length ~/ 2} أزواج.';
      });
      _save();
      if (_cleared.length == _cards.length) widget.onDone(_mistakes == 0);
    } else {
      setState(() {
        _mistakes++;
        _second = index;
        _message = 'الكلمتان مختلفتان. جرّب زوجًا آخر.';
      });
      _save();
      _hide = Timer(const Duration(milliseconds: 950), () {
        if (mounted) {
          setState(() {
            _first = null;
            _second = null;
          });
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const ExerciseHeading('ذاكرة الكلمات'),
        const Text(
            'اقرأ الكلمات، ثم اقلب بطاقتين في كل مرة وابحث عن الزوج المطابق.'),
        if (_preview)
          TextButton(
              onPressed: () {
                setState(() => _preview = false);
                _save();
              },
              child: const Text('غطِّ البطاقات وابدأ')),
        const SizedBox(height: 8),
        for (var i = 0; i < _cards.length; i += 2)
          Padding(
            padding: const EdgeInsets.only(bottom: 9),
            child: Row(children: [
              for (var index = i; index < i + 2; index++)
                Expanded(
                    child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: _tile(index))),
            ]),
          ),
        if (_message.isNotEmpty)
          Semantics(liveRegion: true, child: Text(_message)),
      ]);

  Widget _tile(int index) {
    final shown = _preview ||
        index == _first ||
        index == _second ||
        _cleared.contains(index);
    return ExerciseTile(
      selected: shown && !_preview,
      correct: _cleared.contains(index),
      semanticsLabel: shown ? null : 'اقلب البطاقة ${index + 1}',
      onTap: _preview || _cleared.contains(index) ? null : () => _flip(index),
      child: Text(shown ? _cards[index].text : '✦',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 18, color: studioInk(context))),
    );
  }
}

class ListeningClip extends ConsumerStatefulWidget {
  final String book, path;
  const ListeningClip(this.book, this.path, {super.key});

  @override
  ConsumerState<ListeningClip> createState() => _ListeningClipState();
}

class _ListeningClipState extends ConsumerState<ListeningClip> {
  bool _failed = false;

  Future<void> _play({bool replay = false}) async {
    final audio = ref.read(servicesProvider).audio;
    if (_failed) setState(() => _failed = false);
    if (replay) await audio.stop();
    final ok = await audio.playControlled(widget.book, widget.path);
    if (!ok && mounted) setState(() => _failed = true);
  }

  @override
  Widget build(BuildContext context) {
    final audio = ref.watch(servicesProvider).audio;
    final track = '${widget.book}/${widget.path}';
    return Container(
      decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22), color: studioSoft(context)),
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(10),
      child: ValueListenableBuilder<String?>(
        valueListenable: audio.currentTrack,
        builder: (context, active, _) => StreamBuilder(
          stream: audio.playerState,
          builder: (context, status) {
            final playing = active == track && status.data?.playing == true;
            final duration =
                active == track ? audio.duration?.inMilliseconds ?? 0 : 0;
            return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(spacing: 7, runSpacing: 5, children: [
                    FilledButton.icon(
                      onPressed:
                          playing ? () => audio.pauseAsset(track) : _play,
                      icon: Icon(playing
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded),
                      label: Text(playing
                          ? 'وقّف مؤقتاً'
                          : active == track
                              ? 'واصل'
                              : 'استمع'),
                    ),
                    IconButton(
                        tooltip: 'أعد من البداية',
                        onPressed: () => _play(replay: true),
                        icon: const Icon(Icons.replay_rounded)),
                  ]),
                  if (duration > 0)
                    StreamBuilder<Duration>(
                      stream: audio.position,
                      builder: (context, progress) => Directionality(
                        textDirection: TextDirection.ltr,
                        child: Semantics(
                          label: 'موضع تشغيل المقطع',
                          child: Slider(
                            value: (progress.data?.inMilliseconds ?? 0)
                                .clamp(0, duration)
                                .toDouble(),
                            max: duration.toDouble(),
                            onChanged: (value) => audio.seekAsset(
                                track, Duration(milliseconds: value.round())),
                          ),
                        ),
                      ),
                    ),
                  if (_failed)
                    Semantics(
                        liveRegion: true,
                        child: const Text(
                            'تعذّر تشغيل الصوت. تأكّد من حفظ الوحدة ثم حاول مرة أخرى.')),
                ]);
          },
        ),
      ),
    );
  }
}
