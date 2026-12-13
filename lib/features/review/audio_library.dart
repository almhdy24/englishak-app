import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/services.dart';
import '../../core/strings.dart';
import '../study/study_screen.dart';

typedef _Clip = ({String path, String text, String lesson});

class AudioLibrary extends ConsumerStatefulWidget {
  final String book;
  const AudioLibrary(this.book, {super.key});
  @override
  ConsumerState<AudioLibrary> createState() => _AudioLibraryState();
}

class _AudioLibraryState extends ConsumerState<AudioLibrary> {
  late final services = ref.read(servicesProvider);
  Map<String, dynamic> saved = {}, recent = {};
  Set<String> mistakes = {};
  int filter = 0;
  String? unit, lesson;
  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    final bookmarks = await services.db.getJson('saved_audio') ?? {};
    final played = await services.db.getJson('recent_audio') ?? {};
    final difficult = await services.store.mistakeIds();
    if (mounted) {
      setState(() {
        saved = bookmarks;
        recent = played;
        mistakes = difficult.toSet();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final book = widget.book;
    final curriculum =
        ref.watch(studyCurriculumProvider).asData?.value[book] as Map?;
    final supplemental = <int, Map>{
      if (curriculum?['lesson'] case final Map first) 1: first,
      for (final Map entry in (curriculum?['additional'] as List?) ?? const [])
        entry['unit'] as int: entry,
    };
    final units = (services.packs.bookMeta[book]!['units'] as List)
        .cast<Map<String, dynamic>>()
        .where((u) {
      final number = int.parse(u['id'].substring(1));
      return supplemental.containsKey(number) ||
          (services.canOpenUnit(number) &&
              services.packs.content.hasUnitItems("$book-${u['id']}"));
    }).toList();
    if (units.isEmpty) {
      return const Center(
          child: Text('لا تتوفر تسجيلات لهذا الصف على الجهاز.'));
    }
    final u =
        units.firstWhere((u) => u['id'] == unit, orElse: () => units.first);
    final unitNo = int.parse(u['id'].substring(1));
    final lessons = [
      if (services.canOpenUnit(unitNo))
        ...(u['lessons'] as List).cast<Map<String, dynamic>>(),
      if (supplemental[unitNo] case final entry?)
        {'id': entry['id'], 'title_ar': entry['title'], 'supplemental': entry},
    ];
    final clips = <_Clip>[];
    final details = <String, Map>{};
    for (final l in lessons.where((l) => lesson == null || lesson == l['id'])) {
      if (l['supplemental'] case final Map entry) {
        final path = "assets/field/${entry['id']}.ogg";
        if (filter == 0 ||
            (filter == 1 && recent.containsKey('$book/$path')) ||
            (filter == 2 && saved.containsKey('$book/$path'))) {
          final text = entry['text'];
          clips.add((
            path: path,
            text: text is List ? text.join(' ') : text as String,
            lesson: l['title_ar']
          ));
        }
        continue;
      }
      for (final it
          in services.packs.content.lessonItems("$book-${u['id']}", l['id'])) {
        void add(dynamic path, dynamic transcript) {
          if (path is! String || !path.startsWith('audio/')) return;
          final id = '$book/$path';
          if (filter == 1 && !recent.containsKey(id) ||
              filter == 2 && !saved.containsKey(id) ||
              filter == 3 && !mistakes.contains(it['id'])) {
            return;
          }
          if (!clips.any((c) => c.path == path)) {
            clips.add((
              path: path,
              text: transcript is List
                  ? transcript.join(' ')
                  : transcript?.toString() ?? '',
              lesson: l['title_ar']
            ));
          }
        }

        if (it['t'] == 'flash' && it['audio'] is String) {
          details[it['audio']] = it;
        }
        add(it['audio'], it['en'] ?? it['say'] ?? it['text']);
        if (it['t'] != 'flash' || filter != 0 || it['audio'] == null) {
          add(it['audio_ex'], it['ex']);
        }
        for (final pair in [
          ...?it['examples'] as List?,
          ...?it['pairs'] as List?
        ]) {
          if (pair is List && pair.isNotEmpty && pair.first is String) {
            add(
                services.packs.audioPath(book, pair.first,
                    type: it['examples'] != null ? 'sentence' : 'word'),
                pair.first);
          }
        }
        if (it['audio'] == null && it['say'] is String) {
          add(services.packs.audioPath(book, it['say'], type: 'say'),
              it['say']);
        }
        final lines = (it['lines'] as List?)?.whereType<Map>() ?? const [];
        add(it['audio_full'], [for (final line in lines) line['en']]);
        for (final line in it['lines'] is List ? it['lines'] : const []) {
          if (line is Map) add(line['audio'], line['en']);
        }
      }
    }
    if (filter == 1) {
      clips.sort((a, b) => (recent['$book/${b.path}'] as int)
          .compareTo(recent['$book/${a.path}'] as int));
    }
    Future<void> openClip(_Clip c) async {
      await showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          builder: (_) => _Player(services, book, c, () {
                final id = '$book/${c.path}';
                setState(
                    () => recent[id] = DateTime.now().millisecondsSinceEpoch);
                return services.db.setJson('recent_audio', recent);
              }));
    }

    return ListView(children: [
      Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 8),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(LearnerText.audio,
                style: Theme.of(context).textTheme.headlineSmall),
            TextButton.icon(
                icon: const Icon(Icons.tune),
                label: Text(u['title_ar']),
                onPressed: () => showModalBottomSheet<void>(
                    context: context,
                    useSafeArea: true,
                    builder: (sheet) =>
                        ListView(padding: const EdgeInsets.all(16), children: [
                          Wrap(spacing: 6, children: [
                            for (final (i, label) in [
                              'الكل',
                              'الأخيرة',
                              'المحفوظة',
                              'كلمات صعبة'
                            ].indexed)
                              ChoiceChip(
                                  label: Text(label),
                                  selected: filter == i,
                                  onSelected: (_) {
                                    setState(() => filter = i);
                                    Navigator.pop(sheet);
                                  })
                          ]),
                          for (final v in units)
                            ListTile(
                                selected: v == u,
                                title: Text(v['title_ar']),
                                onTap: () {
                                  setState(() {
                                    unit = v['id'];
                                    lesson = null;
                                  });
                                  Navigator.pop(sheet);
                                }),
                          const Divider(),
                          for (final l in [
                            {'id': null, 'title_ar': 'كل دروس الوحدة'},
                            ...lessons
                          ])
                            ListTile(
                                selected: lesson == l['id'],
                                title: Text(l['title_ar']),
                                onTap: () {
                                  setState(() => lesson = l['id']);
                                  Navigator.pop(sheet);
                                })
                        ]))),
          ])),
      if (clips.isEmpty)
        const Padding(
            padding: EdgeInsets.all(16),
            child: Text('لا توجد تسجيلات في هذه القائمة بعد.')),
      for (final c in clips)
        ListTile(
            leading: const Icon(Icons.headphones),
            title: Text(c.text.isEmpty ? c.lesson : c.text,
                textDirection: c.text.isEmpty ? null : TextDirection.ltr),
            subtitle: details[c.path] == null
                ? Text(c.lesson)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                        Text(details[c.path]!['ar']),
                        if (details[c.path]!['ex'] case final String example)
                          Text(example, textDirection: TextDirection.ltr),
                        if (details[c.path]!['ex_ar']
                            case final String translation)
                          Text(translation),
                        if (details[c.path]!['audio_ex'] case final String path)
                          TextButton.icon(
                              icon: const Icon(Icons.volume_up_outlined),
                              label: const Text('استمع إلى المثال'),
                              onPressed: () => openClip((
                                    text: details[c.path]!['ex'] ?? '',
                                    path: path,
                                    lesson: c.lesson
                                  )))
                      ]),
            trailing: IconButton(
                tooltip: 'حفظ التسجيل',
                icon: Icon(saved.containsKey('$book/${c.path}')
                    ? Icons.bookmark
                    : Icons.bookmark_outline),
                onPressed: () async {
                  final id = '$book/${c.path}';
                  setState(() {
                    if (saved.containsKey(id)) {
                      saved.remove(id);
                    } else {
                      saved[id] = true;
                    }
                  });
                  await services.db.setJson('saved_audio', saved);
                }),
            onTap: () => openClip(c)),
    ]);
  }
}

class _Player extends StatefulWidget {
  final AppServices services;
  final String book;
  final _Clip clip;
  final Future<void> Function() record;
  const _Player(this.services, this.book, this.clip, this.record);
  @override
  State<_Player> createState() => _PlayerState();
}

class _PlayerState extends State<_Player> with WidgetsBindingObserver {
  bool failed = false, transcript = false;
  get audio => widget.services.audio;
  String get track => widget.clip.path.startsWith('assets/')
      ? widget.clip.path
      : '${widget.book}/${widget.clip.path}';
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) play();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) audio.stop();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    audio.stop();
    super.dispose();
  }

  Future<void> play() async {
    setState(() => failed = false);
    try {
      final result = widget.clip.path.startsWith('assets/')
          ? audio.playAsset(widget.clip.path)
          : audio.playControlled(widget.book, widget.clip.path);
      if (await result) {
        if (mounted) await widget.record();
      } else if (mounted) {
        setState(() => failed = true);
      }
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  String time(Duration d) =>
      '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, "0")}';
  @override
  Widget build(BuildContext context) {
    final player = widget.services.audio;
    return SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: StreamBuilder(
            stream: player.playerState,
            builder: (context, state) => StreamBuilder(
                stream: player.position,
                builder: (context, snapshot) {
                  final pos = snapshot.data ?? Duration.zero;
                  final active = player.currentTrack.value == track;
                  final playing = active && state.data?.playing == true;
                  return Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(widget.clip.lesson),
                    Text(failed
                        ? 'تعذّر تشغيل التسجيل. حاول مرة أخرى.'
                        : 'تسجيل من حزمة الدروس على جهازك'),
                    Text(
                        '${time(pos)} / ${time(player.duration ?? Duration.zero)}',
                        textDirection: TextDirection.ltr),
                    Wrap(alignment: WrapAlignment.center, children: [
                      IconButton(
                          tooltip: playing ? 'إيقاف مؤقت' : 'تشغيل',
                          icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                          onPressed:
                              playing ? () => player.pauseAsset(track) : play),
                      IconButton(
                          tooltip: 'إعادة التشغيل',
                          icon: const Icon(Icons.replay),
                          onPressed: () async {
                            await player.stop();
                            if (mounted) await play();
                          }),
                      IconButton(
                          tooltip: 'الرجوع خمس ثوانٍ',
                          icon: const Icon(Icons.replay_5),
                          onPressed: active
                              ? () => player.seekAsset(
                                  track,
                                  Duration(
                                      seconds: (pos.inSeconds - 5)
                                          .clamp(0, pos.inSeconds)))
                              : null),
                      TextButton(
                          onPressed: () async {
                            await widget.services
                                .setAudioSpeed(player.speed == 1 ? 0.75 : 1.0);
                            if (mounted) setState(() {});
                          },
                          child: Text('${player.speed}×',
                              textDirection: TextDirection.ltr)),
                      if (widget.clip.text.isNotEmpty)
                        TextButton(
                            onPressed: () =>
                                setState(() => transcript = !transcript),
                            child: Text(transcript ? 'إخفاء النص' : 'عرض النص'))
                    ]),
                    if (transcript)
                      Text(widget.clip.text, textDirection: TextDirection.ltr)
                  ]);
                })));
  }
}
