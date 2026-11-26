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

## What is bundled

| Flavor | Bundled | APK content estimate (packs only) |
|---|---|---|
| `play`, `direct` | common + smile1 | ≈ 5.5 MB |
| `all` | common + smile1 + smile2 + smile3 | ≈ 15.2 MB |

Flutter engine + plugins add roughly 8–12 MB per ABI split; the owner chooses between download packs and `all` (open question in the final report).

## Downloadable packs (books 2 and 3)

Upload `build/app-packs/smile2-<version>.zip`, `smile3-<version>.zip` and a top-level `app-packs/index.json` (written by the exporter? no — see docs/04-updates.md) to `public/app-packs/` on the web host. The app downloads with HTTP Range (resumable), checks each file's sha256 against the signed manifest, and swaps atomically.
