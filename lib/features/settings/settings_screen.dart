import 'package:englishak_core/englishak_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config.dart';
import '../../core/feedback.dart';
import '../../core/services.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../activation/activation_screen.dart';
import '../downloads/downloads_screen.dart';
import '../parent_summary/summary_screen.dart';
import 'sync_screen.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});
  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late final AppServices s = ref.read(servicesProvider);
  final _name = TextEditingController();

  @override
  void initState() {
    super.initState();
    s.learnerName().then((n) {
      if (mounted) _name.text = n;
    });
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _go(Widget w) => Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => w))
          .then((_) {
        if (!mounted) return;
        bumpRefresh(ref);
        setState(() {});
      });

  @override
  Widget build(BuildContext context) {
    final lic = s.license.license;
    final effects = ref.watch(feedbackProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات وعن التطبيق')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('المظهر', style: Theme.of(context).textTheme.titleLarge),
        Wrap(spacing: 8, children: [
          for (final mode in ThemeMode.values)
            ChoiceChip(
                label: Text(switch (mode) {
                  ThemeMode.system => 'حسب الجهاز',
                  ThemeMode.light => 'فاتح',
                  ThemeMode.dark => 'داكن'
                }),
                selected: ref.watch(themeModeProvider) == mode,
                onSelected: (_) => selectMode(ref, mode))
        ]),
        const SizedBox(height: 16),
        TextField(
          controller: _name,
          decoration: const InputDecoration(
              labelText: 'اسم الطالب (اختياري)', border: OutlineInputBorder()),
          onChanged: (v) => s.db.set('learner_name', v.trim()),
        ),
        const SizedBox(height: 8),
        const ListTile(
          leading: Icon(Icons.speed_rounded),
          title: Text('سرعة القراءة الصوتية'),
          subtitle: Text('تُطبّق على المقاطع داخل الدروس'),
          trailing: AudioSpeedMenu(),
        ),
        for (final setting in FeedbackSetting.values)
          SwitchListTile(
            value: effects.enabled(setting),
            onChanged: (value) => effects.change(setting, value),
            title: Text(switch (setting) {
              FeedbackSetting.sound => 'مؤثرات التمرين',
              FeedbackSetting.haptic => 'اهتزاز خفيف',
              FeedbackSetting.reduceHints => 'تقليل تلميحات هدهد',
              FeedbackSetting.motion => 'تقليل الحركة والاحتفالات',
            }),
            subtitle: setting == FeedbackSetting.sound
                ? const Text('مستقلة عن صوت النطق والاستماع')
                : null,
          ),
        ListTile(
          minTileHeight: 56,
          leading: const Icon(Icons.vpn_key_rounded),
          title: const Text('مفتاح التفعيل'),
          subtitle: Text(switch (s.license.status) {
            LicenseStatus.valid => 'ساري حتى ${arDate(lic!.expires)}',
            LicenseStatus.expired => 'منتهي',
            LicenseStatus.clockTampered =>
              'متوقف مؤقتاً: تاريخ الجهاز غير صحيح',
            _ => s.license.promoActive
                ? 'مجاني بالكامل حتى ${arDate(s.license.promoUntil!)} (فترة الإطلاق)'
                : 'الوحدة الأولى مجانية · أدخل مفتاحاً لفتح الباقي',
          }),
          onTap: () => _go(const ActivationScreen()),
        ),
        if (onlineFeaturesConfigured)
          ListTile(
            minTileHeight: 56,
            leading: const Icon(Icons.sync_rounded),
            title: const Text('مزامنة التقدم'),
            subtitle: const Text(
                'اربط حسابك لنقل أفضل درجات الدروس بين الموقع والتطبيق'),
            onTap: () => _go(const SyncScreen()),
          ),
        if (onlineFeaturesConfigured)
          ListTile(
              minTileHeight: 56,
              leading: const Icon(Icons.system_update_rounded),
              title: const Text('تحديثات المحتوى'),
              onTap: () => _go(const DownloadsScreen())),
        ListTile(
            minTileHeight: 56,
            leading: const Icon(Icons.family_restroom_rounded),
            title: const Text('ملخص الأسبوع لولي الأمر'),
            onTap: () => _go(const SummaryScreen())),
        const Divider(height: 24),
        Text('عن إنجليزك', style: Theme.of(context).textTheme.titleMedium),
        for (final k in [
          'tagline',
          'content_origin',
          'audio',
          'images',
          'disclaimer'
        ])
          Text('• ${s.strings.claims[k] ?? ''}'),
        const SizedBox(height: 12),
        Text('الخصوصية', style: Theme.of(context).textTheme.titleMedium),
        const Text(
            '• حساب اختياري لمزامنة أفضل نتائج الدروس عند طلبك. بإمكانك الدراسة دون حساب.\n'
            '• لا إعلانات، ولا أدوات تتبع، ولا معرّف إعلاني، ولا ترتيب علني لأسماء الطلاب، ولا محادثة. تحديات الولايات اختيارية وتعرض نتائج الفرق فقط.\n'
            '• تسجيل الصوت اختياري ويبقى في الجهاز ولا يُرفع أبداً.\n'
            '• يتصل التطبيق عند طلب المزامنة أو تنزيل تحديث، وقد يتحقق من توفر وصول مجاني.'),
        if (onlineFeaturesConfigured &&
            !isPlay) // play flavor: no website mention in-app; the policy URL is in the store listing
          Text('سياسة الخصوصية الكاملة: $siteUrl/privacy.php',
              textDirection: TextDirection.ltr,
              style: TextStyle(color: context.c.text2, fontSize: 15)),
        const SizedBox(height: 12),
        if (!isPlay) const SupportBlock(),
        const SizedBox(height: 12),
        Center(
            child: Text('الإصدار $appBuild · ${flavor.name}',
                textDirection: TextDirection.ltr,
                style: TextStyle(color: context.c.text2, fontSize: 15))),
        const CreditBlock(),
      ]),
    );
  }
}
