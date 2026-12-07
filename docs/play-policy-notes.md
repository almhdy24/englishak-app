# Google Play — what to double-check before publishing

This is a checklist, not legal advice and not a prediction of what Google will decide. Policies change; read the current versions in Play Console and the Policy Center before each submission.

## 1. Payments: consumption-only (owner decision 2026-12-07)

Same model as Waraqatak: one Play build (`play` flavor), sales live on the website only.
- In the `play` build: **key entry only**. No purchase flow, no prices, no "subscribe/buy" wording, and no mention of where to get a key — no website, no WhatsApp, no support block, no privacy URL, no outbound credit link (the credit is plain text). Locked units say only "أدخل مفتاح التفعيل لفتح هذه الوحدة."
- Code guards: `isPlay` in `lib/core/config.dart`; `showPaymentUi` is false for `play`; `Strings.lockedUnit`; Settings hide `SupportBlock` and the privacy URL; the expired-key message has no website mention.
- Still verify against the current Payments policy text before each submission: whether unlocking digital content with a key sold elsewhere is acceptable for your country and app category. Do not mention the website in the store listing either if the policy requires it.
- The `direct` APK (website only) keeps the pay instructions and WhatsApp support.

## 2. Families policy — pre-release review (kids' app)

Check each item in Play Console before submitting (target audience will include ages under 13 if Grade 7 students are 12):
- **Ads:** none. No ad SDK in `pubspec.lock`; AD_ID permission removed (CI fails if it appears in the merged manifest).
- **Data collection:** none leaves the device. (Network: launch-offer check ≤ every 12 h and user-started updates; standard HTTP only, no identifiers.) No analytics, crash reporting or tracking SDK. Optional content updates download public files only and send no user data.
- **Google login disclosure:** the app has **no Google sign-in** and no account at all. (The website uses Google sign-in; that is outside the app and covered by the website privacy policy.) Answer "no account / no login" in the questionnaires; if sign-in is ever added, the Families rules on authentication and the data-safety form must be updated first.
- **Permissions:** only `INTERNET` (updates) and `RECORD_AUDIO` (optional, asked at first tap; recording kept locally and deleted). Be ready to justify the microphone use in the Families declaration.
- **SDKs:** Flutter, sqflite, just_audio, record, share_plus, url_launcher, path_provider, http, archive, pointycastle, crypto. Re-check each against Google's "Families self-certified SDKs" expectations; none is an ads/analytics SDK.
- **Content:** no chat, no user-generated content, no public leaderboards, no external links in the `play` build except the share sheet (user-initiated) and WhatsApp share of the parent summary (user-initiated).
- **Privacy policy:** required URL in the listing → `https://englishak.almhdy24.com/privacy.php` (or `/public/privacy.php` depending on the final web root). It currently returns 404 at the root because the site is not deployed yet — it must be live before submission.

## 3. Data safety form (draft answers to verify)

| Question | Draft answer | Why |
|---|---|---|
| Does the app collect or share user data? | No | Progress stays on the device. The app makes two kinds of requests to the website, neither carrying user data: the launch-offer check (at most every 12 h, online only) and user-started content updates. |
| Is data encrypted in transit? | Yes (downloads over HTTPS, if SITE_URL is https) | |
| Can users request deletion? | Not applicable (nothing stored by us from the app); uninstalling deletes local data | Web accounts are covered by the website policy |
| Audio | Not collected | Recording stays local and is deleted; never uploaded |
| Device IDs / advertising ID | Not collected | AD_ID permission removed in the manifest |
| App activity / crash logs | Not collected | No analytics or crash SDK |

Re-check this table whenever a dependency is added. `flutter pub deps` plus the merged manifest in CI (`build/app/intermediates/merged_manifests`) are the sources of truth.

## 4. Content rating (IARC questionnaire)

Educational, no violence, no user interaction or chat, no location sharing, no purchases inside the `play` build, no gambling. Expect a low age rating, but the questionnaire decides; answer truthfully about the optional microphone and about links to WhatsApp/website (external links).

## 5. Privacy policy

- Required URL: the website `privacy.php` (now has an "تطبيق الأندرويد" section). It must be reachable without login, in a language users understand (Arabic), and match the data-safety answers.
- Mention the microphone use and that nothing is uploaded. ✔
- Add a contact (WhatsApp is shown; Play also asks for a developer email in the listing).

## 6. Other listing items

- App name/icon must not imply official affiliation with the Ministry of Education or the Smile book publisher (`claims()['disclaimer']` text should appear in the description).
- Do not claim teacher review in the listing until units carry `reviewed_by`.
- Screenshots: Arabic UI, real app content.
- Target API level: follow Play's current minimum (CI uses Flutter's default `targetSdk`).
