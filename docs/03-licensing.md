# 03 — Offline licensing

No server is needed for normal use. The web project issues keys; the app verifies them offline.

## Key format

```
EAK1.<base64url(payload JSON)>.<base64url(RSA-SHA256 PKCS#1 v1.5 signature over "EAK1.<base64url(payload)>")>
payload = {"v":1, "lid":"u<user id>-<random>", "iat":<unix>, "exp":<unix = paid_until>, "scope":"all-books", "dh":<optional device hint>, "ck":"<base64 32-byte content key>"}
```

- No name, email or phone in the key. Length ≈ 600 characters (pastes fine from WhatsApp).
- `exp` = the student's `paid_until` (Khartoum time, same rule as the web `has_access()`). Renewal on the web already adds days after the current expiry, so the new key simply carries the later date. The app never replaces a newer key with an older one.
- `ck` decrypts paid units: per-book key `HMAC-SHA256(ck, "eak-pack:"+book)`, AES-256-CTR, IV `SHA256(version|path)[0:16]`.

## Where keys come from (web repo)

| Step | Code |
|---|---|
| One-time key pair + content key | `php bin/app-keygen.php` (done 2026-11-26; do NOT regenerate). On the server the keys live in the account home **above the web root**, configured via `app_private_key_file` / `app_content_key_file` in `config.local.php`; the code refuses keys inside `public/` or `DOCUMENT_ROOT`. Steps and encrypted-backup procedure: web repo `docs/app-keys-custody.md`. |
| Issue | `app_license_issue()` in `src/learning.php` |
| Admin approves a transfer or extends | the ready WhatsApp message now ends with the key (`app_key_message()`) |
| Student self-service | `app-key.php` (logged in, active subscription, CSRF, max 10 per day) |
| Tests | `php bin/test-app-license.php` (8 checks) and the Dart cross-fixtures (`packages/englishak_core/test/license_crypto_test.dart`) |

The private key never leaves the server (plus two encrypted offline backups you make yourself); the app only has the public key. Release zips are checked with `php bin/release-guard.php <zip>`.

## Verification in the app

`packages/englishak_core/lib/src/license.dart` + `lib/core/license_service.dart`:
1. Signature checked with `assets/keys/app.pub.pem` (public key only).
2. `v == 1`, `scope == all-books`, content key is 32 bytes.
3. Status = valid / expired / clockTampered / none.

## Clock guard (anti clock tampering)

- `lastSeen` = the latest device time ever observed (saved on start and on every resume). It never goes backwards.
- If the device clock is more than 10 minutes behind `lastSeen`, the guard is **tampered**: paid units close until the clock is fixed and a trusted time is seen. Free units, progress and everything else keep working, and a calm Arabic message explains it.
- Trusted time = the HTTP `Date` header of an optional online request (pack index fetch). If it agrees with the device (±10 min), the flag clears.
- Expiry uses `max(device now, lastSeen, lastServer)`, so turning the clock back cannot extend a key.
- Tested: backward jump, tolerated small drift, server-confirmed recovery, server far ahead.

## Content protection (honest scope)

Paid units (lesson text in `units/uN.json` together with their audio/image maps, audio, images) are stored encrypted inside the APK/AAB and in downloaded packs, and decrypted in memory on the fly. This **deters casual extraction only**: any valid key holder has the content key, and a determined person can pull it out of a running app. Rotating keys (`--force` keygen) means new packs, a new app build and new keys for everyone.

## Removed: QR scanning

Planned as optional. The common Flutter scanner bundles Google ML Kit, which includes a telemetry transport to Google, which conflicts with "no third-party trackers". v1 is paste-only (the key already arrives as text). A tracker-free option would be a pure-Dart QR decoder with the `camera` plugin; see the open questions.

## Optional Google sign-in (progress sync)

Not wired in v1: the app is fully usable without any account. The intended protocol (when enabled):
- Sign-in only to sync; off by default in Settings.
- Upload per item id: `{box, due_at, correct_streak, last_seen}`, per lesson `{best, attempts, last_at}`, stamps, game bests, day counts. No free text.
- Merge: last-write-wins per item by `last_seen` / `last_at`; best scores take the max.
- Server: a new authenticated endpoint storing the same tables keyed by user id (the web already has them).
This needs an OAuth client for Android and a privacy-policy update before it can ship.

## Launch month (free for everyone)

The website can make everything free for a period (`docs/launch-promo.md` in the web repo). The app receives a signed **promo key** (`lid` starts with `promo-`, expiry = end of the period) from `<SITE_URL>/api/app-promo.php`:
- checked on start/resume at most every 12 hours, only when online; the request carries no user data; its `Date` header also feeds the clock guard;
- verified with the same public key; stored separately from the student's own key (`promo_license`), never accepted in the paste box;
- access = own key valid OR promo valid; the content key comes from the own key first;
- the promo ends at its expiry even offline, immediately when the website reports the offer off, and is disabled by the clock guard like any key;
- tests: `packages/englishak_core/test/license_crypto_test.dart` (PHP-signed promo fixture), `test/promo_test.dart`.
