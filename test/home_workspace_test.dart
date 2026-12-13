import 'dart:convert';
import 'dart:math';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:englishak/core/audio.dart';
import 'package:englishak/core/db.dart';
import 'package:englishak/core/feedback.dart';
import 'package:englishak/core/learning_profile.dart';
import 'package:englishak/core/license_service.dart';
import 'package:englishak/core/packs.dart';
import 'package:englishak/core/services.dart';
import 'package:englishak/core/strings.dart';
import 'package:englishak/core/theme.dart';
import 'package:englishak/features/home/home_screen.dart';
import 'package:englishak/features/lesson/lesson_screen.dart';
import 'package:englishak/features/lesson/item_views.dart';
import 'package:englishak/features/lesson/exercise_views.dart';
import 'package:englishak_core/englishak_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _OfflineAudio extends Fake implements AudioService {
  @override
  final PackService packs;
  final clips = <String>[];
  _OfflineAudio(this.packs);

  @override
  final currentTrack = ValueNotifier<String?>(null);
  @override
  double get speed => 1;
  @override
  Duration? get duration => null;
  @override
  Stream<PlayerState> get playerState => const Stream.empty();
  @override
  Stream<Duration> get position => const Stream.empty();
  @override
  Future<void> stop() async {}
  @override
  Future<bool> play(String book, String? path) async =>
      path != null && await packs.readFile(book, path, null) != null;
  @override
  Future<bool> playControlled(String book, String path) async {
    if (!await play(book, path)) return false;
    clips.add(path);
    return true;
  }
}

class _HomeServices extends Fake implements AppServices {
  @override
  final AppDb db;
  @override
  final SqliteStore store;
  @override
  final PackService packs;
  @override
  final LicenseService license;
  @override
  final Strings strings;
  @override
  final rng = Random(32);
  @override
  late final _OfflineAudio audio = _OfflineAudio(packs);
  @override
  late final Engine engine =
      Engine(packs.content, store, canOpenUnit, clock: license.now);

  _HomeServices(this.db, this.packs, this.license, this.strings)
      : store = SqliteStore(db.db);

  @override
  bool canOpenUnit(int unitNo) => unitNo <= strings.freeUnits;
}

void main() {
  sqfliteFfiInit();

  testWidgets('workspace opens a saved lesson path offline at a narrow width',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final directory = Directory.systemTemp.createTempSync('eak-workspace-');
    addTearDown(() => directory.deleteSync(recursive: true));

    const capture = String.fromEnvironment('EAK_CAPTURE_HOME');
    final services = (await tester.runAsync(() async {
      final db =
          await AppDb.open(inMemoryDatabasePath, factory: databaseFactoryFfi);
      addTearDown(db.db.close);
      final key = await LicenseService.loadPublicKey(rootBundle);
      final license = LicenseService(db, key);
      await license.load();
      final packs = PackService(rootBundle, key, directory.path);
      await packs.load(null);
      await db.set('resume_lesson', 'smile1-u1-l2');
      if (capture.isNotEmpty) {
        final font = FontLoader('EnglishakArabic');
        for (final weight in ['400', '700']) {
          font.addFont(Future.value(ByteData.sublistView(
              File('assets/fonts/NotoSansArabic-$weight.ttf')
                  .readAsBytesSync())));
        }
        await font.load();
        await (FontLoader('Andika')
              ..addFont(Future.value(ByteData.sublistView(
                  File('assets/fonts/Andika-Regular.ttf').readAsBytesSync()))))
            .load();
        final icons =
            File('build/unit_test_assets/fonts/MaterialIcons-Regular.otf');
        if (icons.existsSync()) {
          await (FontLoader('MaterialIcons')
                ..addFont(Future.value(
                    ByteData.sublistView(icons.readAsBytesSync()))))
              .load();
        }
      }
      return _HomeServices(db, packs, license, await Strings.load(rootBundle));
    }))!;

    final feedback = LearningFeedback(services.db);
    addTearDown(feedback.dispose);
    await tester.runAsync(() async {
      expect(feedback.enabled(FeedbackSetting.sound), isFalse);
      expect(feedback.enabled(FeedbackSetting.haptic), isFalse);
      await feedback.change(FeedbackSetting.motion, true);
      expect(
          (await services.db.getJson('learning_feedback'))?['motion'], isTrue);
    });
    final profiles = ProviderContainer(
        overrides: [servicesProvider.overrideWithValue(services)]);
    addTearDown(profiles.dispose);
    final profile = await tester
        .runAsync(() => profiles.read(learningProfileProvider.future));
    expect(profile?.mastery, 'مستكشف');
    expect(profile?.xp, 0);
    expect(profile?.weekly.goal, greaterThan(0));
    expect(profile?.badges.length, 5);

    final boundary = GlobalKey();
    await tester.pumpWidget(ProviderScope(
      overrides: [servicesProvider.overrideWithValue(services)],
      child: MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: buildTheme(Brightness.light),
        home: RepaintBoundary(key: boundary, child: const HomeScreen()),
      ),
    ));
    Future<void> flush() async {
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    await flush();
    expect(find.text('تابع درسك'), findsOneWidget);
    if (capture.isNotEmpty) {
      final repaint =
          boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await repaint.toImage(pixelRatio: 2);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        File(capture).writeAsBytesSync(png!.buffer.asUint8List());
        image.dispose();
      });
    }
    await tester.tap(find.text('دروسي'));
    await flush();
    expect(find.text('مسار التدريب'), findsOneWidget);
    expect(find.byType(ExpansionTile), findsWidgets);
    await tester.tap(find.text('الاستماع'));
    await flush();
    final clip = find.widgetWithText(ListTile, 'cousin');
    await tester.ensureVisible(clip);
    await tester.tap(clip);
    await tester.pumpAndSettle();

    await flush();
    expect(services.audio.clips, anyElement(endsWith('/cousin.ogg')));
    await tester.tap(find.byTooltip('إعادة التشغيل'));
    await flush();
    expect(services.audio.clips.where((path) => path.endsWith('/cousin.ogg')),
        hasLength(2));
    expect(await tester.runAsync(services.engine.progressMap), isEmpty);
    Navigator.of(tester.element(find.byType(BottomSheet))).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.text('تقدّمي'));
    await flush();
    final report = find.text('ملخص الأسبوع لولي الأمر');
    await tester.scrollUntilVisible(report, 180,
        scrollable: find.byType(Scrollable).first);
    expect(report, findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
      'student completes an offline lesson and recovers a first-attempt mistake',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final directory = Directory.systemTemp.createTempSync('eak-studio-');
    addTearDown(() => directory.deleteSync(recursive: true));
    // Keep FFI callbacks in this isolate so each transaction can be pumped by the widget test.
    final factory = createDatabaseFactoryFfi(noIsolate: true);
    final catalog =
        jsonDecode(File('assets/studio/activities.json').readAsStringSync())
            as Map<String, dynamic>;
    const capture = String.fromEnvironment('EAK_CAPTURE_LESSON');
    final services = (await tester.runAsync(() async {
      final db = await AppDb.open(inMemoryDatabasePath, factory: factory);
      addTearDown(db.db.close);
      final key = await LicenseService.loadPublicKey(rootBundle);
      final license = LicenseService(db, key);
      await license.load();
      final packs = PackService(rootBundle, key, directory.path);
      await packs.load(null);
      if (capture.isNotEmpty) {
        await (FontLoader('EnglishakArabic')
              ..addFont(rootBundle.load('assets/fonts/NotoSansArabic-400.ttf')))
            .load();
        await (FontLoader('Andika')
              ..addFont(rootBundle.load('assets/fonts/Andika-Regular.ttf')))
            .load();
        final icons =
            File('build/unit_test_assets/fonts/MaterialIcons-Regular.otf');
        if (icons.existsSync()) {
          await (FontLoader('MaterialIcons')
                ..addFont(Future.value(
                    ByteData.sublistView(icons.readAsBytesSync()))))
              .load();
        }
      }
      return _HomeServices(db, packs, license, await Strings.load(rootBundle));
    }))!;
    final boundary = GlobalKey();
    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pump();
      if (find.byType(CircularProgressIndicator).evaluate().isEmpty) {
        await tester.pumpAndSettle();
      }
    }

    Future<void> flush() async {
      for (var i = 0; i < 8; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 45));
      }
    }

    Widget lessonApp() => ProviderScope(
          overrides: [servicesProvider.overrideWithValue(services)],
          child: MaterialApp(
            locale: const Locale('ar'),
            supportedLocales: const [Locale('ar')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: buildTheme(Brightness.light),
            home: RepaintBoundary(
                key: boundary,
                child:
                    const LessonScreen(mode: 'lesson', keyId: 'smile1-u1-l1')),
          ),
        );
    await tester.pumpWidget(lessonApp());
    await flush();
    final raw = services.packs.content.lessonItems('smile1-u1', 'l1');
    final session = studioSequence(catalog, 'smile1-u1-l1', raw)
        .map((it) => studioItem(catalog, it));
    const miss = 's1u1l1-10';
    Future<void> answer(Map<String, dynamic> item, {bool wrong = false}) async {
      switch (item['t']) {
        case 'flash':
          await tap(find.text('التالي'));
          return;
        case 'choice':
        case 'fill':
          if (item['activity'] == 'listen') {
            await tap(find.text('استمع'));
            await flush();
            expect(services.audio.clips, isNotEmpty);
          }
          final options = item['o'] as List;
          final index = item['a'] as int;
          final label =
              options[wrong ? (index + 1) % options.length : index] as String;
          final visual = (item['visuals'] as Map?)?[label] as List?;
          await tap(visual == null
              ? find.text(label)
              : find.bySemanticsLabel(visual[1] as String));
        case 'match':
          for (final pair in item['pairs'] as List) {
            await tap(find.text(pair[0] as String));
            await tap(find.text(pair[1] as String));
          }
          await tap(find.text('التالي'));
          return;
        case 'tiles':
          for (final letter in (item['a'] as String).split('')) {
            final available = find.byWidgetPredicate((w) =>
                w is ExerciseTile &&
                w.onTap != null &&
                !w.selected &&
                w.child is Text &&
                (w.child as Text).data == letter);
            await tap(available.first);
          }
          if (capture.isNotEmpty) {
            final render = boundary.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
            await tester.runAsync(() async {
              final image = await render.toImage(pixelRatio: 2);
              final bytes =
                  (await image.toByteData(format: ui.ImageByteFormat.png))!;
              File(capture).writeAsBytesSync(bytes.buffer.asUint8List());
              image.dispose();
            });
          }
        case 'order':
          for (final word in (item['a'] as String).split(' ')) {
            await tap(find.widgetWithText(ActionChip, word).last);
          }
        default:
          fail('Unexpected activity ${item['id']}');
      }
      await tap(find.text('تحقق'));
      if (wrong) {
        await flush();
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(lessonApp());
        await flush();
        final restored = tester.widget<ItemView>(find.byType(ItemView));
        expect(restored.item['id'], item['id']);
        expect(restored.locked, isTrue);
      }
      await tap(find.text('التالي'));
    }

    for (final item in session) {
      expect(tester.widget<ItemView>(find.byType(ItemView)).item['id'],
          item['id']);
      await answer(item, wrong: item['id'] == miss);
    }
    await answer(session.firstWhere((item) => item['id'] == miss));
    for (var i = 0; i < 8 && find.text('أحسنت!').evaluate().isEmpty; i++) {
      await flush();
    }
    expect(find.text('أحسنت!'), findsOneWidget);
    final progress = await tester.runAsync(services.engine.progressMap);
    expect(progress?['smile1-u1-l1'], 83);
    expect(await tester.runAsync(services.store.mistakesCount), 1);
    expect(tester.takeException(), isNull);
  });
}

void registerTownTest() {
  sqfliteFfiInit();
  testWidgets('town practice resumes a wrong choice and offers guided recall',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final directory = Directory.systemTemp.createTempSync('eak-studio-');
    addTearDown(() => directory.deleteSync(recursive: true));
    // Keep FFI callbacks in this isolate so each transaction can be pumped by the widget test.
    final factory = createDatabaseFactoryFfi(noIsolate: true);

    const capture = String.fromEnvironment('EAK_MATRIX');
    var services = (await tester.runAsync(() async {
      final db =
          await AppDb.open('${directory.path}/town.db', factory: factory);
      addTearDown(() async {
        if (db.db.isOpen) {
          await db.db.close();
        }
      });
      final key = await LicenseService.loadPublicKey(rootBundle);
      final license = LicenseService(db, key);
      await license.load();
      final packs = PackService(rootBundle, key, directory.path);
      await packs.load(null);
      if (capture.isNotEmpty) {
        await (FontLoader('EnglishakArabic')
              ..addFont(rootBundle.load('assets/fonts/NotoSansArabic-400.ttf'))
              ..addFont(rootBundle.load('assets/fonts/NotoSansArabic-700.ttf')))
            .load();
        await (FontLoader('Andika')
              ..addFont(rootBundle.load('assets/fonts/Andika-Regular.ttf')))
            .load();
        final icons =
            File('build/unit_test_assets/fonts/MaterialIcons-Regular.otf');
        if (icons.existsSync()) {
          await (FontLoader('MaterialIcons')
                ..addFont(Future.value(
                    ByteData.sublistView(icons.readAsBytesSync()))))
              .load();
        }
      }
      return _HomeServices(db, packs, license, await Strings.load(rootBundle));
    }))!;
    var brightness = Brightness.light;
    double scale = 1;
    Widget screen = const LessonScreen(mode: 'lesson', keyId: 'smile2-u1-l1');
    final boundary = GlobalKey();
    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pump();
      if (find.byType(CircularProgressIndicator).evaluate().isEmpty) {
        await tester.pumpAndSettle();
      }
    }

    Future<void> flush() async {
      for (var i = 0; i < 8; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 45));
      }
    }

    Widget lessonApp() => ProviderScope(
          overrides: [servicesProvider.overrideWithValue(services)],
          child: MaterialApp(
            locale: const Locale('ar'),
            supportedLocales: const [Locale('ar')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: buildTheme(brightness),
            themeAnimationDuration: Duration.zero,
            builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: child!),
            home: RepaintBoundary(key: boundary, child: screen),
          ),
        );

    Future<void> matrix(String name) async {
      if (capture.isEmpty) return;
      for (final w in [320, 360, 412]) {
        for (final theme in Brightness.values) {
          for (final factor in [1.0, 1.5, 2.0]) {
            brightness = theme;
            scale = factor;
            await tester.binding.setSurfaceSize(Size(w.toDouble(), 780));
            await tester.pumpWidget(lessonApp());
            for (var frame = 0; frame < 4; frame++) {
              await tester.pump(const Duration(milliseconds: 150));
            }
            expect(find.byType(CircularProgressIndicator), findsNothing);
            final render = boundary.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
            await tester.runAsync(() async {
              final image = await render.toImage();
              final data =
                  await image.toByteData(format: ui.ImageByteFormat.png);
              File('$capture/$name-$w-${theme.name}-$factor.png')
                  .writeAsBytesSync(data!.buffer.asUint8List());
              image.dispose();
            });
          }
        }
      }
      scale = 1;
      brightness = Brightness.light;
      await tester.pumpWidget(lessonApp());
      await tester.pumpAndSettle();
    }

    expect(readMode(null), ThemeMode.light);
    await tester.pumpWidget(lessonApp());
    await flush();
    for (var i = 0; i < 8 && find.text('bakery').evaluate().isEmpty; i++) {
      await flush();
    }
    expect(find.text('bakery'), findsOneWidget);
    await matrix('word');
    for (final word in ['bakery', 'library', 'pharmacy']) {
      expect(find.text(word), findsOneWidget);
      await tap(find.text('التالي'));
    }
    expect(find.text('مخبز'), findsNothing);
    expect(tester.widget<Text>(find.text('At the library')).textDirection,
        TextDirection.ltr);
    await tap(find.text('At the library'));
    await matrix('question');
    await tap(find.text('تحقق'));
    await flush();
    await tester.pumpWidget(const SizedBox.shrink());
    services = (await tester.runAsync(() async {
      await services.db.db.close();
      final db =
          await AppDb.open('${directory.path}/town.db', factory: factory);
      addTearDown(db.db.close);
      final license =
          LicenseService(db, await LicenseService.loadPublicKey(rootBundle));
      await license.load();
      return _HomeServices(db, services.packs, license, services.strings);
    }))!;
    await tester.pumpWidget(lessonApp());
    await flush();
    expect(find.textContaining('المكتبة مكان'), findsOneWidget);
    await matrix('hint');
    await tap(find.text('حاول مجددًا'));
    await tap(find.text('At the pharmacy'));
    await tap(find.text('تحقق'));
    expect(find.text('We buy fresh bread from the bakery.'), findsOneWidget);
    await tap(find.text('جرّب خيارين'));
    expect(find.byType(ExerciseTile), findsNWidgets(2));
    await tap(find.text('At the bakery'));
    await tap(find.text('تحقق'));
    await flush();
    expect(find.textContaining('نشتري الخبز'), findsOneWidget);
    final evidence = await tester
        .runAsync(() => services.db.getJson('practice:smile2-u1-l1'));
    expect(evidence?['s2u1l1-07:assisted'], true);
    screen = const HomeScreen();
    await tester.pumpWidget(lessonApp());
    await flush();
    await matrix('home');
    await tap(find.byTooltip('الوضع الداكن'));
    await flush();
    expect(
        readMode(await tester
            .runAsync<String?>(() => services.db.get('theme_mode'))),
        ThemeMode.dark);
    await tap(find.text('دروسي'));
    await flush();
    await matrix('units');
    screen = const LessonScreen(mode: 'lesson', keyId: 'smile2-u1-l1');
    await tester.pumpWidget(lessonApp());
    await flush();
    await tap(find.text('التالي'));
    await tap(find.text('استمع'));
    await flush();
    await tap(find.text('library'));
    await tap(find.text('تحقق'));
    await tap(find.text('التالي'));
    for (final word in ['mosque', 'market', 'park']) {
      expect(find.text(word), findsOneWidget);
      await tap(find.text('التالي'));
    }
    expect(find.text('I borrow books from the ___.'), findsOneWidget);
    await tap(find.text('library'));
    await tap(find.text('تحقق'));
    await tap(find.text('التالي'));
    final tiles = find.byType(ExerciseTile);
    final order = tester
        .widgetList<ExerciseTile>(tiles)
        .map((tile) => (tile.child as Text).data)
        .toList();
    expect(order.length, 8);
    await tap(find.text('غطِّ البطاقات وابدأ'));
    for (final pair in tester
        .widget<ItemView>(find.byType(ItemView))
        .item['pairs'] as List) {
      for (final word in pair) {
        await tap(tiles.at(order.indexOf(word)));
      }
    }
    await tap(find.text('التالي'));
    await tap(find.text('o'));
    await tap(find.text('تحقق'));
    await tap(find.text('التالي'));
    for (final word in 'We visit the market every Friday'.split(' ')) {
      await tap(find.widgetWithText(ActionChip, word).last);
    }
    await tap(find.text('تحقق'));
    await tap(find.text('التالي'));
    for (var i = 0; i < 8 && find.text('أحسنت!').evaluate().isEmpty; i++) {
      await flush();
    }
    expect(find.text('أحسنت!'), findsOneWidget);
    final progress = await tester.runAsync(services.engine.progressMap);
    expect(progress?['smile2-u1-l1'], 83);
    expect(await tester.runAsync(services.store.mistakesCount), 1);
    final stored = await tester
        .runAsync(() => services.db.getJson('practice:smile2-u1-l1'));
    expect(stored?['s2u1l1-10:later'], true);
    expect(
        await tester.runAsync<String?>(() => services.db.get('resume_lesson')),
        isNull);
  });
}
