import 'package:englishak_core/englishak_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config.dart';
import '../../core/services.dart';
import '../../core/theme.dart';
import '../settings/sync_screen.dart';

/// "عندي مفتاح تفعيل": paste the key issued on the website after an approved transfer.
/// (QR scanning was left out: the ML Kit scanner ships Google telemetry, against the no-trackers rule.)
/// The `play` flavor shows NO payment or purchase UI — only a neutral note.
class ActivationScreen extends ConsumerStatefulWidget {
  const ActivationScreen({super.key});
  @override
  ConsumerState<ActivationScreen> createState() => _ActivationScreenState();
}

class _ActivationScreenState extends ConsumerState<ActivationScreen> {
  final _ctrl = TextEditingController();
  String? _msg;
  bool _ok = false, _busy = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _activate(String raw) async {
    if (_busy) return;
    if (raw.trim().isEmpty) {
      setState(() {
        _ok = false;
        _msg = 'الصق مفتاح التفعيل أول.';
      });
      return;
    }
    setState(() {
      _busy = true;
      _msg = null;
    });
    final s = ref.read(servicesProvider);
    String? error;
    try {
      error = await s.license.activate(raw);
      if (error == null) await s.reloadContent();
    } catch (_) {
      error = 'ما قدرنا نفتح الوحدات. جرّب التفعيل تاني.';
    }
    if (!mounted) return;
    bumpRefresh(ref);
    setState(() {
      _busy = false;
      _ok = error == null;
      _msg = error ?? 'التفعيل ساري حتى ${arDate(s.license.license!.expires)}.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(servicesProvider);
    ref.watch(refreshProvider);
    final lic = s.license.license;
    final st = s.license.status;
    return Scaffold(
      appBar: AppBar(title: const Text('مفتاح التفعيل')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (lic != null)
          Card(
            color: st == LicenseStatus.valid ? context.c.successC : context.c.rewardC,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(switch (st) {
                LicenseStatus.valid => 'التفعيل ساري حتى ${arDate(lic.expires)}.',
                LicenseStatus.expired => 'انتهى التفعيل في ${arDate(lic.expires)}. أدخل مفتاحاً جديداً.',
                LicenseStatus.clockTampered =>
                  'تاريخ الجهاز رجع للخلف، فأوقفنا الوحدات المدفوعة مؤقتاً. صحّح التاريخ أو اتصل بالإنترنت مرة واحدة. تقدمك محفوظ.',
                _ => '',
              }),
            ),
          ),
        const Text('الصق مفتاح التفعيل الببدأ بـ EAK1. بعد التفعيل، الدروس بتشتغل من غير نت.'),
        const SizedBox(height: 10),
        TextField(
          controller: _ctrl,
          minLines: 2,
          maxLines: 4,
          enabled: !_busy,
          textDirection: TextDirection.ltr,
          autocorrect: false,
          enableSuggestions: false,
          style: const TextStyle(fontFamily: 'Andika', fontSize: 15),
          decoration: const InputDecoration(border: OutlineInputBorder(), hintText: 'EAK1....'),
        ),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () async {
                final d = await Clipboard.getData(Clipboard.kTextPlain);
                if (mounted && d?.text != null) _ctrl.text = d!.text!;
              },
              icon: const Icon(Icons.content_paste_rounded),
              label: const Text('لصق'),
            ),
          ),
        ]),
        const SizedBox(height: 10),
        FilledButton(onPressed: _busy ? null : () => _activate(_ctrl.text), child: Text(_busy ? 'جاري التحقق...' : 'تفعيل')),
        if (_msg != null)
          Semantics(
            liveRegion: true,
            child: Container(
              margin: const EdgeInsets.only(top: 12),
              padding: const EdgeInsets.all(12),
              color: _ok ? context.c.successC : context.c.errorC,
              child: Text(_msg!, style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
        const SizedBox(height: 20),
        if (onlineFeaturesConfigured)
          TextButton.icon(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SyncScreen())),
            icon: const Icon(Icons.sync_rounded),
            label: const Text('استعد اشتراكك من حسابك'),
          ),
        if (showPaymentUi && onlineFeaturesConfigured)
          TextButton(
            onPressed: () => launchUrl(Uri.parse('$siteUrl/pay.php'), mode: LaunchMode.externalApplication),
            child: const Text('خطوات الاشتراك لولي الأمر'),
          ),
        const SizedBox(height: 8),
        Text('الوحدة الأولى من كل صف متاحة مجاناً.', style: TextStyle(color: context.c.text2)),
      ]),
    );
  }
}
