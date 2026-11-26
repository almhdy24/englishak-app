import 'dart:convert';
import 'dart:io';

import 'package:englishak_core/englishak_core.dart';

/// Loads a web book JSON (content/books/smileN.json) into a ContentIndex the same way packs do.
void addWebBook(ContentIndex idx, String path) {
  final b = jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;
  final meta = Map<String, dynamic>.of(b)
    ..remove('image_prompts')
    ..remove('audio_map');
  meta['units'] = [
    for (final u in (b['units'] as List).cast<Map<String, dynamic>>())
      {
        ...u,
        'lessons': [
          for (final l in (u['lessons'] as List).cast<Map<String, dynamic>>()) {...l}..remove('items')
        ]
      }
  ];
  idx.addBook(meta);
  for (final u in (b['units'] as List).cast<Map<String, dynamic>>()) {
    idx.addUnitItems(
        b['id'] as String, u['id'] as String, {for (final l in (u['lessons'] as List).cast<Map<String, dynamic>>()) l['id'] as String: l['items']});
  }
}

const day = 86400;
