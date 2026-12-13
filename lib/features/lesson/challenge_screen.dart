import 'package:englishak_core/englishak_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services.dart';
import '../../core/theme.dart';
import '../exam/exam_screen.dart';
import 'lesson_screen.dart';

/// Unit challenge intro (web challenge.php): locked until all lessons pass; optional timer.
class ChallengeScreen extends ConsumerWidget {
  final String unitKey;
  const ChallengeScreen({super.key, required this.unitKey});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(refreshProvider);
    final s = ref.watch(servicesProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('تحدي الوحدة')),
      body: FutureBuilder<UnitState?>(
        future: s.engine.unitState(unitKey),
        builder: (context, snap) {
          final st = snap.data;
          if (st == null) return const Center(child: CircularProgressIndicator());
          void go(Widget w) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => w)).then((_) => bumpRefresh(ref));
          return ListView(padding: const EdgeInsets.all(20), children: [
            Text('الوحدة ${arNum(st.ref.no)}: ${st.ref.unit['title_ar']}', style: Theme.of(context).textTheme.headlineSmall),
            if (st.stamp != null)
              Container(
                margin: const EdgeInsets.symmetric(vertical: 12),
                padding: const EdgeInsets.all(12),
                color: context.c.rewardC,
                child: Text('عندك ختم هذه الوحدة (أفضل نتيجة ${arNum(st.stamp!.best)}٪). تقدر تعيد التحدي لتحسين نتيجتك.'),
              ),
            if (st.challengeOpen) ...[
              const Text('١٤ سؤالاً مثل أسئلة امتحان المدرسة: اختيار، إكمال، ترتيب، وإجابة قصيرة. النجاح من ٧٠٪ ويكسبك ختم الوحدة في رحلتك.'),
              const SizedBox(height: 16),
              FilledButton(onPressed: () => go(LessonScreen(mode: 'challenge', keyId: unitKey)), child: const Text('ابدأ التحدي')),
              const SizedBox(height: 8),
              OutlinedButton(
                  onPressed: () => go(LessonScreen(mode: 'challenge', keyId: unitKey, timer: true)), child: const Text('ابدأ مع مؤقت (١٠ دقائق)')),
              Text('المؤقت للتدريب فقط: يمكنك المتابعة بعد انتهاء الوقت.', style: TextStyle(color: context.c.text2, fontSize: 15)),
            ] else ...[
              Text('يفتح التحدي بعد اجتياز كل دروس الوحدة (٦٠٪ فأكثر). أنجزت ${arNum(st.passed)} من ${arNum(st.total)}.'),
              for (final l in ContentIndex.lessonsSorted(st.ref.unit))
                ListTile(
                  minTileHeight: 56,
                  leading: Icon(st.unpassed.contains(l['id']) ? Icons.circle_outlined : Icons.check_circle_rounded,
                      color: st.unpassed.contains(l['id']) ? null : context.c.success),
                  title: Text(l['title_ar'] as String),
                  onTap: () => go(LessonScreen(mode: 'lesson', keyId: '$unitKey-${l['id']}')),
                ),
            ],
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => go(LessonScreen(mode: 'exam', keyId: unitKey)),
              icon: const Icon(Icons.quiz_outlined),
              label: const Text('امتحان تدريب'),
            ),
            OutlinedButton.icon(
                onPressed: () => go(ExamScreen(unitKey: unitKey)),
                icon: const Icon(Icons.description_rounded),
                label: const Text('ورقة امتحان الوحدة')),
          ]);
        },
      ),
    );
  }
}
