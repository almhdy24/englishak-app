import 'dart:convert';
import 'dart:io';

import 'package:englishak/core/db.dart';
import 'package:englishak/core/license_service.dart';
import 'package:englishak_core/englishak_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Launch month in the app: the website's signed promo key opens everything until it expires
/// or until the website stops the offer; it never replaces or is confused with a student's own key.
void main() {
  sqfliteFfiInit();
  final fx = jsonDecode(File('packages/englishak_core/test/fixtures/crypto.json').readAsStringSync()) as Map<String, dynamic>;
  final pub = parsePublicKeyPem(File('packages/englishak_core/test/fixtures/test_public.pem').readAsStringSync());

  Future<LicenseService> make() async {
    final db = await AppDb.open(inMemoryDatabasePath, factory: databaseFactoryFfi);
    final l = LicenseService(db, pub);
    await l.load();
    return l;
  }

  test('promo opens everything, stop removes it, reload keeps it', () async {
    final l = await make();
    expect(l.active, isFalse);
    expect(await l.applyPromo(fx['license_promo'] as String), isTrue);
    expect([l.active, l.promoActive, l.ownActive], [true, true, false]);
    expect(base64.encode(l.contentKey!), fx['ck_b64']);
    expect(l.promoUntil, isNotNull);
    // persisted: a restart offline keeps the launch access
    final again = LicenseService(l.db, pub);
    await again.load();
    expect(again.promoActive, isTrue);
    // website stopped the offer
    expect(await l.applyPromo(null), isTrue);
    expect([l.active, l.contentKey], [false, null]);
  });

  test('only promo-* keys are accepted as promo; promo keys cannot be pasted', () async {
    final l = await make();
    await l.applyPromo(fx['license_valid'] as String); // a student key sent as "promo" is ignored
    expect(l.promoActive, isFalse);
    expect(await l.activate(fx['license_promo'] as String), contains('الفترة المجانية'));
    expect(l.ownActive, isFalse);
    await l.applyPromo('garbage');
    expect(l.active, isFalse);
  });

  test('own key and promo together: own key wins and survives the end of the promo', () async {
    final l = await make();
    expect(await l.activate(fx['license_valid'] as String), isNull);
    await l.applyPromo(fx['license_promo'] as String);
    expect([l.ownActive, l.promoActive, l.active], [true, true, true]);
    await l.applyPromo(null);
    expect([l.ownActive, l.active], [true, true]);
  });

  test('clock set back disables the promo too', () async {
    final l = await make();
    await l.applyPromo(fx['license_promo'] as String);
    l.guard.lastSeen = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000 + 3 * 86400; // device time went backwards 3 days
    l.guard.observe(DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000);
    expect([l.promoActive, l.active], [false, false]);
  });
}
