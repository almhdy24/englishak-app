# إنجليزك — Android app (ENGLISHAK)

Arabic-first English practice for Sudanese intermediate students (SMILE Books 7–9). Learning works offline without an account. Optional account pairing exchanges best lesson scores and recovers a valid subscription. No ads or trackers.

- Flutter app: `lib/` (Riverpod, sqflite, just_audio, record).
- Learning engine (pure Dart, ported 1:1 from the web PHP/JS, tested): `packages/englishak_core/`.
- In Settings, use «مزامنة التقدم» with a one-time code from the same website account. Sync and license recovery run when requested. The installation stays associated with the original learner to prevent sharing scores with another account.
- The offline curriculum guide uses the same lesson data as the website. It includes the published unit order, ten original practice lessons and a best score saved locally for each lesson.
- Content packs exported from the web repo (`../englishak`, `php bin/export-app-pack.php`): `assets/packs/` — all three books + common, bundled in every flavor (fully offline).
- Flavors: `play` (Google Play: key entry only — no purchase flow, prices, website or WhatsApp mention), `direct` (website APK: also shows how to get a key + WhatsApp support).
- Unreviewed journey facts and tips are hidden until `"approved": true` (web repo `docs/teacher-approval.md`).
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
