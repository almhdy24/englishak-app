import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:englishak/core/audio.dart';
import 'package:englishak/core/db.dart';
import 'package:englishak/core/services.dart';
import 'package:englishak/core/theme.dart';
import 'package:englishak/features/study/study_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _StudyDb extends Fake implements AppDb {
  final values = <String, String>{};

  @override
  Future<String?> get(String k) async => values[k];

  @override
  Future<void> set(String k, String v) async => values[k] = v;
}

class _StudyAudio extends Fake implements AudioService {
  @override
  final currentTrack = ValueNotifier<String?>(null);
}

class _StudyServices extends Fake implements AppServices {
  @override
  final db = _StudyDb();

  @override
  final audio = _StudyAudio();
}

void main() {
  testWidgets('Study is readable on a narrow RTL screen and remembers the best score', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final services = _StudyServices();
    final study = jsonDecode(File('assets/field/curriculum.json').readAsStringSync()) as Map<String, dynamic>;
    final boundary = GlobalKey();

    Widget app(Key lessonKey, {Brightness brightness = Brightness.light}) => ProviderScope(
          overrides: [servicesProvider.overrideWithValue(services)],
          child: MaterialApp(
            theme: buildTheme(brightness),
            locale: const Locale('ar'),
            supportedLocales: const [Locale('ar')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: RepaintBoundary(
              key: boundary,
              child: Scaffold(
                appBar: AppBar(title: const Text('دليل المنهج')),
                body: StudyLesson(key: lessonKey, entry: study['smile2'] as Map<String, dynamic>),
              ),
            ),
          ),
        );

    // Optional capture from the actual Flutter widget tree.
    const capture = String.fromEnvironment('EAK_CAPTURE_STUDY');
    if (capture.isNotEmpty) {
      await tester.runAsync(() async {
        await (FontLoader('EnglishakArabic')..addFont(Future.value(ByteData.sublistView(File('assets/fonts/EnglishakArabic-Regular.ttf').readAsBytesSync()))))
            .load();
        final icons = File('build/unit_test_assets/fonts/MaterialIcons-Regular.otf');
        if (icons.existsSync()) {
          await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())))).load();
        }
        await (FontLoader('Andika')..addFont(Future.value(ByteData.sublistView(File('assets/fonts/Andika-Regular.ttf').readAsBytesSync())))).load();
      });
    }
    await tester.pumpWidget(app(const ValueKey(1)));
    await tester.pumpAndSettle();
    expect(Directionality.of(tester.element(find.text('ماء لحديقة المدرسة'))), TextDirection.rtl);
    expect(tester.widget<Text>(find.text('Water for the school garden')).textDirection, TextDirection.ltr);
    if (capture.isNotEmpty) {
      await tester.runAsync(() => precacheImage(const AssetImage('assets/field/garden.webp'), tester.element(find.byType(StudyLesson))));
      await tester.pumpAndSettle();
      final render = boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await render.toImage(pixelRatio: 2);
        final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
        File(capture).writeAsBytesSync(bytes.buffer.asUint8List());
        image.dispose();
      });
    }

    Future<void> choose(String label) async {
      final option = find.widgetWithText(OutlinedButton, label);
      await tester.scrollUntilVisible(option, 260, scrollable: find.byType(Scrollable).first);
      await Scrollable.ensureVisible(tester.element(option), alignment: .55);
      await tester.pumpAndSettle();
      await tester.tap(option);
      await tester.pumpAndSettle();
    }

    await tester.tap(find.widgetWithText(ChoiceChip, 'التدريب'));
    await tester.pumpAndSettle();
    Future<void> press(String label) async {
      final button = find.widgetWithText(FilledButton, label);
      await Scrollable.ensureVisible(tester.element(button), alignment: .55);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    expect(find.text('not enough'), findsNothing);
    await choose('To keep the soil damp.');
    await press('تحقّق من إجابتك');
    expect(find.textContaining('ممتاز! إجابتك صحيحة'), findsOneWidget);
    await press('السؤال التالي');
    await choose('too much');
    await press('تحقّق من إجابتك');
    expect(find.textContaining('اقرأ الشرح'), findsOneWidget);
    await press('اعرض نتيجتك');
    expect(await services.db.get('field_best_garden'), '1');
    final review = find.widgetWithText(OutlinedButton, 'راجع الأسئلة الصعبة');
    await Scrollable.ensureVisible(tester.element(review), alignment: .55);
    await tester.pumpAndSettle();
    await tester.tap(review);
    await tester.pumpAndSettle();
    expect(find.text('السؤال ١ من ١'), findsOneWidget);
    await choose('not enough');
    await press('تحقّق من إجابتك');
    await press('اعرض نتيجتك');
    expect(await services.db.get('field_best_garden'), '2');

    await tester.pumpWidget(app(const ValueKey(2), brightness: Brightness.dark));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'التدريب'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.textContaining('أفضل نتيجة على هذا الجهاز'), 260, scrollable: find.byType(Scrollable).first);
    expect(find.text('أفضل نتيجة على هذا الجهاز: ٢ من ٢.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
