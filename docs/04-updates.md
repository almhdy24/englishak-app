# 04 — Downloads, content updates, DB migrations

## Server layout (web host)

`php bin/export-app-pack.php` (web repo) writes `build/app-packs/`. Upload to `public/app-packs/`:
`index.json`, `index.sig`, and every `<book>-<version>.zip`. Do **not** upload the unpacked folders or `.cache/`.
Static hosting with HTTP Range support (Apache/nginx default) is enough.

## App flow (`lib/core/downloads.dart`)

1. Student opens **الكتب والتحديثات** (never in the background: no network unless the student asks; saves mobile data).
2. `index.json` + `index.sig` are fetched; the signature must verify with the bundled public key; `min_app_build` is respected. The HTTP `Date` header feeds the clock guard.
3. Size is shown before downloading (`zip_bytes`).
4. Download resumes with `Range: bytes=<have>-` into `<documents>/packs/<book>/<version>.zip.part`. If the server ignores Range, it restarts.
5. The zip sha256 must equal the signed index. The pack is unzipped to `<version>.tmp/` (unsafe paths rejected), then `manifest.json` is checked against `manifest.sig` and **every file's sha256** against the manifest.
6. Atomic switch: rename `.tmp` → `<version>/`, write `current.txt.tmp`, rename to `current.txt`. Older version folders are deleted only after the switch. A failure at any step leaves the current pack untouched.
7. `PackService.load()` prefers a verified downloaded pack over the bundled one, so book 1 can also be updated without an app release.
8. Progress lives in SQLite and is never touched by pack operations. Item ids never change, so review history stays valid.

## Shipping a content update without an app release

1. Edit content in the web repo; run `php bin/content-check.php`.
2. `php bin/export-app-pack.php` then `php bin/verify-app-pack.php`.
3. Upload `index.json`, `index.sig` and the new zips. Old zips can stay until everyone has updated.
4. Students tap **تحديث** in the app. (The `common` pack — journey/tips/strings — ships with app releases.)
5. Removing or renaming an item id would orphan review history: add new ids instead (same rule as the web).

## DB migrations

`lib/core/db.dart` `_migrations`: version → list of SQL statements. Add a new version number with new statements; never edit an old one. `onUpgrade` runs every missing version in order. No UPSERT syntax (Android 8–10 ship SQLite < 3.24).
