# ENGLISHAK Android app — plan (Phase 0)

Measured from the web repo `~/projects/englishak` at commit `870e623` on 2026-11-25.

## 1. Feature parity (web → app)

| Web feature | Web source | App |
|---|---|---|
| Books smile1..3, 8 units × 8 lessons, item ids `s1u1l1-07` | `content/books/*.json`, `bin/fix-content-safe.py` | Same JSON inside content packs, ids untouched |
| Item types flash, read, learn, dialogue, choice, fill, order, match, type | `public/assets/js/lesson.js` | `features/lesson` widgets, one per type |
| Score = first-try correct ÷ graded items; pass 60; stars 1/2/3 at <70/70–89/90+ | `src/content.php`, `lesson.js` | `core/scoring.dart` (pure Dart, tested) |
| Options shuffled, ’ treated as ', `alt` accepted answers | `lesson.js` `shuffledOptions`, `norm` | `core/answers.dart` |
| Hint (answer value 2 = keep box), skip, confirm exit, partial save | `lesson.js` | same |
| XP per lesson (10 per graded item × score, +10 at 100, half if already ≥90) | `public/api/progress.php` | `core/xp.dart` |
| Weekly goal 4 of 7 days (week starts Saturday), one missed week frozen automatically | `src/learning.php` `week_progress` | `core/week.dart` |
| Leitner boxes 1,2,4,7,14 days; new correct→2, wrong→1; hint keeps box | `leitner_next` | `core/leitner.dart` |
| Daily review 12 items, lowest box first, round-robin across units | `due_item_ids`, `interleave` | `core/review.dart` |
| Flash words reviewable as "what does X mean?" | `flash_to_choice`, `review_ready` | same |
| Mistake notebook, leaves after 3 correct in a row | `record_answers` | same |
| Unit challenge 14 items (4 choice, 4 fill, 3 order, 3 type), pass 70 → stamp | `build_session('challenge')` | `core/sessions.dart` |
| Skip-ahead check (two 90+ → 8 items from unpassed lessons, pass 80, capped 89) | `offer_skip_check` | same |
| Warm-up before retry (<60): cards + missed items converted to choice | `to_choice` | same |
| Exam paper per unit/book: A choose, B fill, C order, D short answer | `public/exam.php` | `features/exam` |
| 6 games + learner-error generator | `src/games.php`, `games.js` | `features/games`, `core/fix_sentence.dart` |
| Sudan journey 24 stops, stamps | `content/journey.json`, `journey.php` | CustomPainter map, flag shown |
| Pronunciation tips (draft flag) | `content/tips.json` | tip cards |
| Listen to yourself (local only) | MediaRecorder in `lesson.js` | `record` package, temp file deleted |
| Parent summary (signed web link) | `parent-summary.php` | generated locally, share sheet / WhatsApp text |
| Arabic helpers `ar_plural`, `ar_num`, `ar_date`, `display_name` | `src/lang.php` | `core/arabic.dart` with the same test cases |
| Claims and microcopy | `src/claims.php`, `src/microcopy.php` | `core/microcopy.dart` (generated) |
| Payment: manual transfer + receipt upload, admin approval, 15,000 SDG / 90 days | `pay.php`, `admin.php` | **Stays on the web.** App gets a signed license key (Phase 3). `play` flavor shows no payment UI. |

Not ported: Google login (optional sync only), receipt upload, admin pages.

## 2. Data model (sqflite, versioned migrations)

Mirrors the web tables, single local user:
`progress(lesson_id PK, best_score, attempts, last_at)`, `user_days(day PK, xp)`, `review_items(item_id PK, box, due_at, correct_streak, last_seen)`, `mistakes(item_id PK, count, last_at)`, `stamps(unit_key PK, best, earned_at)`, `game_scores(game PK, best, plays)`, `events(day, kind, item_id, n, PK(day,kind,item_id))`, `kv(key PK, value)` (license, clock guard, settings, partial saves).

**sqflite over Drift**: no code generation step (no build_runner on a 4 GB phone), the schema is 8 small tables, and the SQL can be copied from the web almost unchanged.

## 3. Content pack format

```
<book>/
  manifest.json      {format:1, book, version, generated_at, encrypted_units:[...], files:[{path, sha256, bytes, unit, enc}], total_bytes}
  manifest.sig       RSA-SHA256 (PKCS#1 v1.5) signature of manifest.json bytes, base64
  book.json          same JSON as web (ids untouched) + "images" {name: path} + "audio_map" {key: path}; audio/img paths rewritten to pack paths
  img/<name>.webp    every image as WebP (SVG kit rasterised with rsvg-convert)
  audio/<unit>/...   mono Opus 32 kbps in .ogg when ffmpeg+libopus exist, else original mp3
common/              journey.json, tips.json, stamps/*.webp, icons/*.webp (bundled)
```
- Units 2–8 files are AES-256-CTR encrypted (`enc: true`); key derived from the license (Phase 3). Unit 1 is never encrypted.
- Book 1 + common are bundled as Flutter assets; books 2 and 3 are downloadable zips (`<book>-<version>.zip`) with resumable HTTP Range download, sha256 check per file, atomic swap.
- Update 2026-12-07: all three books are bundled in both flavors (owner decision); the `all` flavor was removed.

## 4. Licensing flow

1. Student pays on the website (unchanged manual flow).
2. Admin approves → `paid_until` extended (existing logic adds after the current expiry).
3. Web issues `EAK1.<payload>.<sig>`: payload `{v:1, lid, iat, exp=paid_until, scope:"all-books", dh?, ck}` signed with RSA-2048 private key from `config.local.php` (never in git, never in the app). `ck` = content key used to derive per-book AES keys.
4. Student copies the key (admin sends it on WhatsApp, or the student copies it from the web page "مفتاح تطبيق الأندرويد") or scans a QR, pastes into the app.
5. App verifies the signature with the embedded public key and the expiry against a clock guard. Fully offline.

## 5. Size budget (measured)

| Book | JSON | Images | Audio (mp3 48 kbps mono, as on web) | Total now | Unit 1 audio |
|---|---|---|---|---|---|
| smile1 | 300 KB | 106 files, 0.53 MB (95 webp, 11 svg) | 373 files, 8.08 MB | 8.89 MB | 0.93 MB |
| smile2 | 272 KB | 112 files, 0.27 MB (51 webp, 61 svg) | 353 files, 7.22 MB | 7.76 MB | 0.93 MB |
| smile3 | 277 KB | 113 files, 0.22 MB (20 webp, 93 svg) | 353 files, 7.53 MB | 8.02 MB | 0.93 MB |

Fonts: Noto Sans Arabic (2 weights) + Noto Kufi Arabic exist as woff2 (164 KB) → convert to TTF with fontTools; Andika is not in the repo → fetched once from google/fonts and committed. Expected after export: actual numbers in `docs/01-packs.md`.

## 6. Risks

- **No device/emulator/local build**: UI is verified only by `dart analyze` on pure Dart code, unit tests, and CI. First real run will happen on CI artifacts.
- **Memory on this phone**: `flutter test` with widget tests may be killed; logic lives in a pure Dart package (`packages/englishak_core`) tested with `dart test`.
- **Audio re-encoding** of ~1,080 files on the phone takes minutes; done once by the export script.
- **No existing RSA licensing code** was found in the web repo (only manual approval). The design here is new; key generation and distribution need an owner decision.
- **Content key in the license**: anyone holding a valid license can decrypt; encryption only deters casual extraction (documented).
- **Clock tampering**: offline apps can't be fully protected; we detect backward jumps only.
- **Google Play payments policy**: selling access outside Play billing may be restricted for digital content; `play` flavor has no payment UI. Owner must check current policy (docs/play-policy-notes.md).
- **Opus on old Android**: Opus in Ogg is supported by Android 5+ MediaPlayer/ExoPlayer; mp3 fallback flag kept in the exporter.
