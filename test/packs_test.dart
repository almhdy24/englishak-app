import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:englishak_core/englishak_core.dart';
import 'package:flutter_test/flutter_test.dart';

/// Guards the release: bundled packs must verify with the bundled public key,
/// every file must match the manifest, and every folder must be declared in pubspec.yaml.
void main() {
  final pub = parsePublicKeyPem(File('assets/keys/app.pub.pem').readAsStringSync());
  final pubspec = File('pubspec.yaml').readAsStringSync();
  for (final dir in ['assets/packs/common', 'assets/packs/smile1', 'assets/packs/smile2', 'assets/packs/smile3']) {
    test('$dir: signature, sha256, pubspec assets', () {
      final m = File('$dir/manifest.json').readAsBytesSync();
      expect(verifyManifest(Uint8List.fromList(m), File('$dir/manifest.sig').readAsStringSync(), pub), isTrue);
      final man = PackManifest.parse(utf8.decode(m));
      if (man.book != 'common') {
        // leak guard: locked units are not readable, and the plain index references no paid file
        final paid = {for (final f in man.files) if (f.enc) f.path};
        final book = jsonDecode(File('$dir/book.json').readAsStringSync()) as Map<String, dynamic>;
        for (final p in [...(book['images'] as Map).values, ...(book['audio_map'] as Map).values]) {
          expect(paid.contains(p), isFalse, reason: 'book.json references paid file $p');
        }
        for (final u in ['u2', 'u3', 'u4', 'u5', 'u6', 'u7', 'u8']) {
          expect(() => jsonDecode(utf8.decode(File('$dir/units/$u.json').readAsBytesSync(), allowMalformed: true)), throwsA(anything), reason: '$u must not be plain JSON');
        }
      }
      for (final f in man.files) {
        final file = File('$dir/${f.path}');
        expect(file.existsSync(), isTrue, reason: f.path);
        expect(sha256Hex(file.readAsBytesSync()), f.sha256, reason: f.path);
        expect(f.enc, f.unit != null && f.unit != 'u1' && man.book != 'common', reason: 'only paid units are encrypted: ${f.path}');
        final folder = '$dir/${f.path}'.substring(0, '$dir/${f.path}'.lastIndexOf('/') + 1);
        expect(pubspec.contains('- $folder') || pubspec.contains('path: $folder'), isTrue, reason: 'pubspec.yaml must list $folder');
      }
    });
  }

  test('generated tokens match tokens.json', () {
    final j = jsonDecode(File('assets/packs/common/tokens.json').readAsStringSync()) as Map<String, dynamic>;
    final g = File('lib/core/tokens.g.dart').readAsStringSync();
    for (final hex in [...(j['web_light'] as Map).values, ...(j['web_dark'] as Map).values]) {
      expect(g.contains('0xFF${(hex as String).substring(1).toUpperCase()}'), isTrue, reason: hex);
    }
  });

  test('no private key anywhere in assets', () {
    for (final f in Directory('assets').listSync(recursive: true).whereType<File>()) {
      if (f.path.endsWith('.pem')) expect(f.readAsStringSync().contains('PRIVATE'), isFalse, reason: f.path);
    }
  });
}
