import 'package:englishak_core/englishak_core.dart';
import 'package:test/test.dart';

void main() {
  test('ar_plural (same cases as bin/unit-test.php)', () {
    expect(arPlural(1, 'نجمة', 'نجمتان', 'نجوم', 'نجمة'), 'نجمة');
    expect(arPlural(2, 'نجمة', 'نجمتان', 'نجوم', 'نجمة'), 'نجمتان');
    expect(arPlural(3, 'نجمة', 'نجمتان', 'نجوم', 'نجمة'), contains('نجوم'));
    expect(arPlural(11, 'نجمة', 'نجمتان', 'نجوم', 'نجمة'), contains('نجمة'));
    expect(arPlural(5, 'نجمة', 'نجمتان', 'نجوم', 'نجمة'), '٥ نجوم');
    expect(arPlural(25, 'نجمة', 'نجمتان', 'نجوم', 'نجمة'), '٢٥ نجمة');
    expect(arPlural(103, 'نجمة', 'نجمتان', 'نجوم', 'نجمة'), '١٠٣ نجوم');
    expect(arPlural(100, 'نجمة', 'نجمتان', 'نجوم', 'نجمة'), '١٠٠ نجمة');
  });
  test('display_name with Sudanese compound names', () {
    const cases = {
      'عبد الله محمد أحمد': 'عبد الله',
      'أبو بكر الصديق': 'أبو بكر',
      'فاطمة علي': 'فاطمة',
      'محمد أحمد': 'محمد',
      'آمنة': 'آمنة',
      'خالد عمر محمد': 'خالد',
      'نجلاء إبراهيم': 'نجلاء',
      'ود الحسن': 'ود الحسن',
      'أم كلثوم': 'أم كلثوم',
      'بنت النيل': 'بنت النيل',
      '  ': '',
    };
    cases.forEach((input, want) => expect(displayName(input), want, reason: input));
  });
  test('ar_date with month names and Khartoum time', () {
    final d1 = arDate(DateTime.utc(2026, 1, 15, 10, 30));
    expect(d1, contains('يناير'));
    expect(d1, contains('٢٠٢٦'));
    expect(arDate(DateTime.utc(2026, 11, 25, 8), full: true), 'الأربعاء، ٢٥ نوفمبر ٢٠٢٦');
    expect(arDate(DateTime.utc(2026, 12, 31, 23)), contains('يناير'), reason: '23:00 UTC is 01:00 next day in Khartoum');
    expect(arNum(1990), '١٩٩٠');
  });
}
