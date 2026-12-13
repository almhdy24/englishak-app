# Release checklist

## Current setup (2026-12-07)
- Repo: `almhdy24/englishak-app` (private). Secrets set: `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_PASSWORD`, `ANDROID_KEY_ALIAS`. Variables: `SITE_URL=https://englishak.almhdy24.com`, `UPLOAD_CERT_SHA256`.
- Upload keystore: `~/englishak-signing/englishak-upload.jks` on the development phone (PKCS12, alias `englishak`, RSA 4096, valid to 2054; owner `CN=Elmahdi Abdallh, OU=Elmahdi Dev, O=Elmahdi Dev, L=Khartoum, C=SD`). Passwords in `~/englishak-signing/credentials.txt` (chmod 600). **Make two encrypted offline backups** (same method as web `docs/app-keys-custody.md`); losing it means you cannot update the website APK, and you must ask Google to reset the Play upload key.
- Certificate SHA-256: `2F:44:57:33:BA:C9:D8:43:7F:A3:94:B9:73:85:9B:F5:41:EA:E1:15:B5:86:8A:9E:5B:FF:4D:38:3C:4E:1D:58`. CI refuses to build without the secrets and fails if any APK/AAB is not signed with this certificate.

## One-time setup

### Signing key (never commit it)
On a computer (not needed on the phone):
```bash
keytool -genkeypair -v -keystore englishak-upload.jks -alias englishak -keyalg RSA -keysize 2048 -validity 10000
base64 -w0 englishak-upload.jks > keystore.b64
```
GitHub → Settings → Secrets and variables → Actions:
- Secrets: `ANDROID_KEYSTORE_BASE64` (contents of keystore.b64), `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` (= englishak), `ANDROID_KEY_PASSWORD`.
- Variable (optional): `SITE_URL`. The workflow already defaults to `https://englishak.almhdy24.com`; set the variable only to change it (`gh variable set SITE_URL --body https://englishak.almhdy24.com --repo <owner>/<repo>`). No trailing slash; the build fails if it is not https.
Keep two offline backups of the `.jks` and passwords. For Google Play, enrol in Play App Signing and use this key as the **upload** key.
Note: website APKs signed with the upload key and Play-installed builds (signed by Google) have the same package name but different signatures, so a student cannot update one with the other; they must uninstall first (progress is local and would be lost). Prefer one channel per student.

### App content keys (web repo)
`php bin/app-keygen.php` was run once on 2026-11-26; `data/keys/` holds the private key and content key. Copy `data/keys/` to the server outside `public/` and back it up offline. `assets/keys/app.pub.pem` in this repo must stay identical to `data/keys/app-public.pem` (checked by `test/packs_test.dart` indirectly through the manifest signatures).

## Every release

1. Version: bump `version:` in `pubspec.yaml` (`1.2.3+N`; `+N` must increase for Play).
2. Content: in the web repo run `php bin/content-check.php`, `php bin/export-app-pack.php common smile1 smile2 smile3`, `php bin/verify-app-pack.php`. Copy `build/app-packs/{common,smile1,smile2,smile3}` → `assets/packs/`, then `python3 tool/gen_assets.py` and `dart run tool/gen_tokens.dart`.
3. Upload `build/app-packs/index.json`, `index.sig`, `*.zip` to `public/app-packs/` on the website.
4. Local light checks (phone): `cd packages/englishak_core && dart test`, `dart analyze lib test`, `flutter test -j 1 test/packs_test.dart`.
5. Run `android.yml` on the review branch. The workflow builds a signed universal direct APK, per-ABI direct APKs, the Play AAB, `release.json`, and `SHA256SUMS` in GitHub Actions.
6. Verify the review build and test on a low-end device before tagging. The universal APK version code must exceed the version code of every previous direct APK, including per-ABI overrides.
7. Push the reviewed stable version tag from `main`. GitHub Actions publishes the verified universal APK and its metadata to GitHub Releases as `englishak-android.apk`. The per-ABI APKs and Play AAB remain in the Actions archive.
8. Verify the anonymous public download with the website's `bin/verify-android-download.py`. Select its verified metadata in `android_release_manifest`, then check the same-site download route.

## Low-end device test (manual, ~20 minutes)
- Cold start under ~3 s; scrolling the home list without visible stutter.
- Airplane mode: open book 1 unit 1 lesson 1, play audio, finish the lesson, review, a game, the journey. Nothing should ask for the network.
- Paste a valid key → units 2–8 open; paste an expired/edited key → calm error.
- Set the clock back one day → paid units pause with the Arabic message; set it right → they return after an online check (open "الكتب والتحديثات").
- Open "تحديثات المحتوى" on slow data when an update exists, kill the app mid-way, reopen → the update resumes; nothing changes until it verifies.
- Dark mode, font size "largest", TalkBack: buttons read in Arabic, nothing cut off.
- Microphone: deny permission → message, app continues; allow → record, play back; nothing in the app's files afterwards.

## Store listing assets (Play)
- App icon 512×512 (`tool/brand/icon-512.png`), feature graphic 1024×500 (solid colours, Arabic title "إنجليزك"), 4–8 phone screenshots in Arabic (home "اليوم", a lesson, a game, the journey, parent summary).
- Play build check: no price, website, WhatsApp or "buy" wording anywhere (grep `isPlay` paths; review every screen).
- Short and full description in Arabic; include the disclaimer "منصة مستقلة غير تابعة لأي جهة حكومية أو ناشرة". No teacher-review claims until units have `reviewed_by`.
- Content rating questionnaire, Data safety form, Target audience (see docs/play-policy-notes.md).
- Privacy policy URL: `<SITE_URL>/privacy.php`. Support contact: WhatsApp 0993452125 (from the web config) + a developer email.

## Shipping a content update without an app release
See docs/04-updates.md (upload new zips + signed index; students tap "تحديث").
