import 'package:englishak_core/englishak_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config.dart';
import '../../core/services.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../activation/activation_screen.dart';
import '../downloads/downloads_screen.dart';
import '../parent_summary/summary_screen.dart';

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
    s.learnerName().then((n) => _name.text = n);
  }

  void _go(Widget w) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => w)).then((_) {
        bumpRefresh(ref);
        setState(() {});
      });

  @override
  Widget build(BuildContext context) {
    final lic = s.license.license;
    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات وعن التطبيق')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(
          controller: _name,
          decoration: const InputDecoration(labelText: 'اسم الطالب (يظهر في ملخص ولي الأمر فقط، ويبقى في الجهاز)', border: OutlineInputBorder()),
          onChanged: (v) => s.db.set('learner_name', v.trim()),
        ),
        const SizedBox(height: 8),
        ListTile(
          minTileHeight: 56,
          leading: const Icon(Icons.vpn_key_rounded),
          title: const Text('مفتاح التفعيل'),
          subtitle: Text(switch (s.license.status) {
            LicenseStatus.valid => 'ساري حتى ${arDate(lic!.expires)}',
            LicenseStatus.expired => 'منتهي',
            LicenseStatus.clockTampered => 'متوقف مؤقتاً: تاريخ الجهاز غير صحيح',
            _ =>
              s.license.promoActive ? 'مجاني بالكامل حتى ${arDate(s.license.promoUntil!)} (فترة الإطلاق)' : 'الوحدة الأولى مجانية · أدخل مفتاحاً لفتح الباقي',
          }),
          onTap: () => _go(const ActivationScreen()),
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
        for (final k in ['tagline', 'content_origin', 'audio', 'images', 'disclaimer']) Text('• ${s.strings.claims[k] ?? ''}'),
        const SizedBox(height: 12),
        Text('الخصوصية', style: Theme.of(context).textTheme.titleMedium),
        const Text('• كل تقدمك محفوظ في هذا الجهاز فقط. لا حساب مطلوب.\n'
            '• لا إعلانات، ولا أدوات تتبع، ولا معرّف إعلاني، ولا لوحة شرف عامة، ولا محادثة.\n'
            '• تسجيل الصوت اختياري ويبقى في الجهاز ولا يُرفع أبداً.\n'
            '• الاتصال بالإنترنت فقط عند تحميل كتاب أو تحديث تطلبه أنت.'),
        if (onlineFeaturesConfigured && !isPlay) // play flavor: no website mention in-app; the policy URL is in the store listing
          Text('سياسة الخصوصية الكاملة: $siteUrl/privacy.php', textDirection: TextDirection.ltr, style: TextStyle(color: context.c.text2, fontSize: 15)),
        const SizedBox(height: 12),
        if (!isPlay) const SupportBlock(),
        const SizedBox(height: 12),
        const CreditBlock(),
        const SizedBox(height: 8),
        Center(child: Text('الإصدار $appBuild · ${flavor.name}', textDirection: TextDirection.ltr, style: TextStyle(color: context.c.text2, fontSize: 15))),
      ]),
    );
  }
}
