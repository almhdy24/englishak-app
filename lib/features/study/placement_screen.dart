import 'dart:convert';

import 'package:englishak_core/englishak_core.dart' show arNum;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';
import 'study_screen.dart';

class PlacementScreen extends StatefulWidget {
  final String book;
  const PlacementScreen({super.key, required this.book});

  @override
  State<PlacementScreen> createState() => _PlacementScreenState();
}

class _PlacementScreenState extends State<PlacementScreen> {
  late final _questions = rootBundle.loadString('assets/field/placement.json').then((raw) {
    final data = jsonDecode(raw) as Map<String, dynamic>;
    return (data[widget.book] as List).cast<Map<String, dynamic>>();
  });
  static const _skills = {'words': 'المفردات', 'grammar': 'القواعد', 'reading': 'فهم المقروء'};
  final _correct = {for (final skill in _skills.keys) skill: 0};
  int _step = 0;
  int? _answer;
  bool _checked = false;

  Widget _line(String text, {double size = 20}) => Text(text, textDirection: TextDirection.ltr, style: en(context, size: size));

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('اختبار البداية')),
        body: FutureBuilder(
          future: _questions,
          builder: (context, state) {
            if (state.hasError) return const Center(child: Text('تعذّر فتح الاختبار.'));
            final questions = state.data;
            if (questions == null) return const Center(child: CircularProgressIndicator());
            final complete = _step == questions.length;
            final question = complete ? null : questions[_step];
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 650),
                child: ListView(padding: const EdgeInsets.all(16), children: [
                  if (complete) ...[
                    Text('خطوتك التالية', style: Theme.of(context).textTheme.headlineSmall),
                    const Text('ابدأ بالدرس المجاني وركّز على المهارات الأقل نتيجة.'),
                    for (final skill in _skills.entries)
                      ListTile(
                        title: Text(skill.value),
                        trailing: Text('${arNum(_correct[skill.key]!)} من ${arNum(questions.where((question) => question['skill'] == skill.key).length)}'),
                      ),
                    FilledButton(
                      onPressed: () {
                        final weak = _skills.keys.reduce((a, b) => _correct[b]! < _correct[a]! ? b : a);
                        Navigator.of(context).pushReplacement(MaterialPageRoute(
                          builder: (_) => StudyScreen(book: widget.book, initialStep: weak == 'words' ? 0 : 1),
                        ));
                      },
                      child: const Text('ابدأ بالتدريب المجاني'),
                    ),
                    TextButton(
                      onPressed: () => setState(() {
                        _step = 0;
                        for (final skill in _skills.keys) {
                          _correct[skill] = 0;
                        }
                      }),
                      child: const Text('أعد الاختبار'),
                    ),
                  ] else ...[
                    Text('السؤال ${arNum(_step + 1)} من ${arNum(questions.length)}'),
                    LinearProgressIndicator(value: (_step + (_checked ? 1 : 0)) / questions.length, semanticsLabel: 'الأسئلة المكتملة'),
                    const SizedBox(height: 20),
                    if (question!['passage'] is String)
                      Container(
                        padding: const EdgeInsets.all(14),
                        margin: const EdgeInsets.only(bottom: 12),
                        color: context.c.primaryC,
                        child: _line(question['passage'] as String),
                      ),
                    _line(question['prompt'] as String, size: 22),
                    const SizedBox(height: 12),
                    for (final (i, option) in (question['options'] as List).indexed)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 7),
                        child: OutlinedButton(
                          onPressed: _checked ? null : () => setState(() => _answer = i),
                          style: OutlinedButton.styleFrom(backgroundColor: _answer == i ? context.c.primaryC : null),
                          child: Semantics(selected: _answer == i, child: _line(option as String)),
                        ),
                      ),
                    if (_checked)
                      Semantics(
                        liveRegion: true,
                        child: Text('${_answer == question['answer'] ? 'صحيح.' : 'راجع الشرح.'} ${question['why']}'),
                      ),
                    const SizedBox(height: 10),
                    FilledButton(
                      onPressed: _answer == null
                          ? null
                          : () => setState(() {
                                if (_checked) {
                                  _step++;
                                  _answer = null;
                                  _checked = false;
                                } else {
                                  _checked = true;
                                  if (_answer == question['answer']) {
                                    final skill = question['skill'] as String;
                                    _correct[skill] = _correct[skill]! + 1;
                                  }
                                }
                              }),
                      child: Text(_checked ? (_step + 1 == questions.length ? 'اعرض النتيجة' : 'السؤال التالي') : 'تحقّق'),
                    ),
                  ],
                ]),
              ),
            );
          },
        ),
      );
}
