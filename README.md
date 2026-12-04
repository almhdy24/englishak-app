# إنجليزك — Android app (ENGLISHAK)

Arabic-first English practice for Sudanese intermediate students (Smile 1–3). Works fully offline; no account; no ads or trackers.

- Flutter app: `lib/` (Riverpod, sqflite, just_audio, record).
- Learning engine (pure Dart, ported 1:1 from the web PHP/JS, tested): `packages/englishak_core/`.
- Content packs exported from the web repo (`../englishak`, `php bin/export-app-pack.php`): `assets/packs/` (book 1 + common, every flavor), `assets/packs_extra/` (books 2–3, `all` flavor only).
- Flavors: `play` (Google Play, no payment UI), `direct` (website APK, books 2–3 downloadable), `all` (website APK, all books bundled).
- Licensing: offline RSA-signed keys, see `docs/03-licensing.md`.

## Docs
`docs/00-plan.md` · `docs/01-packs.md` · `docs/03-licensing.md` · `docs/04-updates.md` · `docs/05-quality.md` · `docs/play-policy-notes.md` · `docs/release-checklist.md` · `docs/PROGRESS.md`

## Light local checks (no builds on the phone)
```bash
(cd packages/englishak_core && dart pub get && dart test && dart analyze)   # pub get first: the app-level pub get can disturb its resolution
dart analyze lib test
flutter test -j 1 test/packs_test.dart
```
Builds run in GitHub Actions (`.github/workflows/android.yml`) on a `v*` tag.

## Generators
`python3 tool/gen_assets.py` (pubspec asset folders) · `dart run tool/gen_tokens.dart` (lib/core/tokens.g.dart from the web tokens).

## Credit
تصميم وبرمجة **ELMAHDI DEV**
