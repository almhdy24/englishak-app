import 'package:englishak_core/englishak_core.dart' show arDate;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config.dart';
import '../../core/progress_sync.dart';
import '../../core/services.dart';

class SyncScreen extends ConsumerStatefulWidget {
  const SyncScreen({super.key});

  @override
  ConsumerState<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends ConsumerState<SyncScreen> {
  final _code = TextEditingController();
  late final _services = ref.read(servicesProvider);
  late final _sync = ProgressSync(_services.db, _services.store);
  bool? _linked;
  bool _busy = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _sync.linked().then((value) {
      if (mounted) setState(() => _linked = value);
    });
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _run(Future<String> Function() action) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final status = await action();
      if (mounted) {
        bumpRefresh(ref);
        setState(() => _message = status);
      }
    } on SyncError catch (error) {
      if (mounted) setState(() => _message = error.message);
    } catch (_) {
      if (mounted) setState(() => _message = 'تعذّر حفظ الربط على الجهاز.');
    } finally {
      final linked = await _sync.linked();
      if (mounted) {
        setState(() {
          _linked = linked;
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('مزامنة التقدم')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          Text(_linked == true ? 'الجهاز مرتبط' : 'اربط حسابك بجهازك', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 8),
          const Text('تنقل المزامنة أفضل درجة لكل درس. دفتر الأخطاء والتسجيلات وتفاصيل إجاباتك تبقى على الجهاز.'),
          if (_linked == null)
            const LinearProgressIndicator()
          else ...[
            if (_linked == true) ...[
              FilledButton.icon(
                onPressed: _busy
                    ? null
                    : () => _run(() async {
                          await _sync.exchange();
                          return 'تزامنت أفضل نتائج الدروس.';
                        }),
                icon: const Icon(Icons.sync_rounded),
                label: const Text('زامن الآن'),
              ),
              OutlinedButton(
                onPressed: _busy
                    ? null
                    : () => _run(() async {
                          final key = await _sync.recoverLicense();
                          final error = await _services.license.activate(key);
                          if (error != null) throw SyncError(error);
                          await _services.reloadContent();
                          return 'تم استعادة الاشتراك حتى ${arDate(_services.license.license!.expires)}.';
                        }),
                child: const Text('استعد اشتراكك'),
              ),
              OutlinedButton(
                onPressed: _busy
                    ? null
                    : () => _run(() async {
                          await _sync.unlink();
                          return 'تم إيقاف المزامنة. النتائج المحفوظة باقية.';
                        }),
                child: const Text('افصل الجهاز'),
              ),
            ],
            const SizedBox(height: 16),
            Text(_linked == true ? 'تجديد الربط' : 'رمز الربط'),
            const Text('أنشئ رمزاً من صفحة «مزامنة التقدم» في حسابك. اربط الجهاز بحساب طالب واحد.'),
            if (!isPlay)
              TextButton(
                onPressed: () => launchUrl(Uri.parse('$siteUrl/connect.php'), mode: LaunchMode.externalApplication),
                child: const Text('افتح صفحة الربط'),
              ),
            TextField(
              controller: _code,
              enabled: !_busy,
              textDirection: TextDirection.ltr,
              autocorrect: false,
              enableSuggestions: false,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'رمز الربط', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 8),
            FilledButton.tonal(
              onPressed: _busy
                  ? null
                  : () {
                      final code = _code.text;
                      if (!RegExp(r'^EAKP\.[0-9a-f]{40}$').hasMatch(code.trim())) {
                        setState(() => _message = 'الصق الرمز كاملاً كما ظهر في حسابك.');
                        return;
                      }
                      _run(() async {
                        await _sync.pair(code);
                        if (mounted) _code.clear();
                        await _sync.exchange();
                        return 'ارتبط الجهاز وتزامنت أفضل نتائج الدروس.';
                      });
                    },
              child: const Text('اربط وابدأ المزامنة'),
            ),
          ],
          if (_busy) const LinearProgressIndicator(),
          if (_message != null) Semantics(liveRegion: true, child: Text(_message!)),
        ]),
      );
}
