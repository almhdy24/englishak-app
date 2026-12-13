import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';

import 'config.dart';

/// Microcopy, claims and public config exported from the web (src/microcopy.php, src/claims.php).
class Strings {
  final Map<String, dynamic> mc, claims, config;
  const Strings(this.mc, this.claims, this.config);

  static Future<Strings> load(AssetBundle bundle) async {
    final j = jsonDecode(await bundle.loadString('assets/packs/common/strings.json')) as Map<String, dynamic>;
    return Strings((j['microcopy'] as Map).cast(), (j['claims'] as Map).cast(), (j['config'] as Map).cast());
  }

  String s(String key) => (mc[key] ?? '').toString();
  String okMsg(Random r) {
    final l = (mc['MC_ANSWER_OK'] as List?)?.cast<String>() ?? const ['صح!'];
    return l[r.nextInt(l.length)];
  }

  /// Locked-unit text. The play flavor must not hint at purchasing: key entry only.
  String get lockedUnit => isPlay ? 'أدخل مفتاح التفعيل لفتح هذه الوحدة.' : s('MC_LOCKED_UNIT');

  int get freeUnits => (config['free_units'] as num?)?.toInt() ?? 1;
  int get priceSdg => (config['price_sdg'] as num?)?.toInt() ?? 15000;
  String get periodLabel => (config['period_label'] ?? '3 أشهر').toString();
  String get supportDisplay => (config['support_whatsapp'] ?? '').toString();
  String get supportWa => (config['support_wa'] ?? '').toString();
  String get creditLabel => s('MC_CREDIT_LABEL');
  String get creditName => s('MC_CREDIT_NAME');
  String get creditUrl => s('MC_CREDIT_URL');
}

abstract final class LearnerText {
  static const grade = 'اختر صفّك';
  static const welcome = 'مرحبًا، أنا هدهد. اختر صفّك لنبدأ.';
  static const resume = 'تابع درسك';
  static const audio = 'مراجعة الصوتيات';
  static const home = 'الرئيسية';
  static const lessons = 'دروسي';
  static const review = 'المراجعة';
  static const account = 'حسابي';
  static const listen = 'استمع أولًا، ثم اختر الإجابة.';
  static const hint = 'اقرأ السؤال مرة أخرى وابحث عن الكلمة التي تعلّمتها.';
}
