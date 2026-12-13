import 'dart:convert';

import 'package:englishak_core/englishak_core.dart' show arNum, norm;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';

import '../../core/feedback.dart';
import '../../core/services.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

final studyCurriculumProvider =
    FutureProvider<Map<String, dynamic>>((ref) async {
  final text = await rootBundle.loadString('assets/field/curriculum.json');
  return jsonDecode(text) as Map<String, dynamic>;
});

class StudyScreen extends ConsumerStatefulWidget {
  final String book;
  final int initialUnit;
  final int initialStep;
  const StudyScreen(
      {super.key,
      required this.book,
      this.initialUnit = 0,
      this.initialStep = 0});

  @override
  ConsumerState<StudyScreen> createState() => _StudyScreenState();
}

class _StudyScreenState extends ConsumerState<StudyScreen> {
  late int _unit = widget.initialUnit;

  @override
  Widget build(BuildContext context) {
    final curriculum = ref.watch(studyCurriculumProvider);
    return Scaffold(
      appBar: AppBar(
          title: const Text('دليل المنهج'), actions: const [AudioSpeedMenu()]),
      body: curriculum.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const Center(child: Text('تعذّر فتح دليل المنهج.')),
        data: (data) {
          final entry = data[widget.book] as Map<String, dynamic>;
          final lessons = [entry['lesson'], ...?entry['additional'] as List?];
          return Column(children: [
            if (lessons.length > 1)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: DropdownButton<int>(
                  itemHeight: null,
                  value: _unit,
                  isExpanded: true,
                  onChanged: (value) {
                    if (value != null) setState(() => _unit = value);
                  },
                  items: [
                    for (final (index, unit)
                        in (entry['units'] as List).indexed)
                      DropdownMenuItem(
                        value: index,
                        child: Text('${arNum(index + 1)} · $unit',
                            textDirection: TextDirection.ltr,
                            style: en(context)),
                      ),
                  ],
                ),
              ),
            Expanded(
              child: StudyLesson(
                key: ValueKey(_unit),
                entry: {...entry, 'lesson': lessons[_unit]},
                initialStep:
                    _unit == widget.initialUnit ? widget.initialStep : 0,
                onNextUnit: _unit + 1 < lessons.length
                    ? () => setState(() => _unit++)
                    : null,
              ),
            ),
          ]);
        },
      ),
    );
  }
}

class StudyLesson extends ConsumerStatefulWidget {
  final Map<String, dynamic> entry;
  final int initialStep;
  final VoidCallback? onNextUnit;
  const StudyLesson(
      {super.key, required this.entry, this.initialStep = 0, this.onNextUnit});

  @override
  ConsumerState<StudyLesson> createState() => _StudyLessonState();
}

class _StudyLessonState extends ConsumerState<StudyLesson> {
  late final _services = ref.read(servicesProvider);
  late final _lesson = widget.entry['lesson'] as Map<String, dynamic>;
  late final _unit = (_lesson['unit'] as int?) ?? 1;
  late final _progressKey = "field_best_${_lesson['id']}";
  late final _audioPath = "assets/field/${_lesson['id']}.ogg";
  late final _questions =
      (_lesson['questions'] as List).cast<Map<String, dynamic>>();
  final _answers = <int, int>{};
  final _checked = <int, int>{};
  late List<int> _queue = List.generate(_questions.length, (index) => index);
  int _position = 0;
  int _best = 0;
  int? _score;
  bool _progressLoaded = false;
  bool _audioError = false;
  late int _step = widget.initialStep;
  bool _units = false;
  final _revealed = <int>{};
  final _dictation = TextEditingController();
  final _draft = TextEditingController();
  String? _dictationFeedback;

  @override
  void initState() {
    super.initState();
    _services.db.get(_progressKey).then((stored) {
      if (!mounted) return;
      final score = int.tryParse(stored ?? '') ?? 0;
      setState(() {
        _best = score;
        _progressLoaded = true;
      });
    });
  }

  @override
  void dispose() {
    if (_services.audio.currentTrack.value == _audioPath) {
      _services.audio.stop();
    }
    _dictation.dispose();
    _draft.dispose();
    super.dispose();
  }

  void _check(int questionIndex) {
    final choice = _answers[questionIndex];
    if (choice == null) return;
    final correct = choice == _questions[questionIndex]['answer'];
    setState(() => _checked[questionIndex] = choice);
    ref.read(feedbackProvider).play(correct ? Cue.correct : Cue.incorrect);
  }

  void _advance() {
    if (_position < _queue.length - 1) {
      setState(() => _position++);
      return;
    }
    final score = _questions.indexed
        .where((entry) => _checked[entry.$1] == entry.$2['answer'])
        .length;
    setState(() {
      _score = score;
      if (score > _best) {
        _best = score;
        _services.db.set(_progressKey, score.toString());
      }
    });
    ref
        .read(feedbackProvider)
        .play(score == _questions.length ? Cue.complete : Cue.results);
  }

  void _retry() {
    setState(() {
      _queue = _questions.indexed
          .where((entry) => _checked[entry.$1] != entry.$2['answer'])
          .map((entry) => entry.$1)
          .toList();
      if (_queue.isEmpty) {
        _queue = List.generate(_questions.length, (index) => index);
      }
      for (final index in _queue) {
        _answers.remove(index);
        _checked.remove(index);
      }
      _position = 0;
      _score = null;
    });
  }

  Widget _practice() {
    final score = _score;
    if (score != null) {
      final passed = score == _questions.length;
      return _section(
          passed ? 'أحسنت، أكملت التدريب!' : 'لنراجع الأسئلة الصعبة.', [
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: Image.asset(
              passed
                  ? 'assets/studio/sidr-cheer.webp'
                  : 'assets/studio/sidr-think.webp',
              width: 104,
              excludeFromSemantics: true),
        ),
        Semantics(
            liveRegion: true,
            child: Text(
                'إجابات صحيحة: ${arNum(score)} من ${arNum(_questions.length)}')),
        ExpansionTile(
          title: const Text('راجع إجاباتك'),
          tilePadding: EdgeInsets.zero,
          children: [
            for (final (index, question) in _questions.indexed)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: _english(question['prompt'] as String, size: 16),
                subtitle: _checked[index] == question['answer']
                    ? const Text('إجابة صحيحة')
                    : _english(
                        (question['options'] as List)[question['answer'] as int]
                            as String,
                        size: 16),
              ),
          ],
        ),
        if (passed && widget.onNextUnit != null)
          FilledButton(
              onPressed: widget.onNextUnit,
              child: const Text('درس الوحدة التالية')),
        OutlinedButton(
            onPressed: _retry,
            child: Text(passed ? 'أعد التدريب' : 'راجع الأسئلة الصعبة')),
      ]);
    }
    final index = _queue[_position];
    final question = _questions[index];
    final checked = _checked.containsKey(index);
    final correct = _checked[index] == question['answer'];
    final colors = context.c;
    return _section('اختبر فهمك', [
      Text('السؤال ${arNum(_position + 1)} من ${arNum(_queue.length)}'),
      const SizedBox(height: 6),
      LinearProgressIndicator(
          value: (_position + (checked ? 1 : 0)) / _queue.length,
          semanticsLabel: 'الأسئلة المكتملة'),
      const SizedBox(height: 12),
      if (_lesson['id'] == 'garden' && index == 1 && checked) ...[
        _english('There isn’t enough water.'),
        const Text('الماء لا يكفي.'),
        _english('There is too much water.'),
        const Text('كمية الماء أكبر من الحاجة.'),
        const Divider(height: 24),
      ],
      _english(question['prompt'] as String, size: 21),
      const SizedBox(height: 8),
      for (final (choice, option) in (question['options'] as List).indexed) ...[
        OutlinedButton(
          onPressed:
              checked ? null : () => setState(() => _answers[index] = choice),
          style: _answers[index] == choice
              ? OutlinedButton.styleFrom(
                  backgroundColor: colors.primaryC,
                  disabledBackgroundColor:
                      correct ? colors.successC : colors.errorC,
                  side: BorderSide(
                      color: checked
                          ? (correct
                              ? colors.success
                              : Theme.of(context).colorScheme.error)
                          : Theme.of(context).colorScheme.primary),
                )
              : null,
          child: Semantics(
            selected: _answers[index] == choice,
            child: Row(children: [
              if (checked && _checked[index] == choice)
                Icon(correct ? Icons.check_rounded : Icons.close_rounded,
                    color: correct ? colors.onSuccessC : colors.onErrorC),
              Expanded(child: _english(option as String)),
            ]),
          ),
        ),
        const SizedBox(height: 6),
      ],
      if (checked)
        Semantics(
          liveRegion: true,
          child: Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
                color: correct ? colors.successC : colors.errorC,
                borderRadius: BorderRadius.circular(12)),
            child: Text(
              "${correct ? 'ممتاز! إجابتك صحيحة.' : 'اقرأ الشرح ثم حاول مرة أخرى.'} ${_mixed(question['why'] as String)}",
              style: TextStyle(
                  color: correct ? colors.onSuccessC : colors.onErrorC),
            ),
          ),
        ),
      FilledButton(
        onPressed: checked
            ? _advance
            : _progressLoaded && _answers.containsKey(index)
                ? () => _check(index)
                : null,
        child: Text(checked
            ? (_position + 1 == _queue.length ? 'اعرض نتيجتك' : 'السؤال التالي')
            : 'تحقّق من إجابتك'),
      ),
      if (_best > 0)
        Text(
            'أفضل نتيجة على هذا الجهاز: ${arNum(_best)} من ${arNum(_questions.length)}.'),
    ]);
  }

  String _mixed(String text) => text.replaceAllMapped(
        RegExp(r"[A-Za-z][A-Za-z0-9]*(?:[ '’-]+[A-Za-z0-9]+)*[.!?…]?"),
        (match) => '\u2066${match[0]}\u2069',
      );

  Widget _english(String value, {double size = 18}) => Align(
        alignment: Alignment.centerLeft,
        child: Text(value,
            textDirection: TextDirection.ltr, style: en(context, size: size)),
      );

  Widget _section(String title, List<Widget> children) => Card(
        margin: const EdgeInsets.only(bottom: 12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            ...children,
          ]),
        ),
      );

  void _checkDictation() {
    final passage = _lesson['text'] as String;
    final end = passage.indexOf(RegExp(r'[.!?]'));
    final sentence = end < 0 ? passage : passage.substring(0, end + 1);
    setState(() {
      _dictationFeedback = _dictation.text.trim().isEmpty
          ? 'اكتب ما سمعته أولاً.'
          : norm(_dictation.text) == norm(sentence)
              ? 'صحيح. كتبت الجملة التي سمعتها.'
              : 'استمع إلى البداية مرة أخرى وقارنها بالجملة: \u2066$sentence\u2069';
    });
  }

  void _selectStep(int step) {
    if (step != 1 && _services.audio.currentTrack.value == _audioPath) {
      _services.audio.stop();
    }
    setState(() {
      _step = step;
      _units = false;
    });
  }

  Future<void> _playPassage() async {
    setState(() => _audioError = false);
    final success = await _services.audio.playAsset(_audioPath);
    if (!success && mounted) setState(() => _audioError = true);
  }

  String _clock(Duration duration) =>
      '${duration.inMinutes}:${(duration.inSeconds % 60).toString().padLeft(2, '0')}';

  Widget _passagePlayer() {
    final audio = _services.audio;
    return ValueListenableBuilder<String?>(
      valueListenable: audio.currentTrack,
      builder: (context, track, _) {
        if (track != _audioPath) {
          return FilledButton.tonalIcon(
            onPressed: _playPassage,
            icon: const Icon(Icons.play_arrow_rounded),
            label: Text(_audioError ? 'أعد محاولة التشغيل' : 'استمع للمقطع'),
          );
        }
        return StreamBuilder<PlayerState>(
          stream: audio.playerState,
          builder: (context, snapshot) {
            final state = snapshot.data;
            final ready = state?.processingState == ProcessingState.ready;
            final playing = state?.playing == true;
            final length = audio.duration;
            return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(spacing: 8, runSpacing: 6, children: [
                    FilledButton.tonalIcon(
                      onPressed: playing
                          ? () => audio.pauseAsset(_audioPath)
                          : (ready ? _playPassage : null),
                      icon: Icon(playing
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded),
                      label: Text(playing
                          ? 'أوقف مؤقتاً'
                          : (ready ? 'أكمل الاستماع' : 'جارٍ التحميل')),
                    ),
                    OutlinedButton(
                      onPressed: ready
                          ? () async {
                              await audio.seekAsset(_audioPath, Duration.zero);
                              if (!playing && mounted) await _playPassage();
                            }
                          : null,
                      child: const Text('من البداية'),
                    ),
                  ]),
                  if (length != null && length > Duration.zero)
                    StreamBuilder<Duration>(
                      stream: audio.position,
                      builder: (context, snapshot) {
                        final position = snapshot.data ?? Duration.zero;
                        final maxMs = length.inMilliseconds.toDouble();
                        final currentMs = position.inMilliseconds
                            .toDouble()
                            .clamp(0.0, maxMs);
                        return Column(children: [
                          Directionality(
                            textDirection: TextDirection.ltr,
                            child: Slider(
                              max: maxMs,
                              value: currentMs,
                              semanticFormatterCallback: (value) =>
                                  _clock(Duration(milliseconds: value.round())),
                              onChanged: ready
                                  ? (value) => audio.seekAsset(_audioPath,
                                      Duration(milliseconds: value.round()))
                                  : null,
                            ),
                          ),
                          Text('${_clock(position)} / ${_clock(length)}',
                              textDirection: TextDirection.ltr),
                        ]);
                      },
                    ),
                ]);
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final art = const {
      'introductions': 'رسالة وكرة سلة',
      'garden': 'أوراق جافة حول الشتلات فوق التربة',
      'science': 'قطرات ماء على كوب معدني بارد',
    }[_lesson['id']];
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (!_units) ...[
                Text('الخطوة ${arNum(_step + 1)} من ٣',
                    style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 4),
                LinearProgressIndicator(
                    value: (_step + 1) / 3,
                    semanticsLabel: 'تقدّم خطوات الدرس',
                    backgroundColor: context.c.surface3),
              ],
              Wrap(spacing: 6, children: [
                for (final (index, title)
                    in ['الكلمات', 'الاستماع', 'التدريب'].indexed)
                  ChoiceChip(
                      label: Text(title),
                      selected: _step == index && !_units,
                      onSelected: (_) => _selectStep(index)),
              ]),
            ]),
          ),
          Expanded(
              child: ListView(
                  key: ValueKey((_step, _units, _position, _score)),
                  padding: const EdgeInsets.all(16),
                  children: [
                if (_step == 0 && !_units)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(22)),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                              '${widget.entry['grade']} · تدريب الوحدة ${arNum(_unit)}',
                              style: TextStyle(
                                  color:
                                      Theme.of(context).colorScheme.primary)),
                          Text(_lesson['title'] as String,
                              style: TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w600,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onPrimaryContainer)),
                          Text(_lesson['english'] as String,
                              textDirection: TextDirection.ltr,
                              style: en(context).copyWith(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onPrimaryContainer)),
                          Text(_lesson['goal'] as String,
                              style: TextStyle(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onPrimaryContainer)),
                        ]),
                  ),
                if (_step == 0 && !_units)
                  _section('كلمات الدرس', [
                    if (art != null)
                      Image.asset('assets/field/${_lesson['id']}.webp',
                          semanticLabel: art, height: 145, fit: BoxFit.contain),
                    for (final (index, word) in (_lesson['words'] as List)
                        .cast<List<dynamic>>()
                        .indexed)
                      ListTile(
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 8),
                        title: _english(word[0] as String),
                        subtitle: _revealed.contains(index)
                            ? Text(word[1] as String)
                            : null,
                        trailing: Icon(_revealed.contains(index)
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined),
                        onTap: () => setState(() {
                          if (!_revealed.remove(index)) _revealed.add(index);
                        }),
                      ),
                  ]),
                if (_step == 1 && !_units)
                  _section('اسمع واقرأ', [
                    _passagePlayer(),
                    if (_audioError)
                      Semantics(
                          liveRegion: true,
                          child: const Text(
                              'تعذّر تشغيل التسجيل. حاول مرة أخرى أو اقرأ النص.')),
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      childrenPadding: const EdgeInsets.only(bottom: 12),
                      key: ValueKey(_audioError),
                      initiallyExpanded: _audioError,
                      title: const Text('اقرأ النص'),
                      children: [_english(_lesson['text'] as String)],
                    ),
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: const Text('إملاء الجملة الأولى'),
                      children: [
                        TextField(
                          controller: _dictation,
                          autocorrect: false,
                          enableSuggestions: false,
                          textDirection: TextDirection.ltr,
                          decoration: const InputDecoration(
                              labelText: 'اكتب أول جملة سمعتها',
                              border: OutlineInputBorder()),
                        ),
                        TextButton(
                            onPressed: _checkDictation,
                            child: const Text('تحقّق من الإملاء')),
                        if (_dictationFeedback != null)
                          Semantics(
                              liveRegion: true,
                              child: Text(_dictationFeedback!)),
                      ],
                    ),
                    if (_lesson['id'] != 'garden') ...[
                      Text(_mixed(_lesson['speak'] as String)),
                      const SizedBox(height: 8),
                      Text('لاحظ القاعدة',
                          style: Theme.of(context).textTheme.titleMedium),
                      Text(_mixed(_lesson['grammar'] as String)),
                    ],
                  ]),
                if (_step == 2 && !_units) _practice(),
                if (_step == 2 && !_units && _score != null)
                  _section('جرّب الكتابة', [
                    Text(_mixed(_lesson['speak'] as String)),
                    TextField(
                      controller: _draft,
                      textDirection: TextDirection.ltr,
                      minLines: 2,
                      maxLines: 5,
                      decoration: const InputDecoration(
                          hintText: 'اكتب إجابة قصيرة بالإنجليزية',
                          border: OutlineInputBorder()),
                    ),
                    const Text(
                        'راجع الفكرة والفعل، وضع نقطة في نهاية كل جملة. بإمكانك الرجوع للنص كنموذج.'),
                  ]),
                if (_step < 2 && !_units)
                  FilledButton(
                    onPressed: () => _selectStep(_step + 1),
                    child:
                        Text(_step == 0 ? 'انتقل للاستماع' : 'انتقل للتدريب'),
                  ),
                if (!_units)
                  TextButton(
                    onPressed: () {
                      _selectStep(0);
                      setState(() => _units = true);
                    },
                    child: const Text('فهرس الكتاب المدرسي'),
                  ),
                if (_units)
                  _section('وحدات الكتاب المدرسي', [
                    const Text('تمارين إنجليزك مواد إضافية أصلية.'),
                    Text(
                        "يرتبط التدريب بموضوع الدرس الأول في الوحدة ${arNum(_unit)} من SMILE ${widget.entry['book']}."),
                    _english(_lesson['reference'] as String),
                    for (final (i, title)
                        in (widget.entry['units'] as List).indexed)
                      _english('${i + 1}. $title', size: 16),
                    if (widget.entry['book'] == 8)
                      const Text(
                          'التمارين الإضافية مرتبة حسب الموضوع، وقد يختلف ترتيبها عن فهرس الكتاب.'),
                  ]),
              ])),
        ]),
      ),
    );
  }
}
