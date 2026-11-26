/// Answer checking, ported from public/assets/js/lesson.js.
library;

import 'dart:math';

/// lesson.js `norm`: lowercase, curly quotes → ', drop . , ! ? ; : " and smart double quotes, collapse spaces.
String norm(String s) => s
    .toLowerCase()
    .replaceAll(RegExp('[‘’`]'), "'")
    .replaceAll(RegExp('[.,!?;:"“”]'), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// `type` items: answer `a` plus optional `alt` list.
bool checkTyped(Map<String, dynamic> item, String given) {
  final accepted = <String>[item['a'].toString(), ...((item['alt'] as List?) ?? const []).map((e) => e.toString())].map(norm);
  return accepted.contains(norm(given));
}

/// `order` items: chosen token indexes rebuild the target sentence.
bool checkOrder(Map<String, dynamic> item, List<int> chosen) {
  final w = (item['w'] as List).map((e) => e.toString()).toList();
  return norm(chosen.map((i) => w[i]).join(' ')) == norm(item['a'].toString());
}

/// lesson.js `shuffledOptions`: shuffle choice/fill options and remap `a`, avoiding the original
/// position when possible (the content had the answer first in 662 of 676 items).
Map<String, dynamic> shuffledOptions(Map<String, dynamic> item, Random rng) {
  final t = item['t'];
  if ((t != 'choice' && t != 'fill') || item['o'] is! List || item['a'] is! int) return item;
  final o = (item['o'] as List).toList();
  final a = item['a'] as int;
  final order = List<int>.generate(o.length, (i) => i);
  var guard = 0;
  do {
    order.shuffle(rng);
    guard++;
  } while (order.length > 1 && guard < 8 && order[0] == a);
  return {...item, 'o': [for (final i in order) o[i]], 'a': order.indexOf(a)};
}
