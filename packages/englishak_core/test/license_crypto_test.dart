// Cross-language fixtures produced by the web repo: php bin/make-app-test-fixtures.php
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:englishak_core/englishak_core.dart';
import 'package:test/test.dart';

String _hex(List<int> b) => b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

void main() {
  final fx = jsonDecode(File('test/fixtures/crypto.json').readAsStringSync()) as Map<String, dynamic>;
  final pub = parsePublicKeyPem(File('test/fixtures/test_public.pem').readAsStringSync());
  final now = fx['now'] as int;

  group('license (signed by PHP openssl_sign)', () {
    test('valid license verifies and carries the content key', () {
      final l = parseLicense(fx['license_valid'] as String, pub)!;
      expect(l.scope, 'all-books');
      expect(l.deviceHint, 'tab-a7');
      expect(base64.encode(l.contentKey), fx['ck_b64']);
      expect(l.expiresAt - now, closeTo(90 * 86400, 120));
      expect(licenseStatus(l, ClockGuard(), now), LicenseStatus.valid);
    });
    test('whitespace/newlines from WhatsApp copy are tolerated', () {
      final raw = (fx['license_valid'] as String);
      final messy = '  ${raw.substring(0, 50)}\n${raw.substring(50)} \n';
      expect(parseLicense(messy, pub), isNotNull);
    });
    test('tampered payload, signature, prefix rejected', () {
      final raw = fx['license_valid'] as String;
      final p = raw.split('.');
      final forged = base64Url
          .encode(utf8.encode(jsonEncode({'v': 1, 'lid': 'x', 'iat': 0, 'exp': 4102444800, 'scope': 'all-books', 'ck': fx['ck_b64']})))
          .replaceAll('=', '');
      expect(parseLicense('EAK1.$forged.${p[2]}', pub), isNull);
      expect(parseLicense('${p[0]}.${p[1]}.${p[2].substring(0, p[2].length - 4)}AAAA', pub), isNull);
      expect(parseLicense('EAK2.${p[1]}.${p[2]}', pub), isNull);
      expect(parseLicense('garbage', pub), isNull);
      expect(parseLicense('', pub), isNull);
    });
    test('launch promo key (PHP app_sign_license) verifies and is recognised', () {
      final l = parseLicense(fx['license_promo'] as String, pub)!;
      expect(l.isPromo, isTrue);
      expect(l.expiresAt - now, closeTo(30 * 86400, 120));
      expect(licenseStatus(l, ClockGuard(), now), LicenseStatus.valid);
      expect(licenseStatus(l, ClockGuard(), now + 31 * 86400), LicenseStatus.expired, reason: 'ends by itself offline');
      expect(parseLicense(fx['license_valid'] as String, pub)!.isPromo, isFalse);
    });
    test('expired license', () {
      final l = parseLicense(fx['license_expired'] as String, pub)!;
      expect(licenseStatus(l, ClockGuard(), now), LicenseStatus.expired);
      expect(licenseStatus(null, ClockGuard(), now), LicenseStatus.none);
    });
  });

  group('clock guard', () {
    test('backward jump beyond tolerance → tampered until a trusted server time agrees', () {
      final l = parseLicense(fx['license_valid'] as String, pub)!;
      final g = ClockGuard()..observe(now);
      g.observe(now - 300); // 5 min back: tolerated
      expect(g.tampered, isFalse);
      g.observe(now - 3 * 86400);
      expect(g.tampered, isTrue);
      expect(licenseStatus(l, g, now - 3 * 86400), LicenseStatus.clockTampered);
      g.trustServer(now - 3 * 86400 + 30, now - 3 * 86400); // server says device is right → clear
      expect(g.tampered, isFalse);
    });
    test('setting the clock back cannot extend an expired license', () {
      final l = parseLicense(fx['license_valid'] as String, pub)!;
      final g = ClockGuard()..observe(l.expiresAt + 10);
      expect(licenseStatus(l, g, l.expiresAt + 10), LicenseStatus.expired);
      final g2 = ClockGuard.fromJson(g.toJson());
      expect(g2.effectiveNow(now), l.expiresAt + 10);
      g2.observe(now);
      expect(licenseStatus(l, g2, now), isNot(LicenseStatus.valid));
    });
    test('server time far from device time keeps the guard tampered', () {
      final g = ClockGuard(lastSeen: now, tampered: true)..trustServer(now + 5 * 86400, now);
      expect(g.tampered, isTrue);
      expect(g.effectiveNow(now), now + 5 * 86400);
    });
  });

  group('pack crypto (encrypted by PHP openssl aes-256-ctr)', () {
    final ck = Uint8List.fromList(base64.decode(fx['ck_b64'] as String));
    test('key and IV derivation match PHP', () {
      expect(_hex(bookKey(ck, 'smile1')), fx['book_key_hex']);
      expect(_hex(fileIv(fx['version'] as String, fx['path'] as String)), fx['iv_hex']);
    });
    test('AES-CTR decrypts PHP ciphertext byte-for-byte (multi-block)', () {
      final plain = base64.decode(fx['plain_b64'] as String);
      final cipher = Uint8List.fromList(base64.decode(fx['cipher_b64'] as String));
      expect(plain.length, greaterThan(64));
      final out = aesCtr(bookKey(ck, 'smile1'), fileIv(fx['version'] as String, fx['path'] as String), cipher);
      expect(out, plain);
      expect(utf8.decode(out), startsWith('Hello ENGLISHAK — مرحبا'));
    });
    test('signed manifest verifies; edited manifest does not; sha256 + open file', () {
      final m = utf8.encode(fx['manifest'] as String);
      expect(verifyManifest(Uint8List.fromList(m), fx['manifest_sig'] as String, pub), isTrue);
      final edited = utf8.encode((fx['manifest'] as String).replaceFirst('abc123', 'abc124'));
      expect(verifyManifest(Uint8List.fromList(edited), fx['manifest_sig'] as String, pub), isFalse);
      final man = PackManifest.parse(fx['manifest'] as String);
      final f = man.files.single;
      final cipher = Uint8List.fromList(base64.decode(fx['cipher_b64'] as String));
      expect(sha256Hex(cipher), f.sha256);
      expect(openPackFile(man, f, cipher, null), isNull, reason: 'no license → locked');
      expect(openPackFile(man, f, cipher, ck), base64.decode(fx['plain_b64'] as String));
      expect(PackManifest.safePath('../x'), isFalse);
      expect(PackManifest.safePath('/etc/x'), isFalse);
      expect(PackManifest.safePath('audio/u1/a.ogg'), isTrue);
    });
  });
}
