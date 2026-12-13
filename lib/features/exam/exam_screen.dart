import 'package:englishak_core/englishak_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services.dart';
import '../../core/theme.dart';
import '../lesson/lesson_screen.dart';

/// School-style exam paper (web exam.php): A choose, B complete, C reorder, D short answer.
/// No punishment framing: a marked paper with strengths and "review these".
class ExamScreen extends ConsumerStatefulWidget {
  final String? unitKey;
  final String? bookId;
  const ExamScreen({super.key, this.unitKey, this.bookId});
  @override
  ConsumerState<ExamScreen> createState() => _ExamScreenState();
}

const _sections = {
  'choice': ('A', 'اختر الإجابة الصحيحة', 'Choose the correct answer'),
  'fill': ('B', 'أكمل الفراغ', 'Complete the sentence'),
  'order': ('C', 'رتّب الكلمات لتكوين جملة', 'Put the words in order'),
  'type': ('D', 'أجب بإجابة قصيرة', 'Short answer'),
};

class _ExamScreenState extends ConsumerState<ExamScreen> {
  late final AppServices s = ref.read(servicesProvider);
  final Map<String, List<Map<String, dynamic>>> _paper = {};
  final Map<String, dynamic> _given = {};
  final Map<String, List<String>> _wordBanks = {};
  bool _graded = false;
  int _ok = 0, _total = 0;
  String _title = '';

  @override
  void initState() {
    super.initState();
    final c = s.packs.content;
    final units = <String>[];
    if (widget.unitKey != null) {
      final u = c.parseUnitKey(widget.unitKey!);
      if (u != null && s.canOpenUnit(u.no)) units.add(u.key);
      _title = u == null ? 'امتحان' : 'امتحان الوحدة ${arNum(u.no)}: ${u.unit['title_ar']}';
    } else if (widget.bookId != null && c.books[widget.bookId] != null) {
      for (final u in (c.books[widget.bookId]!['units'] as List).cast<Map<String, dynamic>>()) {
        final no = int.parse((u['id'] as String).substring(1));
        if (s.canOpenUnit(no) && c.hasUnitItems('${widget.bookId}-${u['id']}')) units.add('${widget.bookId}-${u['id']}');
      }
      _title = 'امتحان ${c.books[widget.bookId]!['title_ar']}';
    }
    final per = units.length > 1 ? {'choice': 6, 'fill': 6, 'order': 5, 'type': 5} : {'choice': 5, 'fill': 5, 'order': 4, 'type': 4};
    final pool = <String, List<Map<String, dynamic>>>{};
    for (final k in units) {
      for (final it in c.unitGradedItems(k, exclude: {'match'})) {
        if (it['say'] != null) continue; // listening needs audio, not for a paper
        if (it['t'] == 'order' && (it['w'] as List).length > 9) continue;
        (pool[it['t'] as String] ??= []).add(shuffledOptions(it, s.rng));
      }
    }
    per.forEach((t, n) {
      _paper[t] = ((pool[t] ?? [])..shuffle(s.rng)).take(n).toList();
      for (final it in _paper[t]!) {
        if (t == 'order') _wordBanks[it['id'] as String] = ((it['w'] as List).map((e) => e.toString()).toList()..shuffle(s.rng));
      }
    });
  }

  bool _isRight(Map<String, dynamic> it) {
    final g = _given[it['id']];
    if (it['t'] == 'choice' || it['t'] == 'fill') return g == it['a'];
    if (g is! String || g.trim().isEmpty) return false;
    return checkTyped({'a': it['a'], 'alt': it['alt']}, g);
  }

  Future<void> _grade() async {
    final answers = <(String, int)>[];
    _ok = 0;
    _total = 0;
    for (final list in _paper.values) {
      for (final it in list) {
        final r = _isRight(it);
        _total++;
        if (r) _ok++;
        answers.add((it['id'] as String, r ? 1 : 0));
      }
    }
    await s.engine.recordAnswers(answers);
    await s.engine.markPracticeDay(5 * _ok);
    await s.store.eventInc(s.engine.today, 'exam_complete', '', 1);
    bumpRefresh(ref);
    setState(() => _graded = true);
  }

  @override
  Widget build(BuildContext context) {
    var qn = 0;
    final strong = <String>[], weak = <String>[];
    if (_graded) {
      _paper.forEach((t, list) {
        if (list.isEmpty) return;
        final r = list.where(_isRight).length / list.length;
        (r >= .75 ? strong : weak).add(_sections[t]!.$2);
      });
    }
    return Scaffold(
      appBar: AppBar(title: const Text('ورقة امتحان')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Row(children: [
          Expanded(child: Text(_title, style: Theme.of(context).textTheme.titleLarge)),
          if (_graded)
            Semantics(
              label: 'الدرجة $_ok من $_total',
              child: Container(
                width: 84,
                height: 84,
                alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Theme.of(context).colorScheme.error, width: 3)),
                child: Text('${arNum(_ok)}/${arNum(_total)}',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: Theme.of(context).colorScheme.error)),
              ),
            ),
        ]),
        if (_graded) ...[
          if (strong.isNotEmpty) Text('نقاط قوتك: ${strong.join('، ')}', style: const TextStyle(fontWeight: FontWeight.w700)),
          if (weak.isNotEmpty) Text('راجع هذه: ${weak.join('، ')}. الأسئلة اللي ما ضبطت أُضيفت لدفتر الأخطاء.'),
        ],
        if (_paper.values.every((l) => l.isEmpty)) const Padding(padding: EdgeInsets.all(20), child: Text('لا توجد أسئلة كافية لهذه الورقة.')),
        for (final t in _sections.keys)
          if ((_paper[t] ?? []).isNotEmpty) ...[
            const Divider(height: 28),
            Text('${_sections[t]!.$1}  ${_sections[t]!.$2}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
            for (final it in _paper[t]!) _question(context, it, ++qn),
          ],
        const SizedBox(height: 20),
        if (!_graded && _paper.values.any((l) => l.isNotEmpty)) FilledButton(onPressed: _grade, child: const Text('صحّح الورقة')),
        if (_graded) ...[
          FilledButton(
              onPressed: () =>
                  Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => ExamScreen(unitKey: widget.unitKey, bookId: widget.bookId))),
              child: const Text('ورقة جديدة')),
          const SizedBox(height: 8),
          OutlinedButton(
              onPressed: () =>
                  Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => LessonScreen(mode: 'mistakes', keyId: widget.unitKey ?? ''))),
              child: const Text('تدرّب على الأخطاء')),
        ],
      ]),
    );
  }

  Widget _question(BuildContext context, Map<String, dynamic> it, int n) {
    final id = it['id'] as String;
    final right = _graded ? _isRight(it) : null;
    final t = it['t'];
    Widget body;
    if (t == 'choice' || t == 'fill') {
      final o = (it['o'] as List).map((e) => e.toString()).toList();
      body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('${arNum(n)}. ${it['q'] ?? ''}', textDirection: TextDirection.ltr, style: en(context)),
        Wrap(spacing: 4, children: [
          for (var i = 0; i < o.length; i++)
            ChoiceChip(
              label: Text(o[i]),
              selected: _given[id] == i,
              onSelected: _graded ? null : (_) => setState(() => _given[id] = i),
            ),
        ]),
      ]);
    } else {
      body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('${arNum(n)}. ${it['tr'] ?? it['q'] ?? ''}'),
        if (t == 'order') Text(_wordBanks[id]!.join(' / '), textDirection: TextDirection.ltr, style: en(context, size: 16).copyWith(color: context.c.text2)),
        TextField(
          enabled: !_graded,
          textDirection: TextDirection.ltr,
          autocorrect: false,
          enableSuggestions: false,
          style: en(context),
          decoration: InputDecoration(hintText: t == 'order' ? 'اكتب الجملة مرتبة' : 'إجابتك'),
          onChanged: (v) => _given[id] = v,
        ),
      ]);
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        body,
        if (right != null)
          Text(right ? '✓ صحيح' : '✗ الإجابة: ${t == 'choice' || t == 'fill' ? (it['o'] as List)[it['a'] as int] : it['a']}',
              style: TextStyle(fontWeight: FontWeight.w700, color: right ? context.c.success : Theme.of(context).colorScheme.error)),
      ]),
    );
  }
}
