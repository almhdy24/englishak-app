/// Content pack crypto, matching bin/export-app-pack.php in the web repo:
///   book key = HMAC-SHA256(ck, "eak-pack:" + bookId)
///   iv       = SHA256("<version>|<path>")[0:16]
///   cipher   = AES-256-CTR (128-bit big-endian counter = OpenSSL aes-256-ctr)
/// Encryption only deters casual extraction: any valid license holder has the content key.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as c;
import 'package:pointycastle/export.dart';

import 'license.dart';

Uint8List bookKey(Uint8List contentKey, String bookId) =>
    Uint8List.fromList(c.Hmac(c.sha256, contentKey).convert(utf8.encode('eak-pack:$bookId')).bytes);

Uint8List fileIv(String version, String path) => Uint8List.fromList(c.sha256.convert(utf8.encode('$version|$path')).bytes.sublist(0, 16));

Uint8List aesCtr(Uint8List key, Uint8List iv, Uint8List data) {
  final cipher = CTRStreamCipher(AESEngine())..init(false, ParametersWithIV(KeyParameter(key), iv));
  final out = Uint8List(data.length);
  cipher.processBytes(data, 0, data.length, out, 0);
  return out;
}

String sha256Hex(List<int> data) => c.sha256.convert(data).toString();

class PackFile {
  final String path, sha256;
  final int bytes;
  final String? unit;
  final bool enc;
  const PackFile(this.path, this.sha256, this.bytes, this.unit, this.enc);
}

class PackManifest {
  final String book, version;
  final int format, totalBytes;
  final List<PackFile> files;
  final List<String> encryptedUnits;
  const PackManifest(this.format, this.book, this.version, this.files, this.totalBytes, this.encryptedUnits);

  static PackManifest parse(String json) {
    final j = jsonDecode(json) as Map<String, dynamic>;
    return PackManifest(
      (j['format'] as num).toInt(),
      j['book'] as String,
      j['version'] as String,
      [
        for (final f in (j['files'] as List).cast<Map<String, dynamic>>())
          PackFile(f['path'] as String, f['sha256'] as String, (f['bytes'] as num).toInt(), f['unit'] as String?, f['enc'] == true)
      ],
      (j['total_bytes'] as num).toInt(),
      ((j['encrypted_units'] as List?) ?? const []).cast<String>(),
    );
  }

  /// Safe relative path: no absolute paths, no "..".
  static bool safePath(String p) => p.isNotEmpty && !p.startsWith('/') && !p.split('/').contains('..') && !p.contains('\\');
}

/// Verifies manifest.sig (base64 RSA-SHA256 over the exact manifest bytes) with the app public key.
bool verifyManifest(Uint8List manifestBytes, String sigBase64, RSAPublicKey pub) {
  try {
    return rsaVerify(pub, manifestBytes, base64.decode(sigBase64.trim()));
  } catch (_) {
    return false;
  }
}

/// Decrypts a pack file if needed. [ck] null → encrypted files stay locked (returns null).
Uint8List? openPackFile(PackManifest m, PackFile f, Uint8List stored, Uint8List? ck) {
  if (!f.enc) return stored;
  if (ck == null) return null;
  return aesCtr(bookKey(ck, m.book), fileIv(m.version, f.path), stored);
}
