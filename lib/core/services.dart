import 'package:flutter/material.dart' show ThemeMode;
import 'dart:math';

import 'dart:convert';
import 'dart:io' show HttpDate;

import 'package:englishak_core/englishak_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'audio.dart';
import 'config.dart';
import 'db.dart';
import 'license_service.dart';
import 'packs.dart';
import 'strings.dart';

/// Everything the UI needs, created once at startup. All local; the only network use is the
/// optional promo check and user-started content updates.
class AppServices {
  final AppDb db;
  final SqliteStore store;
  final LicenseService license;
  final PackService packs;
  final Strings strings;
  late final AudioService audio;
  late Engine engine;
  final Random rng = Random();

  AppServices._(this.db, this.store, this.license, this.packs, this.strings) {
    audio = AudioService(packs, () => license.contentKey);
    _buildEngine();
  }

  static Future<AppServices> init() async {
    final docs = await getApplicationDocumentsDirectory();
    final db = await AppDb.open(p.join(docs.path, 'englishak.db'));
    final pub = await LicenseService.loadPublicKey(rootBundle);
    final license = LicenseService(db, pub);
    await license.load();
    final strings = await Strings.load(rootBundle);
    final packs = PackService(rootBundle, pub, docs.path);
    await packs.load(license.contentKey);
    final services =
        AppServices._(db, SqliteStore(db.db), license, packs, strings);
    await services.audio
        .setSpeed(double.tryParse(await db.get('audio_speed') ?? '') ?? 1);
    return services;
  }

  void _buildEngine() {
    engine =
        Engine(packs.content, store, canOpenUnit, rng: rng, clock: license.now);
  }

  /// web can_open_unit: free units (unit 1 of every book) or an active license.
  bool canOpenUnit(int unitNo) => unitNo <= strings.freeUnits || license.active;

  /// After activation, a new download or a content update: reload packs (decrypts paid units).
  Future<void> reloadContent() async {
    await packs.load(license.contentKey);
    _buildEngine();
  }

  /// Launch-period check: at most every 12 hours, only when online, no user data sent.
  /// Returns true when access changed (screens should refresh).
  Future<bool> checkPromo({bool force = false}) async {
    if (!onlineFeaturesConfigured) return false;
    final now = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
    final last = int.tryParse(await db.get('promo_checked_at') ?? '') ?? 0;
    if (!force && now - last < 12 * 3600 && now >= last) return false;
    try {
      final r = await http
          .get(Uri.parse('$siteUrl/api/app-promo.php'))
          .timeout(const Duration(seconds: 8));
      if (r.statusCode != 200) return false;
      final date = r.headers['date'];
      if (date != null) {
        try {
          await license.trustServerTime(HttpDate.parse(date));
        } catch (_) {}
      }
      final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      if (j['ok'] != true) return false;
      await db.set('promo_checked_at', '$now');
      final changed = await license
          .applyPromo(j['active'] == true ? j['key'] as String? : null);
      if (changed) await reloadContent();
      return changed;
    } catch (_) {
      return false; // offline or server down: keep the current state (a stored promo still ends at its expiry)
    }
  }

  Future<void> setAudioSpeed(double speed) async {
    await audio.setSpeed(speed);
    await db.set('audio_speed', speed.toString());
  }

  Future<String> learnerName() async => (await db.get('learner_name')) ?? '';
  Future<bool> soundOn() async => (await db.get('sound')) != '0';
}

/// Overridden in main() with the initialised instance.
final servicesProvider = Provider<AppServices>(
    (ref) => throw UnimplementedError('servicesProvider must be overridden'));

/// Bumped after anything that changes progress, so screens re-read the DB.
final refreshProvider = StateProvider<int>((ref) => 0);

void bumpRefresh(WidgetRef ref) => ref.read(refreshProvider.notifier).state++;

final themeModeProvider = StateProvider<ThemeMode>((ref) => ThemeMode.light);
ThemeMode readMode(String? name) => ThemeMode.values
    .firstWhere((mode) => mode.name == name, orElse: () => ThemeMode.light);
Future<void> selectMode(WidgetRef ref, ThemeMode mode) async {
  ref.read(themeModeProvider.notifier).state = mode;
  await ref.read(servicesProvider).db.set('theme_mode', mode.name);
}
