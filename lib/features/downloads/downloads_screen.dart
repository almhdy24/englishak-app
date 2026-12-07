import 'package:englishak_core/englishak_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config.dart';
import '../../core/downloads.dart';
import '../../core/services.dart';
import '../../core/theme.dart';

/// Content updates. All three books are bundled; this only fetches newer signed packs
/// (fixes, newly approved journey facts / tips). Size shown first, resumable, verified.
/// "Remove" restores the bundled version. Progress is never touched.
class DownloadsScreen extends ConsumerStatefulWidget {
  const DownloadsScreen({super.key});
  @override
  ConsumerState<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends ConsumerState<DownloadsScreen> {
  late final AppServices s = ref.read(servicesProvider);
  late final PackDownloader dl = PackDownloader(s);
  Map<String, RemotePack>? index;
  bool loading = true;
  String? busy, error;
  double progress = 0;
  static const titles = {'smile1': 'الأول متوسط', 'smile2': 'الثاني متوسط', 'smile3': 'الثالث متوسط', 'common': 'الرحلة والنصائح'};

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final i = await dl.fetchIndex();
    if (mounted) {
      setState(() {
        index = i;
        loading = false;
      });
    }
  }

  Future<void> _get(RemotePack rp) async {
    setState(() {
      busy = rp.book;
      error = null;
      progress = 0;
    });
    final err = await dl.download(rp, onProgress: (a, b) {
      if (mounted) setState(() => progress = b == 0 ? 0 : a / b);
    });
    if (err == null) await s.reloadContent();
    bumpRefresh(ref);
    if (mounted) {
      setState(() {
        busy = null;
        error = err;
      });
    }
  }

  String _mb(int b) => '${(b / 1048576).toStringAsFixed(1)} ميجا';

  @override
  Widget build(BuildContext context) {
    final rows = index == null
        ? const <RemotePack>[]
        : [
            for (final b in [...ContentIndex.bookIds, 'common'])
              if (index![b] != null) index![b]!
          ];
    return Scaffold(
      appBar: AppBar(title: const Text('تحديثات المحتوى')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text('الكتب الثلاثة موجودة كاملة في التطبيق وتعمل بدون إنترنت. هنا تقدر تحمّل تحديثات المحتوى إن وُجدت.'),
        const SizedBox(height: 12),
        if (!onlineFeaturesConfigured) const Text('التحديثات غير متاحة في هذه النسخة.'),
        if (onlineFeaturesConfigured && loading) const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator())),
        if (onlineFeaturesConfigured && !loading && index == null)
          Text('ما قدرنا نتصل الآن. التطبيق يعمل كاملاً بدون إنترنت؛ جرّب لاحقاً.', style: TextStyle(color: context.c.text2)),
        if (index != null && rows.every((rp) => dl.installedVersion(rp.book) == rp.version)) const Text('كل المحتوى محدّث ✓'),
        for (final rp in rows) _row(context, rp),
        if (error != null) Container(margin: const EdgeInsets.only(top: 12), padding: const EdgeInsets.all(12), color: context.c.errorC, child: Text(error!)),
        const SizedBox(height: 16),
        Text('التحديث لا يمس تقدمك أبداً.', style: TextStyle(color: context.c.text2, fontSize: 15)),
      ]),
    );
  }

  Widget _row(BuildContext context, RemotePack rp) {
    final installed = dl.installedVersion(rp.book);
    final upToDate = installed == rp.version;
    final isBusy = busy == rp.book;
    final downloaded = s.packs.sources[rp.book] != null && !s.packs.sources[rp.book]!.bundled;
    if (upToDate && !downloaded) return const SizedBox.shrink(); // bundled and current: nothing to show
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(titles[rp.book] ?? rp.book, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
          Text(upToDate ? 'أحدث نسخة ✓' : 'تحديث متاح (${_mb(rp.zipBytes)})', style: TextStyle(color: context.c.text2)),
          if (isBusy) ...[const SizedBox(height: 8), LinearProgressIndicator(value: progress), Text('${(progress * 100).round()}٪')],
          if (!upToDate && !isBusy)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: FilledButton(onPressed: busy == null ? () => _get(rp) : null, child: Text('تحديث (${_mb(rp.zipBytes)})')),
            ),
          if (downloaded && !isBusy)
            TextButton(
              onPressed: () async {
                await dl.remove(rp.book);
                await s.reloadContent();
                bumpRefresh(ref);
                setState(() {});
              },
              child: const Text('الرجوع للنسخة المدمجة'),
            ),
        ]),
      ),
    );
  }
}
