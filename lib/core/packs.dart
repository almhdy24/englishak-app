import 'dart:convert';
import 'dart:io';

import 'package:englishak_core/englishak_core.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:pointycastle/export.dart' show RSAPublicKey;

/// Where a pack lives: bundled Flutter asset folder, or a verified download in app documents.
class PackSource {
  final String book;
  final String? assetDir; // assets/packs/smile1
  final String? fileDir; // <documents>/packs/smile2/<version>
  final PackManifest manifest;
  final Map<String, PackFile> files;
  PackSource(this.book, this.assetDir, this.fileDir, this.manifest) : files = {for (final f in manifest.files) f.path: f};
  bool get bundled => assetDir != null;
}

/// Loads content packs, verifies their signed manifests, decrypts paid units on the fly,
/// and exposes a ContentIndex for the engine.
class PackService {
  final AssetBundle bundle;
  final RSAPublicKey publicKey;
  final String documentsDir;
  final Map<String, PackSource> sources = {};
  final Map<String, Map<String, dynamic>> bookMeta = {};
  ContentIndex content = ContentIndex();

  PackService(this.bundle, this.publicKey, this.documentsDir);

  String get packsDir => p.join(documentsDir, 'packs');

  Future<Uint8List> _asset(String path) async => (await bundle.load(path)).buffer.asUint8List();

  Future<PackSource?> _openAsset(String book, String dir) async {
    try {
      final m = await _asset('$dir/manifest.json');
      final sig = await bundle.loadString('$dir/manifest.sig');
      if (!verifyManifest(m, sig, publicKey)) return null;
      return PackSource(book, dir, null, PackManifest.parse(utf8.decode(m)));
    } catch (_) {
      return null;
    }
  }

  /// Downloaded pack: <documents>/packs/<book>/current → version folder (see downloads.dart).
  Future<PackSource?> _openDownloaded(String book) async {
    try {
      final link = File(p.join(packsDir, book, 'current.txt'));
      if (!await link.exists()) return null;
      final dir = p.join(packsDir, book, (await link.readAsString()).trim());
      final m = await File(p.join(dir, 'manifest.json')).readAsBytes();
      final sig = await File(p.join(dir, 'manifest.sig')).readAsString();
      if (!verifyManifest(m, sig, publicKey)) return null;
      return PackSource(book, null, dir, PackManifest.parse(utf8.decode(m)));
    } catch (_) {
      return null;
    }
  }

  // These signed versions shipped with the previous artwork. A copy downloaded
  // before this update should not shadow the replacement bundled with the app.
  static const _superseded = {
    'common': {'559a9481fbd1'},
    'smile1': {'2479708d8bbf', '677f2c7fc359'},
    'smile2': {'6201593729eb', 'c1948a36e792'},
    'smile3': {'b247c3b9ec32', 'ce3c9dc29c52'},
  };

  Future<PackSource?> _preferredPack(String book) async {
    final downloaded = await _openDownloaded(book);
    if (downloaded != null && _superseded[book]?.contains(downloaded.manifest.version) != true) return downloaded;
    return await _openAsset(book, 'assets/packs/$book') ?? downloaded;
  }

  /// (Re)loads every available book. [ck] = content key from a valid license, or null.
  Future<void> load(Uint8List? ck) async {
    _imgCache.clear();
    sources.clear();
    bookMeta.clear();
    content = ContentIndex();
    // common pack (journey, tips, strings, stamps): a verified download (e.g. newly approved tips) wins
    final common = await _preferredPack('common');
    if (common != null) sources['common'] = common;
    for (final book in ContentIndex.bookIds) {
      // a newer verified download (content update) wins over the bundled pack
      final src = await _preferredPack(book);
      if (src == null) continue;
      sources[book] = src;
      final meta = jsonDecode(utf8.decode(await _read(src, 'book.json'))) as Map<String, dynamic>;
      meta['audio_map'] = Map<String, dynamic>.of((meta['audio_map'] as Map?)?.cast<String, dynamic>() ?? {});
      meta['images'] = Map<String, dynamic>.of((meta['images'] as Map?)?.cast<String, dynamic>() ?? {});
      bookMeta[book] = meta;
      content.addBook(meta);
      for (final u in (meta['units'] as List).cast<Map<String, dynamic>>()) {
        final bytes = await readFile(book, 'units/${u['id']}.json', ck);
        if (bytes == null) continue; // locked: no license
        final j = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
        content.addUnitItems(book, u['id'] as String, (j['lessons'] as Map).cast<String, dynamic>());
        // paid units carry their own audio/image maps inside the encrypted file (not in the plain book.json)
        for (final k in const ['audio_map', 'images']) {
          final extra = (j[k] as Map?)?.cast<String, dynamic>();
          if (extra != null && extra.isNotEmpty) (meta[k] as Map<String, dynamic>).addAll(extra);
        }
      }
    }
  }

  Future<Uint8List> _read(PackSource s, String path) async {
    if (!PackManifest.safePath(path)) throw ArgumentError(path);
    return s.bundled ? _asset('${s.assetDir}/$path') : File(p.join(s.fileDir!, path)).readAsBytes();
  }

  // Small LRU for images: widgets rebuild often; avoid re-reading/decrypting (low-end phones).
  final _imgCache = <String, Uint8List>{};
  static const _imgCacheMax = 80;

  /// Bytes of a pack file, decrypted when needed. null when missing or locked.
  Future<Uint8List?> readFile(String book, String path, Uint8List? ck) async {
    final s = sources[book];
    final f = s?.files[path];
    if (s == null || f == null) return null;
    final cacheKey = '$book/${s.manifest.version}/$path/${f.enc && ck != null}';
    final hit = _imgCache.remove(cacheKey);
    if (hit != null) return _imgCache[cacheKey] = hit; // move to most-recent
    try {
      final out = openPackFile(s.manifest, f, await _read(s, path), ck);
      if (out != null && path.startsWith('img/')) {
        _imgCache[cacheKey] = out;
        if (_imgCache.length > _imgCacheMax) _imgCache.remove(_imgCache.keys.first);
      }
      return out;
    } catch (_) {
      return null;
    }
  }

  bool hasBook(String book) => sources.containsKey(book);

  /// Pack path of an item image name.
  String? imagePath(String book, String name) => (bookMeta[book]?['images'] as Map?)?[name] as String?;

  /// lesson.js resolveAudioUrl: explicit pack path, or audio_map key word_/sentence_/say_ + slug.
  String? audioPath(String book, String target, {String type = 'word'}) {
    if (target.startsWith('audio/')) return target;
    final map = (bookMeta[book]?['audio_map'] as Map?)?.cast<String, dynamic>();
    if (map == null) return null;
    final slug = target.toLowerCase().replaceAll(RegExp('[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
    for (final k in ['${type}_$slug', 'word_$slug', 'sentence_$slug', 'say_$slug']) {
      if (map[k] is String) return map[k] as String;
    }
    return null;
  }

  Future<Uint8List?> readCommon(String path) async {
    final c = sources['common'];
    if (c != null) return readFile('common', path, null);
    try {
      return await _asset('assets/packs/common/$path');
    } catch (_) {
      return null;
    }
  }
}
