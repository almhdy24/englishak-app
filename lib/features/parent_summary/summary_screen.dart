import 'package:englishak_core/englishak_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/services.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

/// Weekly summary for a parent, generated locally (no account, no server). Counts only.
class SummaryScreen extends ConsumerWidget {
  const SummaryScreen({super.key});
  static const _days = ['السبت', 'الأحد', 'الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة'];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(servicesProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('ملخص الأسبوع لولي الأمر')),
      body: FutureBuilder(
        future: Future.wait([s.engine.weeklySummary(), s.learnerName(), s.store.progressRows()]),
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final sum = snap.data![0] as WeeklySummary;
          final name = displayName(snap.data![1] as String).isEmpty ? 'الطالب' : displayName(snap.data![1] as String);
          final text = sum.shareText(name);
          final start = DateTime.utc(
              int.parse(sum.week.weekStart.substring(0, 4)), int.parse(sum.week.weekStart.substring(5, 7)), int.parse(sum.week.weekStart.substring(8)));
          final recent = (snap.data![2] as List<ProgressRow>)
              .where((row) =>
                  row.best >= lessonPassScore &&
                  row.lastAt > 0 &&
                  todayKey(DateTime.fromMillisecondsSinceEpoch(row.lastAt, isUtc: true)).compareTo(sum.week.weekStart) >= 0)
              .toList()
            ..sort((a, b) => b.lastAt.compareTo(a.lastAt));
          final details = recent.take(8).map((row) => (row.best, s.packs.content.parseLessonId(row.lessonId)?.lesson['title_ar'] as String?)).toList();
          final access = s.license.ownActive ? 'الاشتراك ساري حتى ${arDate(s.license.license!.expires)}.' : 'لا يوجد اشتراك مدفوع مفعّل على هذا الجهاز.';
          return ListView(padding: const EdgeInsets.all(16), children: [
            Text('أسبوع $name', style: Theme.of(context).textTheme.headlineSmall),
            Text('الأسبوع من ${arDate(start.add(const Duration(hours: 10)))}. الملخص يُحسب على هذا الجهاز فقط.', style: TextStyle(color: context.c.text2)),
            const SizedBox(height: 12),
            Row(children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Builder(builder: (context) {
                    final d = dayKey(start.add(Duration(days: i)));
                    final on = sum.week.practised.contains(d);
                    return Container(
                      margin: const EdgeInsets.all(2),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(color: on ? context.c.success : context.c.surface2, borderRadius: BorderRadius.circular(8)),
                      child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(_days[i],
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 15, color: on ? Theme.of(context).colorScheme.onSecondary : context.c.text2))),
                    );
                  }),
                ),
            ]),
            const SizedBox(height: 12),
            Text('• أيام التدريب: ${arNum(sum.week.days)} من ٧ (الهدف ${arNum(sum.week.goal)})${sum.week.met ? ' ✓' : ''}'),
            Text('• دروس اجتازها هذا الأسبوع: ${arNum(sum.lessonsPassed)}'),
            Text('• أختام الوحدات: ${arNum(sum.stampsTotal)}${sum.stampsNew > 0 ? ' (جديد: ${arNum(sum.stampsNew)})' : ''}'),
            Text('• إجابات تدريب: ${arNum(sum.answers)}'),
            if (details.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text('آخر الدروس المجتازة التي تدرب عليها هذا الأسبوع', style: TextStyle(fontWeight: FontWeight.w700)),
              for (final (best, title) in details)
                if (title != null) ListTile(title: Text(title), trailing: Text('${arNum(best)}٪')),
            ],
            const SizedBox(height: 8),
            Text(access),
            if (sum.strong.isNotEmpty) ...[
              const SizedBox(height: 10),
              const Text('نقاط القوة', style: TextStyle(fontWeight: FontWeight.w700)),
              for (final t in sum.strong) Text('${t.titleAr} (${t.unitAr}) · ${arNum(t.accuracy)}٪'),
            ],
            if (sum.weak.isNotEmpty) ...[
              const SizedBox(height: 10),
              const Text('يحتاج مراجعة', style: TextStyle(fontWeight: FontWeight.w700)),
              for (final t in sum.weak) Text('${t.titleAr} (${t.unitAr}) · ${arNum(t.accuracy)}٪'),
              Text('الأسئلة الصعبة تظهر تلقائياً في «مراجعة اليوم» و«دفتر الأخطاء».', style: TextStyle(color: context.c.text2, fontSize: 15)),
            ],
            if (sum.strong.isEmpty && sum.weak.isEmpty)
              Text('لا توجد إجابات كافية هذا الأسبوع لتحديد نقاط القوة والضعف.', style: TextStyle(color: context.c.text2)),
            const SizedBox(height: 12),
            Container(padding: const EdgeInsets.all(12), color: context.c.primaryC, child: const Text('اقتراح: ١٠ دقائق يومياً أفضل من ساعة مرة في الأسبوع.')),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(text)}'), mode: LaunchMode.externalApplication),
              icon: const Icon(Icons.chat_rounded),
              label: const Text('مشاركة على واتساب'),
              style: FilledButton.styleFrom(backgroundColor: context.c.success),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(onPressed: () => Share.share(text), icon: const Icon(Icons.share_rounded), label: const Text('مشاركة بطريقة أخرى')),
            const SizedBox(height: 16),
            const CreditBlock(),
          ]);
        },
      ),
    );
  }
}
