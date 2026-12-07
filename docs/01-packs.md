# 01 — Content packs (measured 2026-11-26)

Exporter: `php bin/export-app-pack.php` (web repo). Verifier: `php bin/verify-app-pack.php`. Keys: `php bin/app-keygen.php` → `data/keys/` (git-ignored, outside the web root).

| Pack | Version | Files | Bytes (as stored) | Zip | Encrypted files | Web original |
|---|---|---|---|---|---|---|
| common | 080a2a0a0e10 | 29 (journey, tips, strings, tokens, 25 stamp/icon webp) | 0.06 MB | 0.05 MB | 0 | — |
| smile1 | 9c7b1e58d124 | 488 (373 audio, 106 img, 9 json) | **5.47 MB** | 5.52 MB | 420 (units 2–8) | 8.89 MB |
| smile2 | f9e665b8b1b5 | 474 (353 audio, 112 img, 9 json) | **4.73 MB** | 4.78 MB | 406 | 7.76 MB |
| smile3 | ba36fb48f1ad | 475 (353 audio, 113 img, 9 json) | **4.96 MB** | 5.01 MB | 406 | 8.02 MB |
| **All three books** | | | **15.16 MB** | | | 24.67 MB |

- Audio: mono Opus 32 kbps in Ogg (ffmpeg + libopus present). Durations preserved (e.g. cousin 1.879 s vs 1.872 s mp3).
- Images: all WebP (SVG kit rasterised at 400 px with rsvg-convert + cwebp q82).
- Export time on this phone: 4 m 48 s (cached afterwards in `build/app-packs/.cache`).
- `verify-app-pack.php`: signatures OK; every sha256 OK; all 1,232 encrypted files decrypt to valid Ogg/WebP/JSON; every item id identical to the web (smile1 518, smile2 520, smile3 520); every referenced audio and image present.

## What is bundled (owner decision 2026-12-07)

All three books are bundled in both flavors (`play`, `direct`): ≈15.2 MB of content, fully offline. The former `all` flavor was removed.

Encryption check done before deciding (2026-12-07): units 2–8 (`units/uN.json`) are AES-256-CTR and do not parse as JSON; every paid audio/image file is encrypted. A leak was found and fixed: the plain `book.json` listed 433 audio-map keys of paid units (word and example-sentence slugs). Paid units now carry their audio/image maps inside their encrypted file; `book.json` keeps only unit 1, covers and lesson titles (titles are public on the website too). Guarded by `bin/verify-app-pack.php` (old packs: 525 problems, new: 0) and `test/packs_test.dart`.

## Content updates

`index.json`, `index.sig` and the zips go to `https://englishak.almhdy24.com/app-packs/` (not uploaded yet). The app only fetches when the student opens "تحديثات المحتوى"; a verified newer pack (including `common`, e.g. newly approved journey facts/tips) replaces the bundled one without an app release.
