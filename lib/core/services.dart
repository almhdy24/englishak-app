import 'dart:math';

import 'package:englishak_core/englishak_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'audio.dart';
import 'db.dart';
import 'license_service.dart';
import 'packs.dart';
import 'strings.dart';

/// Everything the UI needs, created once at startup (all local, no network).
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
    return AppServices._(db, SqliteStore(db.db), license, packs, strings);
  }

  void _buildEngine() {
    engine = Engine(packs.content, store, canOpenUnit, rng: rng, clock: license.now);
  }

  /// web can_open_unit: free units (unit 1 of every book) or an active license.
  bool canOpenUnit(int unitNo) => unitNo <= strings.freeUnits || license.active;

  /// After activation, a new download or a content update: reload packs (decrypts paid units).
  Future<void> reloadContent() async {
    await packs.load(license.contentKey);
    _buildEngine();
  }

  Future<String> learnerName() async => (await db.get('learner_name')) ?? '';
  Future<bool> soundOn() async => (await db.get('sound')) != '0';
}

/// Overridden in main() with the initialised instance.
final servicesProvider = Provider<AppServices>((ref) => throw UnimplementedError('servicesProvider must be overridden'));

/// Bumped after anything that changes progress, so screens re-read the DB.
final refreshProvider = StateProvider<int>((ref) => 0);

void bumpRefresh(WidgetRef ref) => ref.read(refreshProvider.notifier).state++;
