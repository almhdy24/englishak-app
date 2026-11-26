/// Arabic helpers ported from web src/lang.php (same rules, same test cases).
library;

const _arDigits = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];

/// 123 → ١٢٣
String arNum(int n) => n.toString().split('').map((c) {
      final d = int.tryParse(c);
      return d == null ? c : _arDigits[d];
    }).join();

/// Arabic plural forms: 1 → one, 2 → two, 3–10 → few (with number), 11–99 → many (with number).
/// (The web helper checked the last digit only; fixed in both repos so 25 → '٢٥ نجمة'.)
/// arPlural(5, 'نجمة', 'نجمتان', 'نجوم', 'نجمة') → '٥ نجوم'
String arPlural(int n, String one, String two, String few, String many) {
  final abs = n.abs();
  if (abs == 1) return one;
  if (abs == 2) return two;
  final mod100 = abs % 100;
  if (mod100 >= 11 && mod100 <= 19) return '${arNum(n)} $many';
  if (mod100 >= 3 && mod100 <= 10) return '${arNum(n)} $few'; // ١٠٣ نجوم، لكن ٢٥ نجمة
  return '${arNum(n)} $many';
}

const arMonths = [
  'يناير',
  'فبراير',
  'مارس',
  'أبريل',
  'مايو',
  'يونيو',
  'يوليو',
  'أغسطس',
  'سبتمبر',
  'أكتوبر',
  'نوفمبر',
  'ديسمبر',
];
const arWeekdays = {
  DateTime.sunday: 'الأحد',
  DateTime.monday: 'الاثنين',
  DateTime.tuesday: 'الثلاثاء',
  DateTime.wednesday: 'الأربعاء',
  DateTime.thursday: 'الخميس',
  DateTime.friday: 'الجمعة',
  DateTime.saturday: 'السبت',
};

/// Khartoum is UTC+2 all year (no DST). Converts a UTC time to Khartoum wall time.
DateTime toKhartoum(DateTime utc) => utc.toUtc().add(const Duration(hours: 2));

/// "١٥ يناير ٢٠٢٦" or with [full] "الخميس، ١٥ يناير ٢٠٢٦". Input is UTC (like the web helper).
String arDate(DateTime utc, {bool full = false}) {
  final d = toKhartoum(utc);
  final s = '${arNum(d.day)} ${arMonths[d.month - 1]} ${arNum(d.year)}';
  return full ? '${arWeekdays[d.weekday]}، $s' : s;
}

const _compound = ['عبد', 'عبدال', 'أبو', 'ابو', 'أم', 'ام', 'بنت', 'ود', 'ابن'];

/// Display name from a full name; keeps Sudanese compound prefixes (عبد الله، أبو بكر، ود الحسن).
String displayName(String full) {
  final t = full.trim();
  if (t.isEmpty) return '';
  final parts = t.split(RegExp(r'\s+'));
  if (parts.length == 1) return parts.first;
  if (_compound.contains(parts[0])) return '${parts[0]} ${parts[1]}';
  return parts.first;
}
