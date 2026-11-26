/// "Fix the Sentence" generator and game pool, ported from src/games.php make_fix()/game_pool().
library;

import 'content.dart';

class Fix {
  final String id, kind, right, rule; // kind: tap | choose
  final List<String> words; // tap
  final int idx; // tap: index of the wrong word
  final String fix, end, wrong; // tap: correction; choose: wrong sentence
  const Fix(
      {required this.id,
      required this.kind,
      required this.right,
      required this.rule,
      this.words = const [],
      this.idx = -1,
      this.fix = '',
      this.end = '',
      this.wrong = ''});
}

const _noS = {
  'is',
  'was',
  'has',
  'does',
  'goes',
  'this',
  'his',
  'us',
  'always',
  'bus',
  'glass',
  'class',
  'grass',
  'yes',
  'its',
  'news',
  'clothes',
  'chess',
  'sometimes',
  'plus',
  'less',
  'across'
};
const _adj = {
  'big',
  'small',
  'new',
  'old',
  'red',
  'green',
  'blue',
  'white',
  'black',
  'beautiful',
  'clean',
  'long',
  'tall',
  'large',
  'little',
  'good',
  'kind',
  'young',
  'hot',
  'cold',
  'fresh',
  'famous',
  'modern',
  'wooden',
  'traditional',
  'clever',
  'warm',
  'sweet',
  'heavy',
  'bright',
  'healthy',
  'favourite',
  'colourful'
};
const _fem = {'mother', 'sister', 'grandmother', 'aunt', 'daughter', 'girl', 'nurse'};
const _masc = {
  'father',
  'brother',
  'grandfather',
  'uncle',
  'son',
  'boy',
  'baker',
  'farmer',
  'grocer',
  'carpenter',
  'tailor',
  'imam',
  'pilot',
  'driver',
  'poet',
  'artist',
  'doctor',
  'teacher',
  'coach',
  'referee',
  'shopkeeper',
  'seller'
};

Fix? makeFix(String sentence, String id) {
  final s = sentence.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (s.isEmpty || s.split(' ').length > 10 || RegExp(r"[^A-Za-z ,.'?!]").hasMatch(s)) return null;
  final end = RegExp(r'[.!?]$').hasMatch(s) ? s.substring(s.length - 1) : '';
  final w = s.replaceAll(RegExp(r'[.!?]+$'), '').split(' ');
  // 1) third-person -s dropped: She plays → She play
  if (const {'He', 'She', 'It'}.contains(w[0]) && w.length > 1 && RegExp(r'^[a-z]{3,}s$').hasMatch(w[1]) && !_noS.contains(w[1]) && !w[1].endsWith('ss')) {
    final v = w[1];
    final base = RegExp(r'(ch|sh|x|o)es$').hasMatch(v)
        ? v.substring(0, v.length - 2)
        : (RegExp(r'[^aeiou]ies$').hasMatch(v) ? '${v.substring(0, v.length - 3)}y' : v.substring(0, v.length - 1));
    final bad = List.of(w)..[1] = base;
    return Fix(id: id, kind: 'tap', words: bad, idx: 1, fix: v, right: s, end: end, rule: 'مع He و She و It نضيف s للفعل في المضارع البسيط.');
  }
  // 2) missing am/is/are
  for (var i = 1; i <= 2 && i < w.length; i++) {
    if (const {'is', 'are', 'am'}.contains(w[i]) && i + 1 < w.length && !w[i + 1].endsWith('ing')) {
      final bad = List.of(w)..removeAt(i);
      return Fix(
          id: id, kind: 'choose', wrong: '${bad.join(' ')}$end', right: s, rule: 'الجملة الإنجليزية تحتاج فعل am أو is أو are حتى لو ما في فعل في العربي.');
    }
  }
  // 3) resumptive pronoun: The brain controls → The brain it controls
  if (const {'My', 'Our', 'The', 'His', 'Her'}.contains(w[0]) && w.length > 2 && RegExp(r'^[a-z]{2,}s$').hasMatch(w[2]) && !_noS.contains(w[2])) {
    final n = w[1].toLowerCase();
    final pron = _fem.contains(n) ? 'she' : (_masc.contains(n) ? 'he' : 'it');
    final bad = List.of(w)..insert(2, pron);
    return Fix(
        id: id,
        kind: 'tap',
        words: bad,
        idx: 2,
        fix: '(احذفها)',
        right: s,
        end: end,
        rule: 'لا نكرر الفاعل بضمير بعده: The brain controls وليس The brain it controls.');
  }
  // 4) adjective after the noun
  for (var i = 1; i < w.length; i++) {
    if (const {'a', 'an', 'the', 'my', 'our'}.contains(w[i - 1].toLowerCase()) &&
        _adj.contains(w[i]) &&
        i + 1 < w.length &&
        RegExp(r'^[a-z]{3,}$').hasMatch(w[i + 1]) &&
        !const {'and', 'for', 'with', 'from', 'than'}.contains(w[i + 1])) {
      final bad = List.of(w);
      bad[i] = w[i + 1];
      bad[i + 1] = w[i];
      return Fix(id: id, kind: 'choose', wrong: '${bad.join(' ')}$end', right: s, rule: 'في الإنجليزي الصفة تأتي قبل الاسم: a big house.');
    }
  }
  return null;
}

class GameWord {
  final String id, en, ar;
  final String? img, audio;
  const GameWord(this.id, this.en, this.ar, this.img, this.audio);
}

class GameSentence {
  final String id, a, tr;
  final List<String> w;
  const GameSentence(this.id, this.w, this.a, this.tr);
}

class GamePool {
  final String unitKey;
  final List<GameWord> words;
  final List<GameSentence> sentences;
  final List<Fix> fixes;
  const GamePool(this.unitKey, this.words, this.sentences, this.fixes);
}

/// game_pool(): due items first, then the current unit and the previous one.
/// [imageUsable] filters placeholder images (the pack exporter already dropped shared placeholders).
GamePool buildGamePool(ContentIndex content, String unitKey, List<String> dueIds,
    {String? Function(String name)? imagePath, String? Function(String audio)? audioPath}) {
  final words = <String, GameWord>{};
  final sentences = <String, GameSentence>{};
  final fixes = <String, Fix>{};
  void add(Json it) {
    final id = it['id'] as String?;
    if (id == null) return;
    if (it['t'] == 'flash' && (it['en'] ?? '').toString().isNotEmpty) {
      words[id] = GameWord(id, it['en'].toString(), (it['ar'] ?? '').toString(), it['img'] == null ? null : imagePath?.call(it['img'] as String),
          it['audio'] == null ? null : (audioPath?.call(it['audio'] as String) ?? it['audio'] as String));
      if ((it['ex'] ?? '').toString().isNotEmpty) {
        final f = makeFix(it['ex'].toString(), id);
        if (f != null) fixes[id] = f;
      }
    }
    if (it['t'] == 'order' && it['w'] is List && (it['w'] as List).length <= 8) {
      sentences[id] = GameSentence(id, (it['w'] as List).map((e) => e.toString()).toList(), it['a'].toString(), (it['tr'] ?? '').toString());
      final f = makeFix(it['a'].toString(), id);
      if (f != null) fixes[id] = f;
    }
  }

  for (final id in dueIds) {
    final f = content.itemFind(id);
    if (f != null) add(f.item);
  }
  final p = content.parseUnitKey(unitKey);
  if (p != null) {
    for (final it in content.unitAllItems(unitKey)) {
      add(it);
    }
    if (p.no > 1) {
      for (final it in content.unitAllItems('${p.book['id']}-u${p.no - 1}')) {
        add(it);
      }
    }
  }
  return GamePool(unitKey, words.values.toList(), sentences.values.toList(), fixes.values.toList());
}
