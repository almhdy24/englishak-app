# ENGLISHAK app — PROGRESS (resume from the first non-done item)

Shell note (Termux): `find`/`grep` are broken shell functions; use `command find` / `command grep`.
Memory: ~700 MB–1 GB free. Never run flutter build/gradle locally. Light runs that work here: `dart test` (core),
`dart analyze lib test`, `flutter test -j 1 <file>`. store_test needs Termux's SQLite: temporarily append
`hooks: user_defines: sqlite3: {source: system, name: /data/data/com.termux/files/usr/lib/libsqlite3.so}` to pubspec.yaml, run, then `git checkout pubspec.yaml`.

| Phase | Task | Status |
|---|---|---|
| 0 | Read web project, docs/00-plan.md | done |
| 1 | bin/export-app-pack.php + verify + keygen (web repo), packs exported, sizes → docs/01-packs.md | done |
| 2 | englishak_core (pure Dart): engine port + 32 tests incl. PHP cross-fixtures | done |
| 2 | Flutter app: core services, sqflite store (no UPSERT), tokens generator, fonts | done |
| 2 | Screens: home, lesson runner (all modes), items, challenge, exam, games ×6, journey, tips, recorder, summary, settings, activation, downloads | done |
| 2 | Flutter tests: packs_test (6 pass locally), store_test (2 pass locally with Termux SQLite) | done |
| 3 | Android project files: flavors play/direct/all, signing from env/key.properties, manifest (no AD_ID, no backup), icon + splash | done |
| 3 | Web: app-key.php (students), key appended to approve/extend WhatsApp, Khartoum-time fix, bin/test-app-license.php (8 pass), privacy.php app section | done |
| 3 | docs/03-licensing.md, docs/play-policy-notes.md | done |
| 4 | Downloads/updates (lib/core/downloads.dart) + docs/04-updates.md; sync designed in 03-licensing.md, not wired | done |
| 5 | A11y (≥15 sp, contrast AA light+dark fixed, semantics), image LRU, docs/05-quality.md | done |
| 6 | .github/workflows/android.yml, docs/release-checklist.md, README | done |
| 7 | Final double-check (all checks re-run from scratch 2026-12-04) + report | done |

## Decisions
- Pure Dart core package (`packages/englishak_core`) so logic is tested with `dart test` on the phone.
- sqflite (no codegen) and Riverpod 2 (no codegen). UPSERT replaced by update-then-insert (Android 8–10 ship SQLite < 3.24).
- One RSA-2048 key (web `data/keys/`, git-ignored) signs licenses and pack manifests; app embeds only `assets/keys/app.pub.pem`.
- License: `EAK1.<b64url payload>.<b64url sig>`; payload {v, lid, iat, exp=paid_until, scope:"all-books", dh?, ck}. ck = content key → per-book AES-256-CTR key HMAC(ck,"eak-pack:"+book), IV sha256(version|path)[0:16].
- Paid unit lesson text (units/uN.json) is encrypted too (the web never sends locked items either).
- Audio Opus 32 kbps mono; all three books = 15.2 MB. Flavors: play, direct (book 1 bundled, 2–3 downloadable), all (3 books bundled).
- Fonts: the web's "Noto Sans/Kufi Arabic" files are actually Noto Naskh Arabic (Kufi is a duplicate); app uses family "Naskh" + Andika Latin subset.
- Web fix carried to the app: ar_plural used the last digit; 25 → "٢٥ نجمة" now (web bin/unit-test.php updated).
- QR scanning dropped (ML Kit telemetry vs no-trackers rule); paste-only activation.
- Update checks only when the student opens 'الكتب والتحديثات' (no background network).
- Same applicationId for all flavors (one install per device).
- SITE_URL via --dart-define (domain unknown = open question); empty → downloads/updates hidden.

## Files touched
- Web repo: bin/app-keygen.php, bin/export-app-pack.php, bin/verify-app-pack.php, bin/make-app-test-fixtures.php, src/learning.php (app_* helpers, app_license_issue), src/lang.php, bin/unit-test.php, .gitignore (build/)
- App: android/**, .github/workflows/android.yml, README.md, docs/03..05, play-policy-notes.md, release-checklist.md, pubspec.yaml, analysis_options.yaml, tool/gen_assets.py, tool/gen_tokens.dart, assets/{keys,packs,packs_extra,fonts}, lib/**, packages/englishak_core/**, test/**, docs/00-plan.md, docs/01-packs.md

## Owner decisions applied (2026-12-07)
| Task | Status |
|---|---|
| SITE_URL https://englishak.almhdy24.com as default in config.dart + workflow (repo variable can override; build fails if not https) | done |
| Play = consumption-only: key entry only, no price/website/WhatsApp/support/privacy URL/credit link in `play` | done |
| Bundle all three books in both flavors; `all` flavor removed; encryption verified; book.json audio-map leak fixed (web exporter + verifier + app merge + test) | done |
| Key custody: keys refused inside web root, config entries, data/keys/.htaccess, release-guard.php, docs/app-keys-custody.md (web) | done |
| Approval flags: journey stops + tips hidden until "approved": true (web journey.php/tips + app); DraftFlag removed; common pack updatable | done |
| QR: stays paste-only | done |
| Live site check: HTTPS ok; /privacy.php 404 (site not deployed); directory listing on and a production zip publicly downloadable in the current web root → owner to delete + `Options -Indexes` | reported |

## Launch month (2026-12-07)
| Task | Status |
|---|---|
| Web: settings table, promo_set/promo_active, has_access during promo, admin card on/off, auto end, banner, app-promo.php (signed promo key), privacy note, bin/test-promo.php (13 pass), docs/launch-promo.md | done |
| App: promo key stored separately, access = own OR promo, 12 h online check on start/resume, home + settings notice, test/promo_test.dart (4 pass), core fixture test | done |

## Next step
Owner decisions (see final report): SITE_URL, Play flavor strategy, bundle-all vs downloads, key backup/server copy, QR, teacher sign-offs. Then tag v1.0.0 to build in CI.
