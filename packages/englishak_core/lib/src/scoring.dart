/// Scoring, stars and XP (web: lesson.js finish(), src/content.php stars_for, api/progress.php).
library;

const lessonPassScore = 60;
const challengePass = 70;
const skipcheckPass = 80;
const infoTypes = {'flash', 'read', 'learn', 'dialogue'};

bool isGraded(Map<String, dynamic> it) => !infoTypes.contains(it['t']);

/// first-try correct ÷ graded × 100, rounded; a lesson with no graded items scores 100.
int lessonScore(int gradedFirst, int graded) => graded == 0 ? 100 : (100 * gradedFirst / graded).round();

/// stars_for: 0 if never played, 3 at 90+, 2 at 70+, else 1.
int starsFor(int? score) => score == null ? 0 : (score >= 90 ? 3 : (score >= 70 ? 2 : 1));

bool lessonPassed(int? best) => best != null && best >= lessonPassScore;

/// api/progress.php XP rule: 10 per graded item × score, +10 for a perfect score,
/// halved when repeating a lesson already mastered (best ≥ 90). Info-only lessons count as 1 item at 100.
int lessonXp({required int gradedItems, required int score, int? previousBest}) {
  var items = gradedItems;
  var sc = score.clamp(0, 100);
  if (items == 0) {
    items = 1;
    sc = 100;
  }
  var xp = (items * 10 * sc / 100).round() + (sc == 100 ? 10 : 0);
  if (previousBest != null && previousBest >= 90) xp ~/= 2;
  return xp;
}
