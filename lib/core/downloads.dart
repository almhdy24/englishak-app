import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:englishak_core/englishak_core.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import 'config.dart';
import 'services.dart';

class RemotePack {
  final String book, version, zip, zipSha256;
  final int zipBytes, totalBytes;
  const RemotePack(this.book, this.version, this.zip, this.zipSha256, this.zipBytes, this.totalBytes);
}

/// Optional online part: never needed for normal (offline) use.
/// - index.json is signed with the app key; everything is verified before use.
/// - Downloads resume with HTTP Range into <book>/<version>.zip.part.
/// - A new version is unpacked into a temp folder, every file checked against the signed manifest,
///   then made current by rewriting current.txt (atomic rename). The old version stays until then.
/// - Progress data (the DB) is never touched.
class PackDownloader {
  final AppServices s;
  final http.Client client;
  PackDownloader(this.s, [http.Client? c]) : client = c ?? http.Client();

  String get _dir => s.packs.packsDir;

  Future<Map<String, RemotePack>?> fetchIndex() async {
    if (!onlineFeaturesConfigured) return null;
    try {
      final r = await client.get(Uri.parse('$siteUrl/app-packs/index.json')).timeout(const Duration(seconds: 20));
      final sig = await client.get(Uri.parse('$siteUrl/app-packs/index.sig')).timeout(const Duration(seconds: 20));
      if (r.statusCode != 200 || sig.statusCode != 200) return null;
      final date = r.headers['date'];
      if (date != null) {
        try {
          await s.license.trustServerTime(HttpDate.parse(date));
        } catch (_) {}
      }
      if (!verifyManifest(r.bodyBytes, sig.body, s.license.publicKey)) return null;
      final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      if (((j['min_app_build'] as num?) ?? 1) > appBuild) return null;
      return {
        for (final e in (j['packs'] as Map).entries)
          e.key as String: RemotePack(e.key as String, e.value['version'] as String, e.value['zip'] as String, e.value['zip_sha256'] as String,
              (e.value['zip_bytes'] as num).toInt(), (e.value['total_bytes'] as num).toInt())
      };
    } catch (_) {
      return null;
    }
  }

  String? installedVersion(String book) => s.packs.sources[book]?.manifest.version;

  /// Returns null on success or an Arabic error.
  Future<String?> download(RemotePack rp, {void Function(int received, int total)? onProgress}) async {
    if (!RegExp(r'^[a-z0-9-]+\.zip$').hasMatch(rp.zip) || !RegExp(r'^[a-z0-9]+$').hasMatch(rp.version)) return 'بيانات التحديث غير صالحة.';
    final bookDir = Directory(p.join(_dir, rp.book));
    await bookDir.create(recursive: true);
    final part = File(p.join(bookDir.path, '${rp.version}.zip.part'));
    var have = await part.exists() ? await part.length() : 0;
    if (have > rp.zipBytes) {
      await part.delete();
      have = 0;
    }
    try {
      if (have < rp.zipBytes) {
        final req = http.Request('GET', Uri.parse('$siteUrl/app-packs/${rp.zip}'));
        if (have > 0) req.headers['Range'] = 'bytes=$have-';
        final res = await client.send(req).timeout(const Duration(seconds: 30));
        if (res.statusCode == 200 && have > 0) {
          have = 0; // server ignored Range: start over
          await part.writeAsBytes(const []);
        } else if (res.statusCode != 200 && res.statusCode != 206) {
          return 'تعذّر التحميل (${res.statusCode}).';
        }
        final sink = part.openWrite(mode: have > 0 ? FileMode.append : FileMode.write);
        var got = have;
        await for (final chunk in res.stream) {
          sink.add(chunk);
          got += chunk.length;
          onProgress?.call(got, rp.zipBytes);
        }
        await sink.close();
      }
      final zipBytes = await part.readAsBytes();
      if (sha256Hex(zipBytes) != rp.zipSha256) {
        await part.delete();
        return 'الملف وصل ناقصاً أو تالفاً. جرّب مرة ثانية.';
      }
      final err = await _install(rp, zipBytes);
      await part.delete();
      return err;
    } on SocketException {
      return 'ما في اتصال إنترنت. التحميل يكمل من حيث توقف لما يرجع الاتصال.';
    } catch (_) {
      return 'حصلت مشكلة أثناء التحميل. يكمل من حيث توقف عند المحاولة مرة ثانية.';
    }
  }

  Future<String?> _install(RemotePack rp, Uint8List zipBytes) async {
    final bookDir = p.join(_dir, rp.book);
    final tmp = Directory(p.join(bookDir, '${rp.version}.tmp'));
    if (await tmp.exists()) await tmp.delete(recursive: true);
    await tmp.create(recursive: true);
    final archive = ZipDecoder().decodeBytes(zipBytes);
    for (final f in archive.files) {
      if (!f.isFile) continue;
      if (!PackManifest.safePath(f.name)) return 'ملف غير آمن داخل الحزمة.';
      final out = File(p.join(tmp.path, f.name));
      await out.parent.create(recursive: true);
      await out.writeAsBytes(f.content as List<int>);
    }
    // verify signature + every file before switching
    final mBytes = await File(p.join(tmp.path, 'manifest.json')).readAsBytes();
    final sig = await File(p.join(tmp.path, 'manifest.sig')).readAsString();
    if (!verifyManifest(mBytes, sig, s.license.publicKey)) return 'توقيع الحزمة غير صحيح.';
    final m = PackManifest.parse(utf8.decode(mBytes));
    if (m.book != rp.book || m.version != rp.version) return 'الحزمة لا تطابق المطلوب.';
    for (final f in m.files) {
      final file = File(p.join(tmp.path, f.path));
      if (!await file.exists() || sha256Hex(await file.readAsBytes()) != f.sha256) return 'ملف تالف داخل الحزمة: ${f.path}';
    }
    final finalDir = Directory(p.join(bookDir, rp.version));
    if (await finalDir.exists()) await finalDir.delete(recursive: true);
    await tmp.rename(finalDir.path);
    final cur = File(p.join(bookDir, 'current.txt.tmp'));
    await cur.writeAsString(rp.version, flush: true);
    await cur.rename(p.join(bookDir, 'current.txt')); // atomic switch
    // remove older versions only after the switch
    await for (final e in Directory(bookDir).list()) {
      final name = p.basename(e.path);
      if (e is Directory && name != rp.version) await e.delete(recursive: true);
    }
    return null;
  }

  Future<void> remove(String book) async {
    final d = Directory(p.join(_dir, book));
    if (await d.exists()) await d.delete(recursive: true);
  }
}
