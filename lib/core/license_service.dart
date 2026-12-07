import 'package:englishak_core/englishak_core.dart';
import 'package:flutter/services.dart';
import 'package:pointycastle/export.dart' show RSAPublicKey;

import 'config.dart';
import 'db.dart';

/// Offline license (RSA-verified) + clock guard, persisted in the kv table.
class LicenseService {
  final AppDb db;
  final RSAPublicKey publicKey;
  License? _license; // the student's own key (pasted)
  License? _promo; // launch-period key published by the website (applied automatically)
  ClockGuard guard = ClockGuard();

  LicenseService(this.db, this.publicKey);

  static Future<RSAPublicKey> loadPublicKey(AssetBundle b) async => parsePublicKeyPem(await b.loadString('assets/keys/app.pub.pem'));

  static int deviceNow() => DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;

  Future<void> load() async {
    final g = await db.getJson('clock_guard');
    if (g != null) guard = ClockGuard.fromJson(g);
    final raw = await db.get('license');
    _license = raw == null ? null : parseLicense(raw, publicKey);
    final promo = await db.get('promo_license');
    _promo = promo == null ? null : parseLicense(promo, publicKey);
    if (_promo != null && !_promo!.isPromo) _promo = null;
    await observeClock();
  }

  /// Call on start and on every app resume.
  Future<void> observeClock() async {
    guard.observe(deviceNow());
    await db.setJson('clock_guard', guard.toJson());
  }

  /// Trusted time from the HTTP Date header of an optional online request.
  Future<void> trustServerTime(DateTime serverUtc) async {
    guard.trustServer(serverUtc.millisecondsSinceEpoch ~/ 1000, deviceNow());
    await db.setJson('clock_guard', guard.toJson());
  }

  License? get license => _license;

  /// Status of the student's own key (what Settings/Activation describe).
  LicenseStatus get status => licenseStatus(_license, guard, deviceNow());
  bool get ownActive => status == LicenseStatus.valid;

  /// Launch period: free full access while the website's signed promo key is valid
  /// (ends by itself at its expiry even offline; removed early when the website stops the offer).
  bool get promoActive => licenseStatus(_promo, guard, deviceNow()) == LicenseStatus.valid;
  DateTime? get promoUntil => promoActive ? _promo!.expires : null;

  /// Paid units open: own key or the launch period.
  bool get active => ownActive || promoActive;

  /// Content key only while access is valid (paid units stay encrypted otherwise).
  Uint8List? get contentKey => ownActive ? _license!.contentKey : (promoActive ? _promo!.contentKey : null);

  /// Applies the website's promo state: a signed promo key, or null when the offer is off.
  /// Returns true when access changed.
  Future<bool> applyPromo(String? raw) async {
    final before = active;
    final l = raw == null ? null : parseLicense(raw, publicKey);
    if (l != null && l.isPromo) {
      await db.set('promo_license', l.raw);
      _promo = l;
    } else {
      await db.remove('promo_license');
      _promo = null;
    }
    return before != active;
  }

  /// Time used by the learning engine (never earlier than anything seen before).
  int now() => guard.effectiveNow(deviceNow());

  /// Returns null on success, or an Arabic error message.
  /// Renewal: a new key with a later expiry replaces the old one; an older key never replaces a newer one.
  Future<String?> activate(String raw) async {
    final l = parseLicense(raw, publicKey);
    if (l == null) return 'المفتاح غير صحيح. انسخه كاملاً كما وصلك وجرّب مرة ثانية.';
    if (l.isPromo) return 'هذا مفتاح الفترة المجانية، ويُفعّل تلقائياً عند الاتصال بالإنترنت.';
    if (licenseStatus(l, guard, deviceNow()) == LicenseStatus.expired) {
      return isPlay ? 'هذا المفتاح منتهي. أدخل مفتاحاً جديداً.' : 'هذا المفتاح منتهي. جدّد الاشتراك من الموقع ثم أدخل المفتاح الجديد.';
    }
    if (_license != null && _license!.expiresAt > l.expiresAt) return 'عندك مفتاح أحدث من هذا ومفعّل حتى تاريخ أبعد.';
    await db.set('license', l.raw);
    _license = l;
    return null;
  }

  Future<void> remove() async {
    await db.remove('license');
    _license = null;
  }
}
