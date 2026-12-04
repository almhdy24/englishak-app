import 'package:englishak_core/englishak_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config.dart';
import '../../core/services.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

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

  Future<void> _activate(String raw) async {
    setState(() => _busy = true);
    final s = ref.read(servicesProvider);
    final err = await s.license.activate(raw);
    if (err == null) await s.reloadContent();
    bumpRefresh(ref);
    setState(() {
      _busy = false;
      _ok = err == null;
      _msg = err ?? 'تم التفعيل! كل الوحدات مفتوحة حتى ${arDate(s.license.license!.expires)}.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(servicesProvider);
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
                LicenseStatus.expired => 'انتهى التفعيل في ${arDate(lic.expires)}. أدخل مفتاحاً جديداً بعد التجديد.',
                LicenseStatus.clockTampered =>
                  'تاريخ الجهاز رجع للخلف، فأوقفنا الوحدات المدفوعة مؤقتاً. صحّح التاريخ أو اتصل بالإنترنت مرة واحدة. تقدمك محفوظ.',
                _ => '',
              }),
            ),
          ),
        const Text('الصق مفتاح التفعيل كما وصلك على واتساب أو من موقع إنجليزك (يبدأ بـ EAK1).'),
        const SizedBox(height: 10),
        TextField(
          controller: _ctrl,
          minLines: 3,
          maxLines: 6,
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
                if (d?.text != null) _ctrl.text = d!.text!;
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
        if (showPaymentUi) ...[
          Text('كيف أحصل على مفتاح؟', style: Theme.of(context).textTheme.titleMedium),
          Text('١. حوّل ${arNum(s.strings.priceSdg)} جنيه سوداني لمدة ${s.strings.periodLabel} عبر بنكك.\n'
              '٢. ارفع صورة إشعار التحويل في صفحة الاشتراك على موقع إنجليزك.\n'
              '٣. بعد المراجعة يصلك المفتاح على واتساب، أو انسخه من صفحة «مفتاح تطبيق الأندرويد» في الموقع.'),
          if (onlineFeaturesConfigured)
            TextButton(
                onPressed: () => launchUrl(Uri.parse('$siteUrl/pay.php'), mode: LaunchMode.externalApplication),
                child: const Text('فتح صفحة الاشتراك في الموقع')),
          Text(s.strings.s('MC_WAIT_TIME'), style: TextStyle(color: context.c.text2)),
          const SizedBox(height: 8),
          const SupportBlock(),
        ] else
          Text('التفعيل يتم من موقع إنجليزك. إذا عندك مفتاح، الصقه هنا.', style: TextStyle(color: context.c.text2)),
        const SizedBox(height: 16),
        Text('المفتاح يُتحقق منه داخل الجهاز بدون إنترنت. الوحدة الأولى من كل كتاب مجانية دائماً.', style: TextStyle(color: context.c.text2, fontSize: 15)),
      ]),
    );
  }
}
