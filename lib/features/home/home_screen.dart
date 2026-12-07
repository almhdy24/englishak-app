import 'package:englishak_core/englishak_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../activation/activation_screen.dart';
import '../downloads/downloads_screen.dart';
import '../exam/exam_screen.dart';
import '../lesson/challenge_screen.dart';
import '../games/games_screen.dart';
import '../journey/journey_screen.dart';
import '../lesson/lesson_screen.dart';
import '../parent_summary/summary_screen.dart';
import '../settings/settings_screen.dart';

class _HomeData {
  final String book;
  final Map<String, int> progress;
  final int due, mistakes, stamps;
  final WeekProgress week;
  final Map<String, StampRow> stampRows;
  final ({String id, String ar, int unitNo, bool retry})? resume;
  final int done, total;
  const _HomeData(this.book, this.progress, this.due, this.mistakes, this.stamps, this.week, this.stampRows, this.resume, this.done, this.total);
}

final _bookProvider = StateProvider<String?>((ref) => null);

final _homeProvider = FutureProvider.autoDispose<_HomeData>((ref) async {
  ref.watch(refreshProvider);
  final s = ref.watch(servicesProvider);
  final e = s.engine;
  var book = ref.watch(_bookProvider) ?? await e.currentBook() ?? 'smile1';
  if (!s.packs.hasBook(book)) book = 'smile1';
  final progress = await e.progressMap();
  final stamps = await s.store.stamps();
  ({String id, String ar, int unitNo, bool retry})? resume;
  var done = 0, total = 0;
  for (final u in (s.packs.bookMeta[book]!['units'] as List).cast<Map<String, dynamic>>()) {
    final no = int.parse((u['id'] as String).substring(1));
    for (final l in ContentIndex.lessonsSorted(u)) {
      total++;
      final id = '$book-${u['id']}-${l['id']}';
      final sc = progress[id];
      if (lessonPassed(sc)) {
        done++;
      } else if (resume == null && s.canOpenUnit(no) && s.packs.content.hasUnitItems('$book-${u['id']}')) {
        resume = (id: id, ar: l['title_ar'] as String, unitNo: no, retry: sc != null);
      }
    }
  }
  final now = s.license.now();
  return _HomeData(book, progress, await s.store.dueCount(now), await s.store.mistakesCount(), stamps.keys.where((k) => k.startsWith('$book-')).length,
      await e.week(), stamps, resume, done, total);
});

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  void _open(BuildContext context, Widget page, WidgetRef ref) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => page)).then((_) => bumpRefresh(ref));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(servicesProvider);
    final data = ref.watch(_homeProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('إنجليزك', style: TextStyle(fontWeight: FontWeight.w700)),
        actions: [
          IconButton(tooltip: 'رحلتي', icon: const Icon(Icons.map_rounded), onPressed: () => _open(context, const JourneyScreen(), ref)),
          IconButton(tooltip: 'الإعدادات', icon: const Icon(Icons.settings_rounded), onPressed: () => _open(context, const SettingsScreen(), ref)),
        ],
      ),
      body: data.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(s.strings.s('MC_ERR_GENERIC')))),
        data: (d) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            if (s.license.status == LicenseStatus.clockTampered)
              _Notice(
                  'يبدو أن تاريخ الجهاز رجع للخلف. صحّح التاريخ والوقت من إعدادات الجهاز، أو اتصل بالإنترنت مرة واحدة ليتأكد التطبيق من الوقت. تقدمك محفوظ.',
                  color: context.c.rewardC),
            if (s.license.promoActive && !s.license.ownActive)
              _Notice('بمناسبة الإطلاق: إنجليزك مجاني بالكامل حتى ${arDate(s.license.promoUntil!)}. كل الوحدات مفتوحة.', color: context.c.successC),
            // اليوم: ثلاث بطاقات كبيرة فقط
            _TodayCard(
              icon: 'icons/ic-review.webp',
              title: 'مراجعة اليوم',
              sub: d.due > 0 ? '٥ دقائق · ${arNum(d.due > 12 ? 12 : d.due)} أسئلة' : 'ما في مراجعة مستحقة، ممتاز!',
              color: context.c.primaryC,
              onTap: () => _open(context, const LessonScreen(mode: 'review'), ref),
            ),
            if (d.resume != null)
              _TodayCard(
                icon: 'icons/ic-lesson.webp',
                title: d.resume!.retry ? 'أعد الدرس' : (d.done > 0 ? 'كمّل الدرس' : 'ابدأ أول درس'),
                sub: '${d.resume!.ar} · الوحدة ${arNum(d.resume!.unitNo)}',
                color: context.c.rewardC,
                onTap: () => _open(context, LessonScreen(mode: 'lesson', keyId: d.resume!.id), ref),
              )
            else
              _TodayCard(
                icon: 'icons/ic-map.webp',
                title: d.done == d.total ? 'أكملت الكتاب، ما شاء الله!' : 'افتح باقي الوحدات',
                sub: d.done == d.total ? 'شوف أختامك في رحلتك' : 'أدخل مفتاح التفعيل',
                color: context.c.rewardC,
                onTap: () => _open(context, d.done == d.total ? const JourneyScreen() : const ActivationScreen(), ref),
              ),
            _TodayCard(
              icon: 'icons/ic-play.webp',
              title: 'العب لعبة',
              sub: '٦ ألعاب قصيرة من كلماتك',
              color: context.c.successC,
              onTap: () => _open(context, const GamesScreen(), ref),
            ),
            const SizedBox(height: 8),
            _JourneyStrip(book: d.book, stamps: d.stampRows, onTap: () => _open(context, JourneyScreen(book: d.book), ref)),
            const SizedBox(height: 8),
            Row(children: [
              _Mini('${arNum(d.week.days)}/${arNum(d.week.goal)}', 'أيام هذا الأسبوع${d.week.met ? ' ✓' : ''}'),
              _Mini('${arNum(d.done)}/${arNum(d.total)}', 'درساً مجتازاً'),
              _Mini(arNum(d.stamps), 'أختام'),
              _Mini(arNum(d.mistakes), 'دفتر الأخطاء', onTap: () => _open(context, const LessonScreen(mode: 'mistakes'), ref)),
            ]),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => _open(context, const SummaryScreen(), ref),
              icon: const Icon(Icons.family_restroom_rounded),
              label: const Text('ملخص الأسبوع لولي الأمر'),
            ),
            const SizedBox(height: 16),
            _BookTabs(
                current: d.book, onPick: (b) => ref.read(_bookProvider.notifier).state = b, onDownload: () => _open(context, const DownloadsScreen(), ref)),
            const SizedBox(height: 8),
            for (final u in (s.packs.bookMeta[d.book]!['units'] as List).cast<Map<String, dynamic>>())
              _UnitTile(book: d.book, unit: u, progress: d.progress, stamp: d.stampRows['${d.book}-${u['id']}'], open: _open),
            const SizedBox(height: 16),
            const CreditBlock(),
          ],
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
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(12)),
        child: Text(text),
      );
}

class _TodayCard extends StatelessWidget {
  final String icon, title, sub;
  final Color color;
  final VoidCallback onTap;
  const _TodayCard({required this.icon, required this.title, required this.sub, required this.color, required this.onTap});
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
                  CommonImage(icon, size: 56),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(title, style: Theme.of(context).textTheme.titleLarge),
                      Text(sub, style: TextStyle(color: context.c.text2)),
                    ]),
                  ),
                  const Icon(Icons.chevron_left_rounded),
                ]),
              ),
            ),
          ),
        ),
      );
}

class _JourneyStrip extends ConsumerWidget {
  final String book;
  final Map<String, StampRow> stamps;
  final VoidCallback onTap;
  const _JourneyStrip({required this.book, required this.stamps, required this.onTap});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: journeyStops(ref.read(servicesProvider), book),
      builder: (c, snap) {
        final stops = snap.data ?? const [];
        final got = stops.where((st) => stamps.containsKey('$book-${st['unit']}')).length;
        return Semantics(
          button: true,
          label: 'رحلتي عبر السودان: $got من ${stops.length} أختام',
          child: Card(
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('رحلتي عبر السودان', style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Wrap(spacing: 4, runSpacing: 4, children: [
                    for (final st in stops)
                      stamps.containsKey('$book-${st['unit']}')
                          ? CommonImage('stamps/stamp-${st['motif']}.webp', size: 34)
                          : const CommonImage('stamps/stamp-frame.webp', size: 34, opacity: .5),
                  ]),
                ]),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Mini extends StatelessWidget {
  final String value, label;
  final VoidCallback? onTap;
  const _Mini(this.value, this.label, {this.onTap});
  @override
  Widget build(BuildContext context) => Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: Material(
            color: context.c.surface2,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
                child: Column(children: [
                  Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                  Text(label, textAlign: TextAlign.center, style: TextStyle(fontSize: 15, color: context.c.text2)),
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
  const _BookTabs({required this.current, required this.onPick, required this.onDownload});
  static const titles = {'smile1': 'الأول متوسط', 'smile2': 'الثاني متوسط', 'smile3': 'الثالث متوسط'};
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(servicesProvider);
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final b in ContentIndex.bookIds)
        s.packs.hasBook(b)
            ? ChoiceChip(label: Text(titles[b]!), selected: b == current, onSelected: (_) => onPick(b))
            : ActionChip(avatar: const Icon(Icons.download_rounded, size: 18), label: Text(titles[b]!), onPressed: onDownload),
    ]);
  }
}

class _UnitTile extends ConsumerWidget {
  final String book;
  final Map<String, dynamic> unit;
  final Map<String, int> progress;
  final StampRow? stamp;
  final void Function(BuildContext, Widget, WidgetRef) open;
  const _UnitTile({required this.book, required this.unit, required this.progress, required this.stamp, required this.open});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(servicesProvider);
    final no = int.parse((unit['id'] as String).substring(1));
    final key = '$book-${unit['id']}';
    final unlocked = s.canOpenUnit(no) && s.packs.content.hasUnitItems(key);
    final lessons = ContentIndex.lessonsSorted(unit);
    final passed = lessons.where((l) => lessonPassed(progress['$key-${l['id']}'])).length;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        initiallyExpanded: unlocked && passed < lessons.length && passed > 0,
        leading: PackImage(book, unit['img'] as String?, size: 52),
        title: Text('الوحدة ${arNum(no)}: ${unit['title_ar']}', style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Row(children: [
          Text(unit['title_en'] as String, textDirection: TextDirection.ltr, style: en(context, size: 14)),
          const Spacer(),
          if (!unlocked) Text(s.strings.s('MC_LOCKED'), style: TextStyle(color: context.c.text2)),
          if (unlocked && no <= s.strings.freeUnits && !s.license.active) Text(s.strings.s('MC_FREE_BADGE'), style: TextStyle(color: context.c.success)),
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
            for (final l in lessons) _LessonRow(book: book, unitKey: key, lesson: l, score: progress['$key-${l['id']}'], open: open),
            ListTile(
              minTileHeight: 56,
              leading: CommonImage(stamp != null ? 'stamps/stamp-star.webp' : 'stamps/stamp-frame.webp', size: 32),
              title: Text('تحدي الوحدة${stamp != null ? ' · الختم معك ✓' : (passed == lessons.length ? ' · مفتوح الآن' : ' · بعد إكمال الدروس')}'),
              onTap: () => open(context, ChallengeScreen(unitKey: key), ref),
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
  const _LessonRow({required this.book, required this.unitKey, required this.lesson, required this.score, required this.open});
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
          leading: Icon(lessonPassed(score) ? Icons.check_circle_rounded : (score != null ? Icons.replay_rounded : Icons.circle_outlined),
              color: lessonPassed(score) ? context.c.success : context.c.text2),
          title: Text(lesson['title_ar'] as String),
          subtitle: Text(lesson['title_en'] as String, textDirection: TextDirection.ltr, style: en(context, size: 14)),
          trailing: score != null
              ? (lessonPassed(score) ? Stars(starsFor(score), size: 20) : Text('${arNum(score!)}%'))
              : Text(kinds[lesson['kind']] ?? 'تدريب', style: TextStyle(color: context.c.text2)),
          onTap: () => open(context, LessonScreen(mode: 'lesson', keyId: '$unitKey-${lesson['id']}'), ref),
        ),
      );
}
