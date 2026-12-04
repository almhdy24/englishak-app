# 05 — Quality, accessibility, safety (measured where possible)

## Accessibility
- RTL everywhere (`Directionality` at the app root, Arabic locale); English text is explicitly LTR with Andika.
- Arabic numerals and Sudanese month names via `arNum`, `arDate`, `arPlural` (ported with the web test cases; the web plural bug for 11–99 was fixed in both).
- Text: every style ≥ 15 sp (body 16–18 sp); verified with `grep fontSize: 1[0-4]` = 0. Text scale follows the system setting.
- Touch targets: answer buttons and main actions ≥ 56 dp (theme minimumSize 56; options 58; game tiles 56–64).
- Contrast (WCAG AA 4.5:1), computed from the tokens: all light-mode pairs pass (lowest 4.69 green text on background); dark mode now passes after using dark foregrounds on primary/green (5.17 / 6.57) and the soft red for error text (9.54).
- Semantics: Arabic labels for audio buttons ("استمع"), stars ("٣ من ٣ نجوم"), progress, map, memory cards; decorative images are excluded from semantics; feedback uses live regions.
- Reduced motion: no confetti or looping animations; the memory game shortens flip-back delay when "remove animations" is on.

## Low-end Android
- Images decoded at display size (`cacheWidth`), small LRU (80 images) to avoid re-decoding.
- Audio played from memory per item (~10–40 KB Opus); nothing preloaded.
- Lesson JSON per unit is small (≈30 KB); paid units decrypted once at startup or after activation.
- No large images: kit SVGs rasterised to ≤400 px WebP at export.
- APK size: book 1 + common ≈ 5.5 MB of content; per-ABI APK split in CI.
- SQLite writes: one transaction per counter update, no UPSERT (Android 8–10 compatible).
- Not measured here (no device/emulator): startup time, frame times, memory. See the manual test in release-checklist.md.

## Privacy and safety
- No analytics, ads, crash reporters or advertising ID (AD_ID permission removed; CI fails the build if it appears in the merged manifest).
- QR scanner (ML Kit, Google telemetry) intentionally not included.
- Network only for user-started downloads/updates (HTTPS to SITE_URL). No account, no sync in v1.
- Recordings: temp file, deleted when leaving the card, never uploaded.
- `allowBackup=false` + data-extraction rules: children's progress is not copied to cloud backups.
- No leaderboards, no chat, no public profile. Parent summary is generated locally and shared only by the user.
- Microcopy reused from the web (gender-neutral, Sudanese-friendly). Journey facts and pronunciation tips show "قيد مراجعة الأساتذة".
- Units with `reviewed_by` are exported unchanged (the exporter never edits content).

## Tests
| Suite | Where | Result on this phone |
|---|---|---|
| englishak_core (engine, Arabic, scoring, Leitner, sessions, week, summary, fix-sentence, license, crypto with PHP fixtures) | `dart test` | 32 passed |
| packs_test (bundled pack signatures, sha256, pubspec assets, tokens, no private key) | `flutter test` | 6 passed |
| store_test (SQLite store parity, real SQLite) | `flutter test` (+ Termux SQLite override) | 2 passed |
| Web: bin/test-app-license.php, unit-test, test-learning, smoke | `php` | 8 / 27 / 43 passed, smoke 0 failures |
| Widget/integration tests | — | not written: needs a device or emulator; covered by the manual checklist |
