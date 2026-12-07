import 'package:englishak_core/englishak_core.dart';
import 'package:flutter/services.dart';
import 'package:pointycastle/export.dart' show RSAPublicKey;

import 'config.dart';
import 'db.dart';

/// Offline license (RSA-verified) + clock guard, persisted in the kv table.
class LicenseService {
  final AppDb db;
  final RSAPublicKey publicKey;
  License? _license;
  ClockGuard guard = ClockGuard();

  LicenseService(this.db, this.publicKey);

  static Future<RSAPublicKey> loadPublicKey(AssetBundle b) async => parsePublicKeyPem(await b.loadString('assets/keys/app.pub.pem'));

  static int deviceNow() => DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;

  Future<void> load() async {
    final g = await db.getJson('clock_guard');
    if (g != null) guard = ClockGuard.fromJson(g);
    final raw = await db.get('license');
    _license = raw == null ? null : parseLicense(raw, publicKey);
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
  LicenseStatus get status => licenseStatus(_license, guard, deviceNow());
  bool get active => status == LicenseStatus.valid;

  /// Content key only while the license is valid (paid units stay encrypted otherwise).
  Uint8List? get contentKey => active ? _license!.contentKey : null;

  /// Time used by the learning engine (never earlier than anything seen before).
  int now() => guard.effectiveNow(deviceNow());

  /// Returns null on success, or an Arabic error message.
  /// Renewal: a new key with a later expiry replaces the old one; an older key never replaces a newer one.
  Future<String?> activate(String raw) async {
    final l = parseLicense(raw, publicKey);
    if (l == null) return 'المفتاح غير صحيح. انسخه كاملاً كما وصلك وجرّب مرة ثانية.';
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
