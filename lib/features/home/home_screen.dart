import 'package:englishak_core/englishak_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services.dart';
import '../../core/strings.dart';
import '../../core/hudhud.dart';
import '../review/audio_library.dart';
import '../../core/learning_profile.dart';
import '../../core/config.dart';
import '../competitions/competitions_screen.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../activation/activation_screen.dart';
import '../downloads/downloads_screen.dart';
import '../exam/exam_screen.dart';
import '../lesson/challenge_screen.dart';
import '../games/games_screen.dart';
import '../journey/journey_screen.dart';
import '../lesson/lesson_screen.dart';
import '../lesson/exercise_views.dart';
import '../parent_summary/summary_screen.dart';
import '../settings/settings_screen.dart';
import '../study/study_screen.dart';
import '../study/placement_screen.dart';

class _HomeData {
  final String book;
  final Map<String, int> progress;
  final int due, mistakes, stamps, xp;
  final WeekProgress week;
  final Map<String, StampRow> stampRows;
  final ({
    String id,
    String ar,
    int unitNo,
    bool retry,
    bool unfinished
  })? resume;
  final int done, total;
  final bool needsGrade;
  final List<String> missed;
  const _HomeData(
      this.book,
      this.progress,
      this.due,
      this.mistakes,
      this.stamps,
      this.xp,
      this.week,
      this.stampRows,
      this.resume,
      this.done,
      this.total,
      this.needsGrade,
      this.missed);
}

final _bookProvider = StateProvider<String?>((ref) => null);
final _homeTab = StateProvider<int>((ref) => 0);
final _homeProvider = FutureProvider.autoDispose<_HomeData>((ref) async {
  ref.watch(refreshProvider);
  final s = ref.watch(servicesProvider);
  final e = s.engine;
  final pickedBook = ref.watch(_bookProvider);
  final lastId = await s.db.get('resume_lesson');
  final last = lastId == null ? null : s.packs.content.parseLessonId(lastId);
  final lastBook = last?.unit.book['id'] as String?;
  final previous = pickedBook ??
      await s.db.get('selected_grade') ??
      lastBook ??
      await e.currentBook();
  var book = previous ?? 'smile1';
  if (!s.packs.hasBook(book)) book = 'smile1';
  final progress = await e.progressMap();
  final stamps = await s.store.stamps();
  ({String id, String ar, int unitNo, bool retry, bool unfinished})? resume;
  var done = 0, total = 0;
  for (final u in (s.packs.bookMeta[book]!['units'] as List)
      .cast<Map<String, dynamic>>()) {
    final no = int.parse((u['id'] as String).substring(1));
    for (final l in ContentIndex.lessonsSorted(u)) {
      total++;
      final id = '$book-${u['id']}-${l['id']}';
      final sc = progress[id];
      if (lessonPassed(sc)) {
        done++;
      } else if (resume == null &&
          s.canOpenUnit(no) &&
          s.packs.content.hasUnitItems('$book-${u['id']}')) {
        resume = (
          id: id,
          ar: l['title_ar'] as String,
          unitNo: no,
          retry: sc != null,
          unfinished: false
        );
      }
    }
  }
  if (lastId != null &&
      last != null &&
      lastBook == book &&
      s.canOpenUnit(last.unit.no) &&
      s.packs.content.hasUnitItems(last.unit.key)) {
    resume = (
      id: lastId,
      ar: last.lesson['title_ar'] as String,
      unitNo: last.unit.no,
      retry: false,
      unfinished: true
    );
  }
  final now = s.license.now();
  return _HomeData(
      book,
      progress,
      await s.store.dueCount(now),
      await s.store.mistakesCount(),
      stamps.keys.where((k) => k.startsWith('$book-')).length,
      await s.store.totalXp(),
      await e.week(),
      stamps,
      resume,
      done,
      total,
      previous == null, [
    for (final id in await e.mistakeItemIds(limit: 3))
      if (s.packs.content.itemFind(id) case final item?)
        (item.item['q'] ??
                item.item['en'] ??
                item.item['say'] ??
                item.lesson['title_ar'])
            .toString()
  ]);
});

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  void _open(BuildContext context, Widget page, WidgetRef ref) =>
      Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => page))
          .then((_) => bumpRefresh(ref));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(servicesProvider);
    final data = ref.watch(_homeProvider);
    final tab = ref.watch(_homeTab);
    final profile = ref.watch(learningProfileProvider).asData?.value;
    return Theme(
        data: studioTheme(Theme.of(context)),
        child: Builder(
            builder: (context) => Scaffold(
                  appBar: AppBar(
                    title: Row(children: [
                      Image.asset('assets/field/mark.png',
                          width: 36, height: 36, excludeFromSemantics: true),
                      const SizedBox(width: 10),
                      const Flexible(
                          child: Text('إنجليزك',
                              style: TextStyle(fontWeight: FontWeight.w700))),
                    ]),
                    actions: [
                      IconButton(
                          tooltip:
                              Theme.of(context).brightness == Brightness.dark
                                  ? 'الوضع الفاتح'
                                  : 'الوضع الداكن',
                          icon: Icon(
                              Theme.of(context).brightness == Brightness.dark
                                  ? Icons.light_mode_outlined
                                  : Icons.dark_mode_outlined),
                          onPressed: () => selectMode(
                              ref,
                              Theme.of(context).brightness == Brightness.dark
                                  ? ThemeMode.light
                                  : ThemeMode.dark)),
                      IconButton(
                          tooltip: 'الإعدادات',
                          icon: const Icon(Icons.settings_rounded),
                          onPressed: () =>
                              _open(context, const SettingsScreen(), ref)),
                    ],
                  ),
                  bottomNavigationBar: data.asData?.value.needsGrade != false
                      ? null
                      : NavigationBar(
                          selectedIndex: tab,
                          onDestinationSelected: (index) =>
                              ref.read(_homeTab.notifier).state = index,
                          destinations: const [
                            NavigationDestination(
                                icon: Icon(Icons.today_outlined),
                                selectedIcon: Icon(Icons.today_rounded),
                                label: LearnerText.home),
                            NavigationDestination(
                                icon: Icon(Icons.route_outlined),
                                selectedIcon: Icon(Icons.route_rounded),
                                label: LearnerText.lessons),
                            NavigationDestination(
                                icon: Icon(Icons.headphones_outlined),
                                selectedIcon: Icon(Icons.headphones_rounded),
                                label: 'الاستماع'),
                            NavigationDestination(
                                icon: Icon(Icons.person_outline),
                                label: 'تقدّمي'),
                          ],
                        ),
                  body: data.when(
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (e, _) => Center(
                        child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(s.strings.s('MC_ERR_GENERIC')))),
                    data: (d) {
                      Future<void> selectGrade(String book) async {
                        await s.db.set('selected_grade', book);
                        if (context.mounted) {
                          ref.read(_bookProvider.notifier).state = book;
                        }
                      }

                      if (d.needsGrade) {
                        return ListView(
                            padding: const EdgeInsets.all(20),
                            children: [
                              Text(LearnerText.grade,
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineMedium),
                              const Hudhud(HudhudPose.welcome),
                              const SizedBox(height: 16),
                              for (final (index, book)
                                  in ContentIndex.bookIds.indexed)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: _BookChoice(
                                    title: _BookTabs.titles[book]!,
                                    index: index,
                                    selected: false,
                                    available: s.packs.hasBook(book),
                                    onTap: () => s.packs.hasBook(book)
                                        ? selectGrade(book)
                                        : _open(context,
                                            const DownloadsScreen(), ref),
                                  ),
                                ),
                            ]);
                      }
                      if (tab == 2) {
                        return AudioLibrary(d.book, key: ValueKey(d.book));
                      }
                      final units = (s.packs.bookMeta[d.book]!['units'] as List)
                          .cast<Map<String, dynamic>>();
                      final current = d.resume;
                      final town = current?.id == 'smile2-u1-l1';
                      final lesson = current == null
                          ? null
                          : s.packs.content.parseLessonId(current.id)?.lesson;
                      final scheme = Theme.of(context).colorScheme;
                      return Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 720),
                          child: ListView(
                            key: PageStorageKey(('home', tab)),
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                            children: [
                              if (s.license.status ==
                                  LicenseStatus.clockTampered)
                                _Notice(
                                    'يبدو أن تاريخ الجهاز غير صحيح. صحّح التاريخ والوقت من إعدادات الجهاز، أو اتصل بالإنترنت مرة واحدة ليتأكد التطبيق من الوقت. تقدمك محفوظ.',
                                    color: context.c.rewardC),
                              if (s.license.promoActive && !s.license.ownActive)
                                _Notice(
                                    'بمناسبة الإطلاق: إنجليزك مجاني بالكامل حتى ${arDate(s.license.promoUntil!)}. كل الوحدات مفتوحة.',
                                    color: context.c.successC),
                              if (tab == 1) ...[
                                _BookTabs(
                                    current: d.book,
                                    onPick: selectGrade,
                                    onDownload: () => _open(
                                        context, const DownloadsScreen(), ref)),
                                const SizedBox(height: 12),
                              ],
                              if (tab == 0) ...[
                                Text('الصف ${_BookTabs.titles[d.book]}',
                                    style: TextStyle(
                                        color: context.c.text2,
                                        fontWeight: FontWeight.bold)),
                                const SizedBox(height: 12),
                                if (current != null)
                                  Card(
                                      margin: EdgeInsets.zero,
                                      clipBehavior: Clip.antiAlias,
                                      child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            if (town)
                                              Image.asset(
                                                  'assets/studio/town.png',
                                                  fit: BoxFit.fitWidth,
                                                  excludeFromSemantics: true)
                                            else
                                              Container(
                                                  color:
                                                      scheme.primaryContainer,
                                                  padding:
                                                      const EdgeInsets.all(12),
                                                  child: Center(
                                                      child: PackImage(
                                                          d.book,
                                                          units[current.unitNo -
                                                              1]['img'],
                                                          size: 114))),
                                            Padding(
                                                padding:
                                                    const EdgeInsets.all(16),
                                                child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .stretch,
                                                    children: [
                                                      Text(
                                                          'الوحدة ${arNum(current.unitNo)}',
                                                          style: TextStyle(
                                                              color: scheme
                                                                  .primary,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .bold)),
                                                      Text(current.ar,
                                                          style: const TextStyle(
                                                              fontSize: 24,
                                                              height: 1.55,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .bold)),
                                                      const SizedBox(height: 6),
                                                      Text(
                                                          town
                                                              ? 'سأختار المكان المناسب لشراء الخبز أو الدواء أو استعارة كتاب'
                                                              : switch (lesson?[
                                                                  'kind']) {
                                                                  'grammar' =>
                                                                    'سأستخدم القاعدة في جملة جديدة.',
                                                                  'vocab' =>
                                                                    'سأربط الكلمات بمعانيها وأختار الكلمة المناسبة للجملة.',
                                                                  'story' ||
                                                                  'reading' =>
                                                                    'سأقرأ النص وأحدّد فكرته الرئيسية.',
                                                                  'listen' =>
                                                                    'سأستمع إلى النص وأستخرج منه المعلومات المطلوبة.',
                                                                  'writing' =>
                                                                    'سأرتّب الكلمات وأكتب جملة واضحة.',
                                                                  'dialogue' =>
                                                                    'سأختار الردّ المناسب في المحادثة.',
                                                                  _ =>
                                                                    'سأسترجع ما تعلّمته وأراجع إجاباتي.'
                                                                },
                                                          style: TextStyle(
                                                              color: context
                                                                  .c.text2)),
                                                      const SizedBox(
                                                          height: 16),
                                                      FilledButton.icon(
                                                          onPressed: () => _open(
                                                              context,
                                                              LessonScreen(
                                                                  mode:
                                                                      'lesson',
                                                                  keyId: current
                                                                      .id),
                                                              ref),
                                                          icon: const Icon(Icons
                                                              .play_arrow_rounded),
                                                          label: Text(current
                                                                  .unfinished
                                                              ? LearnerText
                                                                  .resume
                                                              : 'ابدأ الدرس'))
                                                    ]))
                                          ]))
                                else
                                  _TodayCard(
                                    icon: 'icons/ic-map.webp',
                                    title: d.done == d.total
                                        ? 'أكملت الكتاب، ما شاء الله!'
                                        : 'الوحدات المتاحة',
                                    sub: d.done == d.total
                                        ? 'شاهد أختامك في رحلتك'
                                        : 'أدخل مفتاح التفعيل',
                                    color: LearningColors.forest,
                                    foreground: LearningColors.onForest,
                                    onTap: () => _open(
                                        context,
                                        d.done == d.total
                                            ? const JourneyScreen()
                                            : const ActivationScreen(),
                                        ref),
                                  ),
                                const SizedBox(height: 12),
                                Card(
                                    margin: EdgeInsets.zero,
                                    child: ListTile(
                                        leading: Icon(Icons.headphones,
                                            color: scheme.primary),
                                        title: const Text('استمع وكرّر'),
                                        trailing:
                                            const Icon(Icons.chevron_right),
                                        onTap: () => ref
                                            .read(_homeTab.notifier)
                                            .state = 2)),
                                const SizedBox(height: 12),
                                _DailyPractice(
                                    data: d,
                                    open: (page) => _open(context, page, ref)),
                              ],
                              if (tab == 1) ...[
                                Text('مسار التدريب',
                                    style:
                                        Theme.of(context).textTheme.titleLarge),
                                const SizedBox(height: 12),
                                for (final unit in units)
                                  _UnitTile(
                                      key: ValueKey('${d.book}-${unit['id']}'),
                                      book: d.book,
                                      unit: unit,
                                      progress: d.progress,
                                      stamp: d
                                          .stampRows['${d.book}-${unit['id']}'],
                                      open: _open),
                                _StudyBanner(
                                    book: d.book,
                                    onTap: () => _open(context,
                                        StudyScreen(book: d.book), ref)),
                                OutlinedButton.icon(
                                    onPressed: () => _open(context,
                                        PlacementScreen(book: d.book), ref),
                                    icon:
                                        const Icon(Icons.track_changes_rounded),
                                    label: const Text('اختبار البداية')),
                              ],
                              if (tab == 3) ...[
                                Text('تقدّمك',
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineSmall),
                                if (d.done > 0)
                                  Text(
                                      'اجتزت ${arNum(d.done)} من ${arNum(d.total)} درسًا'),
                                if (d.mistakes > 0)
                                  ListTile(
                                      leading: const Icon(Icons.refresh),
                                      title: Text(
                                          'راجع أخطاءك (${arNum(d.mistakes)})'),
                                      onTap: () => _open(
                                          context,
                                          const LessonScreen(mode: 'mistakes'),
                                          ref))
                                else
                                  _DailyPractice(
                                      data: d,
                                      open: (page) =>
                                          _open(context, page, ref)),
                                for (final missed in d.missed.toSet())
                                  Padding(
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 6),
                                      child: Text(missed,
                                          textDirection: RegExp('[a-zA-Z]')
                                                  .hasMatch(missed)
                                              ? TextDirection.ltr
                                              : TextDirection.rtl)),
                                ExpansionTile(
                                    title:
                                        const Text('الأهداف والرحلة والأنشطة'),
                                    children: [
                                      Align(
                                        alignment:
                                            AlignmentDirectional.centerStart,
                                        child: TextButton.icon(
                                          onPressed: () => _open(context,
                                              const GamesScreen(), ref),
                                          icon: const Icon(
                                              Icons.sports_esports_outlined),
                                          label: const Text('تدرّب بلعبة'),
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      _DailyGoal(
                                          book: d.book,
                                          open: (page) =>
                                              _open(context, page, ref)),
                                      if (profile != null)
                                        _WeeklyCard(
                                          challenge: profile.weekly,
                                          onPractice: () => _open(
                                              context,
                                              profile.weekly.review
                                                  ? LessonScreen(
                                                      mode: d.due > 0 ||
                                                              d.mistakes == 0
                                                          ? 'review'
                                                          : 'mistakes')
                                                  : d.resume != null
                                                      ? LessonScreen(
                                                          mode: 'lesson',
                                                          keyId: d.resume!.id)
                                                      : const LessonScreen(
                                                          mode: 'review'),
                                              ref),
                                        ),
                                      if (onlineFeaturesConfigured)
                                        TextButton.icon(
                                            onPressed: () => _open(
                                                context,
                                                const CompetitionsScreen(),
                                                ref),
                                            icon: const Icon(
                                                Icons.groups_rounded),
                                            label:
                                                const Text('تحديات الولايات')),
                                      if (profile != null && d.xp > 0)
                                        _Achievements(profile),
                                      ListTile(
                                          title: const Text('رحلتي في السودان'),
                                          leading:
                                              const Icon(Icons.map_outlined),
                                          onTap: () => _open(
                                              context,
                                              JourneyScreen(book: d.book),
                                              ref)),
                                    ]),
                                const SizedBox(height: 16),
                                OutlinedButton.icon(
                                  onPressed: () => _open(
                                      context, const SummaryScreen(), ref),
                                  icon:
                                      const Icon(Icons.family_restroom_rounded),
                                  label: const Text('ملخص الأسبوع لولي الأمر'),
                                ),
                                const SizedBox(height: 16),
                                const CreditBlock(),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                )));
  }
}

class _WeeklyCard extends StatelessWidget {
  final WeeklyChallenge challenge;
  final VoidCallback onPractice;
  const _WeeklyCard({required this.challenge, required this.onPractice});

  @override
  Widget build(BuildContext context) => Card(
        color: studioSoft(context),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('تحدّي الأسبوع · ${challenge.title}',
                style: Theme.of(context).textTheme.titleLarge),
            Text(challenge.description),
            const SizedBox(height: 8),
            LinearProgressIndicator(
                value: (challenge.done / challenge.goal).clamp(0, 1).toDouble(),
                semanticsLabel: 'تقدّم تحدّي الأسبوع',
                backgroundColor: Theme.of(context).colorScheme.outlineVariant),
            Text('${arNum(challenge.done)} من ${arNum(challenge.goal)}'),
            if (challenge.done >= challenge.goal)
              const Text('أكملت تحدّي الأسبوع')
            else
              Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton(
                      onPressed: onPractice,
                      child: const Text('تابع التحدّي'))),
          ]),
        ),
      );
}

class _Achievements extends StatelessWidget {
  final LearningProfile profile;
  const _Achievements(this.profile);

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('مستواك · ${profile.mastery}',
                style: Theme.of(context).textTheme.titleLarge),
            Text(
                '${arNum(profile.mastered)} دروس بنتيجة ٩٠٪ فأعلى · ${arNum(profile.xp)} نقطة خبرة'),
            if (profile.next case final int next) ...[
              const SizedBox(height: 8),
              LinearProgressIndicator(
                  value: (profile.mastered / next).clamp(0, 1).toDouble(),
                  semanticsLabel: 'التقدّم نحو مستوى الإتقان التالي',
                  backgroundColor:
                      Theme.of(context).colorScheme.outlineVariant),
              Text('المستوى التالي عند إتقان ${arNum(next)} درساً.'),
            ],
            const SizedBox(height: 8),
            Text(
                'رقمك الشخصي: ${arNum(profile.record)} إجابات صحيحة في أسئلة مختلفة في يوم واحد.'),
            const SizedBox(height: 8),
            ExpansionTile(title: const Text('شاراتك'), children: [
              for (final badge in profile.badges)
                ListTile(
                    leading: Text(badge.icon,
                        style: Theme.of(context).textTheme.titleLarge),
                    title: Text(badge.title),
                    subtitle: Text(badge.description),
                    trailing: Icon(
                        badge.earned
                            ? Icons.check_circle_rounded
                            : Icons.circle_outlined,
                        semanticLabel:
                            badge.earned ? 'أنجزتها' : 'لسه قدّامك')),
            ]),
          ]),
        ),
      );
}

final _goalProvider = FutureProvider.autoDispose.family<
    ({int correct, int target, String? lessonId, String? title}),
    String>((ref, book) async {
  ref.watch(refreshProvider);
  final services = ref.watch(servicesProvider);
  final today = services.engine.today;
  final attempts =
      await services.store.events(sinceDay: today, kinds: {'item_correct'});
  final correct = attempts.where((event) => event.day == today).length;
  final target =
      int.tryParse(await services.db.get('daily_correct_goal') ?? '') ?? 5;
  for (final id in await services.store.mistakeIds()) {
    final item = services.packs.content.itemFind(id);
    if (item == null || !item.lessonId.startsWith('$book-')) continue;
    final lesson = services.packs.content.parseLessonId(item.lessonId);
    if (lesson == null || !services.canOpenUnit(lesson.unit.no)) continue;
    return (
      correct: correct,
      target: target,
      lessonId: item.lessonId,
      title: item.lesson['title_ar'] as String
    );
  }
  return (correct: correct, target: target, lessonId: null, title: null);
});

class _DailyGoal extends ConsumerWidget {
  final String book;
  final ValueChanged<Widget> open;
  const _DailyGoal({required this.book, required this.open});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goal = ref.watch(_goalProvider(book)).asData?.value;
    if (goal == null) return const SizedBox.shrink();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('هدف اليوم', style: Theme.of(context).textTheme.titleLarge),
          const Text('إجابات صحيحة من أول محاولة في أسئلة مختلفة'),
          Text(
              '${arNum(goal.correct)} من ${arNum(goal.target)}${goal.correct >= goal.target ? ' · وصلت لهدفك' : ''}'),
          LinearProgressIndicator(
              value: (goal.correct / goal.target).clamp(0.0, 1.0),
              semanticsLabel: 'تقدم هدف اليوم',
              backgroundColor: context.c.surface3),
          Wrap(spacing: 6, children: [
            for (final target in [5, 10, 15])
              ChoiceChip(
                label: Text('${arNum(target)} أسئلة'),
                selected: goal.target == target,
                onSelected: (_) async {
                  await ref
                      .read(servicesProvider)
                      .db
                      .set('daily_correct_goal', target.toString());
                  if (context.mounted) ref.invalidate(_goalProvider(book));
                },
              ),
          ]),
          if (goal.lessonId != null)
            TextButton(
              onPressed: () =>
                  open(LessonScreen(mode: 'warmup', keyId: goal.lessonId!)),
              child: Text('تدريب مركّز · ${goal.title}'),
            ),
        ]),
      ),
    );
  }
}

class _DailyPractice extends ConsumerWidget {
  final _HomeData data;
  final ValueChanged<Widget> open;
  const _DailyPractice({required this.data, required this.open});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    var title = 'مراجعة اليوم';
    var detail = data.due > 0
        ? '${arNum(data.due.clamp(0, 12))} كلمات وأسئلة'
        : 'جولة قصيرة من الوحدة الحالية';
    Widget page = const LessonScreen(mode: 'review');
    if (data.mistakes > 0) {
      title = 'راجع أخطاءك';
      detail = 'جرّب مرة ثانية أسئلة من دفتر الأخطاء';
      page = const LessonScreen(mode: 'mistakes');
    } else if (data.due == 0 && data.done > 0) {
      final today = DateTime.parse(
          '${ref.read(servicesProvider).engine.today}T00:00:00Z');
      final dayOfYear = today.difference(DateTime.utc(today.year)).inDays;
      title = 'تدريب اليوم';
      detail = 'استمع واختبر فهمك من دليل المنهج';
      page = StudyScreen(
          book: data.book,
          initialUnit: data.book == 'smile2' ? dayOfYear % 8 : 0);
    }
    return Card(
        margin: EdgeInsets.zero,
        child: ListTile(
            leading: Icon(Icons.history_rounded,
                color: Theme.of(context).colorScheme.primary),
            title: Text(title),
            subtitle: Text(detail),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => open(page)));
  }
}

class _StudyBanner extends StatelessWidget {
  final String book;
  final VoidCallback onTap;
  const _StudyBanner({required this.book, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final number = 7 + ContentIndex.bookIds.indexOf(book);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      color: const Color(0xFF173B35),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('SMILE $number',
                        textDirection: TextDirection.ltr,
                        style: en(context, size: 16)
                            .copyWith(color: const Color(0xFFD9F36F))),
                    const Text('دليل المنهج',
                        style: TextStyle(
                            color: Color(0xFFF7F5EC),
                            fontWeight: FontWeight.w700,
                            fontSize: 23)),
                    const Text('فهرس الكتاب ودرس تجريبي ←',
                        style: TextStyle(color: Color(0xFFF7F5EC))),
                  ]),
            ),
            Flexible(
                child: Image.asset('assets/field/river.webp',
                    width: 164, excludeFromSemantics: true)),
          ]),
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  final String text;
  final Color color;
  const _Notice(this.text, {required this.color});
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            color: color, borderRadius: BorderRadius.circular(12)),
        child: Text(text),
      );
}

class _TodayCard extends StatelessWidget {
  final String icon, title, sub;
  final Color color;
  final VoidCallback onTap;
  final Color? foreground;

  const _TodayCard(
      {required this.icon,
      required this.title,
      required this.sub,
      required this.color,
      this.foreground,
      required this.onTap});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Material(
          color: color,
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 96),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(children: [
                  if (icon.startsWith('assets/'))
                    Image.asset(icon,
                        width: 66, height: 60, excludeFromSemantics: true)
                  else
                    CommonImage(icon, size: 56),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleLarge
                                  ?.copyWith(color: foreground)),
                          Text(sub,
                              style: TextStyle(
                                  color: foreground ?? context.c.text2)),
                        ]),
                  ),
                  Icon(Icons.arrow_forward_rounded, color: foreground),
                ]),
              ),
            ),
          ),
        ),
      );
}

class _BookTabs extends ConsumerWidget {
  final String current;
  final ValueChanged<String> onPick;
  final VoidCallback onDownload;
  const _BookTabs(
      {required this.current, required this.onPick, required this.onDownload});
  static const titles = {
    'smile1': 'الأول المتوسط',
    'smile2': 'الثاني المتوسط',
    'smile3': 'الثالث المتوسط'
  };
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(servicesProvider);
    return OutlinedButton.icon(
        icon: const Icon(Icons.expand_more_rounded),
        label: Text('الصف ${titles[current]}'),
        onPressed: () => showModalBottomSheet<void>(
            context: context,
            useSafeArea: true,
            builder: (sheet) => SafeArea(
                    child: ListView(shrinkWrap: true, children: [
                  for (final id in ContentIndex.bookIds)
                    ListTile(
                        selected: current == id,
                        leading: Icon(current == id
                            ? Icons.check_circle
                            : Icons.school_outlined),
                        title: Text(titles[id]!),
                        onTap: () {
                          Navigator.pop(sheet);
                          if (s.packs.hasBook(id)) {
                            onPick(id);
                          } else {
                            onDownload();
                          }
                        })
                ]))));
  }
}

class _BookChoice extends StatelessWidget {
  final String title;
  final int index;
  final bool selected, available;
  final VoidCallback onTap;
  const _BookChoice(
      {required this.title,
      required this.index,
      required this.selected,
      required this.available,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    final number = index + 7;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final color = dark
        ? Theme.of(context).colorScheme.onSurface
        : LearningColors.gradeText[index];
    final radius = BorderRadius.circular(14);
    final art = Image.asset('assets/field/grade-$number.webp',
        width: 48, height: 36, excludeFromSemantics: true, cacheWidth: 120);
    final label = Column(mainAxisSize: MainAxisSize.min, children: [
      Text(title,
          textAlign: TextAlign.center,
          style: TextStyle(
              color: color,
              fontSize: 14,
              height: 1.4,
              fontWeight: FontWeight.w600)),
      Text('SMILE $number',
          textDirection: TextDirection.ltr,
          style: en(context, size: 12).copyWith(color: color)),
    ]);
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: dark
            ? Theme.of(context).colorScheme.surface
            : LearningColors.gradeSurfaces[index],
        shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: BorderSide(
                color: selected ? color : Colors.transparent, width: 2)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
            child: Row(children: [
              art,
              Expanded(child: label),
              Icon(
                  available
                      ? Icons.arrow_forward_rounded
                      : Icons.download_outlined,
                  color: color)
            ]),
          ),
        ),
      ),
    );
  }
}

class _UnitTile extends ConsumerWidget {
  final String book;
  final Map<String, dynamic> unit;
  final Map<String, int> progress;
  final StampRow? stamp;
  final void Function(BuildContext, Widget, WidgetRef) open;
  const _UnitTile(
      {super.key,
      required this.book,
      required this.unit,
      required this.progress,
      required this.stamp,
      required this.open});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(servicesProvider);
    final no = int.parse((unit['id'] as String).substring(1));
    final key = '$book-${unit['id']}';
    final unlocked = s.canOpenUnit(no) && s.packs.content.hasUnitItems(key);
    final lessons = ContentIndex.lessonsSorted(unit);
    final passed =
        lessons.where((l) => lessonPassed(progress['$key-${l['id']}'])).length;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        key: PageStorageKey(key),
        initiallyExpanded: false,
        leading: MediaQuery.textScalerOf(context).scale(16) > 20
            ? null
            : PackImage(book, unit['img'] as String?, size: 52),
        title: Text('الوحدة ${arNum(no)} · ${unit['title_ar']}',
            style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle:
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(unit['title_en'] as String,
              textDirection: TextDirection.ltr, style: en(context, size: 14)),
          if (!unlocked)
            Text(s.strings.s('MC_LOCKED'),
                style: TextStyle(color: context.c.text2)),
          if (unlocked && no <= s.strings.freeUnits && !s.license.active)
            Text(s.strings.s('MC_FREE_BADGE'),
                style: TextStyle(color: context.c.success)),
          if (unlocked) Text('  ${arNum(passed)}/${arNum(lessons.length)}'),
        ]),
        children: [
          if (!unlocked)
            ListTile(
              leading: const Icon(Icons.lock_rounded),
              title: Text(s.strings.lockedUnit),
              onTap: () => open(context, const ActivationScreen(), ref),
            )
          else ...[
            for (final l in lessons)
              _LessonRow(
                  book: book,
                  unitKey: key,
                  lesson: l,
                  score: progress['$key-${l['id']}'],
                  open: open),
            ListTile(
              minTileHeight: 56,
              leading: CommonImage(
                  stamp != null
                      ? 'stamps/stamp-star.webp'
                      : 'stamps/stamp-frame.webp',
                  size: 32),
              title: Text(
                  'تحدي الوحدة${stamp != null ? ' · الختم معك ✓' : (passed == lessons.length ? ' · مفتوح الآن' : ' · بعد إكمال الدروس')}'),
              onTap: () => open(context, ChallengeScreen(unitKey: key), ref),
            ),
            ListTile(
              minTileHeight: 56,
              leading: const Icon(Icons.quiz_outlined),
              title: const Text('امتحان تدريب'),
              onTap: () =>
                  open(context, LessonScreen(mode: 'exam', keyId: key), ref),
            ),
            ListTile(
              minTileHeight: 56,
              leading: const Icon(Icons.description_rounded),
              title: const Text('ورقة امتحان الوحدة'),
              onTap: () => open(context, ExamScreen(unitKey: key), ref),
            ),
          ],
        ],
      ),
    );
  }
}

class _LessonRow extends StatelessWidget {
  final String book, unitKey;
  final Map<String, dynamic> lesson;
  final int? score;
  final void Function(BuildContext, Widget, WidgetRef) open;
  const _LessonRow(
      {required this.book,
      required this.unitKey,
      required this.lesson,
      required this.score,
      required this.open});
  static const kinds = {
    'vocab': 'كلمات',
    'grammar': 'قاعدة',
    'story': 'قصة',
    'dialogue': 'حوار',
    'listen': 'استماع',
    'writing': 'كتابة',
    'review': 'مراجعة',
    'practice': 'تدريب'
  };
  @override
  Widget build(BuildContext context) => Consumer(
        builder: (context, ref, _) => ListTile(
          minTileHeight: 60,
          leading: Icon(
              lessonPassed(score)
                  ? Icons.check_circle_rounded
                  : (score != null
                      ? Icons.replay_rounded
                      : Icons.circle_outlined),
              color: lessonPassed(score) ? context.c.success : context.c.text2),
          title: Text(lesson['title_ar'] as String),
          subtitle: Text(lesson['title_en'] as String,
              textDirection: TextDirection.ltr, style: en(context, size: 14)),
          trailing: MediaQuery.textScalerOf(context).scale(16) > 20
              ? null
              : score != null
                  ? (lessonPassed(score)
                      ? Stars(starsFor(score), size: 20)
                      : Text('${arNum(score!)}%'))
                  : Text(kinds[lesson['kind']] ?? 'تدريب',
                      style: TextStyle(color: context.c.text2)),
          onTap: () => open(
              context,
              LessonScreen(mode: 'lesson', keyId: '$unitKey-${lesson['id']}'),
              ref),
        ),
      );
}
