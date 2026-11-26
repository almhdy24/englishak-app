import 'dart:math';

import 'package:englishak_core/englishak_core.dart';
import 'package:test/test.dart';

void main() {
  test('stars and pass', () {
    expect(starsFor(null), 0);
    expect(starsFor(59), 1);
    expect(starsFor(70), 2);
    expect(starsFor(89), 2);
    expect(starsFor(90), 3);
    expect(lessonPassed(59), isFalse);
    expect(lessonPassed(60), isTrue);
    expect(lessonScore(7, 8), 88);
    expect(lessonScore(0, 0), 100);
  });
  test('XP same as api/progress.php', () {
    expect(lessonXp(gradedItems: 8, score: 100), 90);
    expect(lessonXp(gradedItems: 8, score: 75), 60);
    expect(lessonXp(gradedItems: 8, score: 100, previousBest: 95), 45);
    expect(lessonXp(gradedItems: 0, score: 0), 20, reason: 'info-only lesson = 1 item at 100 + 10');
  });
  test('norm and typed answers (curly apostrophe, case, punctuation, alt)', () {
    expect(norm('  Don’t  Stop! '), "don't stop");
    final it = {
      't': 'type',
      'a': 'neighbour',
      'alt': ['neighbor']
    };
    expect(checkTyped(it, 'Neighbor.'), isTrue);
    expect(checkTyped(it, 'neighbur'), isFalse);
    expect(
        checkOrder({
          'w': ['I', 'play', 'chess'],
          'a': 'I play chess'
        }, [
          0,
          1,
          2
        ]),
        isTrue);
    expect(
        checkOrder({
          'w': ['I', 'play', 'chess'],
          'a': 'I play chess'
        }, [
          1,
          0,
          2
        ]),
        isFalse);
  });
  test('shuffledOptions keeps the right answer and moves it off index 0 when possible', () {
    final rng = Random(3);
    var moved = 0;
    for (var i = 0; i < 200; i++) {
      final s = shuffledOptions({
        't': 'choice',
        'o': ['right', 'b', 'c'],
        'a': 0
      }, rng);
      expect((s['o'] as List)[s['a'] as int], 'right');
      if (s['a'] != 0) moved++;
    }
    expect(moved, greaterThan(190));
    final info = {'t': 'flash', 'en': 'x'};
    expect(identical(shuffledOptions(info, rng), info), isTrue);
  });
}
