/// Offline license verification (RSA-2048, PKCS#1 v1.5, SHA-256) and clock-tampering guard.
/// Format (issued by the web, src/learning.php app_license_issue):
///   EAK1.<base64url(payload JSON)>.<base64url(signature over "EAK1.<base64url(payload)>")>
/// payload: {"v":1,"lid":"…","iat":unix,"exp":unix,"scope":"all-books","dh":optional,"ck":base64(32 bytes)}
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:pointycastle/asn1.dart';
import 'package:pointycastle/export.dart';

String _b64urlPad(String s) => s.padRight(s.length + (4 - s.length % 4) % 4, '=');
Uint8List b64urlDecode(String s) => base64Url.decode(_b64urlPad(s.trim()));

/// Parses an RSA public key in PEM (SubjectPublicKeyInfo, "BEGIN PUBLIC KEY").
RSAPublicKey parsePublicKeyPem(String pem) {
  final body = pem.replaceAll(RegExp(r'-----[^-]+-----'), '').replaceAll(RegExp(r'\s+'), '');
  final der = base64.decode(body);
  final top = ASN1Parser(der).nextObject() as ASN1Sequence;
  final bitString = top.elements![1] as ASN1BitString;
  final inner = ASN1Parser(Uint8List.fromList(bitString.stringValues!)).nextObject() as ASN1Sequence;
  final n = (inner.elements![0] as ASN1Integer).integer!;
  final e = (inner.elements![1] as ASN1Integer).integer!;
  return RSAPublicKey(n, e);
}

bool rsaVerify(RSAPublicKey key, Uint8List data, Uint8List sig) {
  final v = RSASigner(SHA256Digest(), '0609608648016503040201')..init(false, PublicKeyParameter<RSAPublicKey>(key));
  try {
    return v.verifySignature(data, RSASignature(sig));
  } catch (_) {
    return false;
  }
}

enum LicenseStatus { none, invalid, valid, expired, clockTampered }

class License {
  final String raw, id, scope;
  final int issuedAt, expiresAt;
  final String? deviceHint;
  final Uint8List contentKey;
  const License(this.raw, this.id, this.issuedAt, this.expiresAt, this.scope, this.deviceHint, this.contentKey);

  DateTime get expires => DateTime.fromMillisecondsSinceEpoch(expiresAt * 1000, isUtc: true);

  /// Launch-period key published by the website (lid "promo-…"); applied automatically, never pasted.
  bool get isPromo => id.startsWith('promo-');
}

/// Returns null when the key is malformed or the signature does not verify.
License? parseLicense(String raw, RSAPublicKey pub) {
  final t = raw.trim().replaceAll(RegExp(r'\s+'), '');
  final parts = t.split('.');
  if (parts.length != 3 || parts[0] != 'EAK1') return null;
  try {
    final sig = b64urlDecode(parts[2]);
    if (!rsaVerify(pub, Uint8List.fromList(ascii.encode('EAK1.${parts[1]}')), sig)) return null;
    final p = jsonDecode(utf8.decode(b64urlDecode(parts[1]))) as Map<String, dynamic>;
    if (p['v'] != 1 || p['scope'] != 'all-books') return null;
    final ck = base64.decode(p['ck'] as String);
    if (ck.length != 32) return null;
    return License(
        t, p['lid'].toString(), (p['iat'] as num).toInt(), (p['exp'] as num).toInt(), p['scope'] as String, p['dh'] as String?, Uint8List.fromList(ck));
  } catch (_) {
    return null;
  }
}

/// Monotonic clock guard. Persist [toJson] after every [observe].
/// - lastSeen never goes backwards; if the device clock jumps back more than [tolerance] the
///   guard is "tampered" until a trusted server time (from an optional online check) agrees.
/// - The time used for expiry is max(device now, lastSeen, lastServer).
class ClockGuard {
  int lastSeen;
  int lastServer;
  bool tampered;
  static const tolerance = 600; // 10 minutes (DST/NTP corrections, timezone edits)

  ClockGuard({this.lastSeen = 0, this.lastServer = 0, this.tampered = false});

  factory ClockGuard.fromJson(Map<String, dynamic> j) =>
      ClockGuard(lastSeen: (j['last_seen'] as num?)?.toInt() ?? 0, lastServer: (j['last_server'] as num?)?.toInt() ?? 0, tampered: j['tampered'] == true);
  Map<String, dynamic> toJson() => {'last_seen': lastSeen, 'last_server': lastServer, 'tampered': tampered};

  /// Call on app start/resume with the device time (unix seconds).
  void observe(int deviceNow) {
    if (lastSeen > 0 && deviceNow < lastSeen - tolerance) tampered = true;
    if (deviceNow > lastSeen) lastSeen = deviceNow;
  }

  /// Call with a trusted server time (HTTP Date header of an optional update/sync request).
  void trustServer(int serverNow, int deviceNow) {
    lastServer = serverNow;
    if ((deviceNow - serverNow).abs() <= tolerance) {
      tampered = false;
      lastSeen = deviceNow > serverNow ? deviceNow : serverNow;
    }
  }

  int effectiveNow(int deviceNow) => [deviceNow, lastSeen, lastServer].reduce((a, b) => a > b ? a : b);
}

LicenseStatus licenseStatus(License? lic, ClockGuard guard, int deviceNow) {
  if (lic == null) return LicenseStatus.none;
  if (guard.tampered) return LicenseStatus.clockTampered;
  if (guard.effectiveNow(deviceNow) >= lic.expiresAt) return LicenseStatus.expired;
  return LicenseStatus.valid;
}
