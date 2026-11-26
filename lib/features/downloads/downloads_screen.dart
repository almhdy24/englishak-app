import 'package:englishak_core/englishak_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config.dart';
import '../../core/downloads.dart';
import '../../core/services.dart';
import '../../core/theme.dart';

/// Download books 2–3 (size shown first, resumable, verified) and apply content updates.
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
  static const titles = {'smile1': 'الأول متوسط', 'smile2': 'الثاني متوسط', 'smile3': 'الثالث متوسط', 'common': 'الملفات المشتركة'};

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
    return Scaffold(
      appBar: AppBar(title: const Text('الكتب والتحديثات')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (allBooksBundled) const Text('هذه النسخة فيها الكتب الثلاثة كاملة، ولا تحتاج تحميل.'),
        if (!onlineFeaturesConfigured) const Text('التحميل غير متاح في هذه النسخة.'),
        if (onlineFeaturesConfigured && loading) const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator())),
        if (onlineFeaturesConfigured && !loading && index == null)
          Text('ما قدرنا نتصل الآن. التطبيق يعمل كاملاً بدون إنترنت؛ جرّب التحميل لاحقاً.', style: TextStyle(color: context.c.text2)),
        if (index != null)
          for (final b in [...ContentIndex.bookIds, 'common'])
            if (index![b] != null) _row(context, index![b]!),
        if (error != null) Container(margin: const EdgeInsets.only(top: 12), padding: const EdgeInsets.all(12), color: context.c.errorC, child: Text(error!)),
        const SizedBox(height: 16),
        Text('الكتب المحمّلة تعمل بدون إنترنت. التحديث لا يمس تقدمك أبداً.', style: TextStyle(color: context.c.text2, fontSize: 14)),
      ]),
    );
  }

  Widget _row(BuildContext context, RemotePack rp) {
    final installed = rp.book == 'common' ? null : dl.installedVersion(rp.book);
    final upToDate = installed == rp.version;
    final isBusy = busy == rp.book;
    if (rp.book == 'common') return const SizedBox.shrink(); // common updates ship with app releases
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(titles[rp.book] ?? rp.book, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
          Text(upToDate ? 'محفوظ على الجهاز ✓' : (installed == null ? 'الحجم: ${_mb(rp.zipBytes)}' : 'تحديث متاح (${_mb(rp.zipBytes)})'),
              style: TextStyle(color: context.c.text2)),
          if (isBusy) ...[const SizedBox(height: 8), LinearProgressIndicator(value: progress), Text('${(progress * 100).round()}٪')],
          if (!upToDate && !isBusy)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: FilledButton(onPressed: busy == null ? () => _get(rp) : null, child: Text(installed == null ? 'تحميل (${_mb(rp.zipBytes)})' : 'تحديث')),
            ),
          if (installed != null && !s.packs.sources[rp.book]!.bundled && !isBusy)
            TextButton(
              onPressed: () async {
                await dl.remove(rp.book);
                await s.reloadContent();
                bumpRefresh(ref);
                setState(() {});
              },
              child: const Text('حذف من الجهاز'),
            ),
        ]),
      ),
    );
  }
}
