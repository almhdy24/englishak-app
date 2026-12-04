# Google Play — what to double-check before publishing

This is a checklist, not legal advice and not a prediction of what Google will decide. Policies change; read the current versions in Play Console and the Policy Center before each submission.

## 1. Payments policy (most important)

- The `play` flavor contains **no** payment or purchase UI, no prices, no link to the payment page, and no "buy" wording. It only has "عندي مفتاح تفعيل" and a neutral note that activation is done on the website.
- Check: the current Payments policy on whether an app may unlock **digital content** (lessons) with a key bought outside Google Play billing, and whether the neutral note counts as "steering". Rules differ by country and change over time. If it isn't allowed, options are: Play Billing for the `play` flavor, a free `play` flavor with unit 1 of each book only, or distributing the `direct` APK from the website only.
- Check the rules on "consumption-only" / "reader" style apps and whether they apply to an education app.
- The `direct` and `all` APKs (website) show the bank-transfer instructions and WhatsApp support; they are not uploaded to Play.

## 2. Families / children

- Audience is 12–15 years old. In Play Console "Target audience and content" the age groups will likely include 13–15 (and 9–12 if Grade 7 students can be 12). Selecting under-13 ages brings in the **Families policy** and the **Designed for Families** requirements. Check:
  - Ads: none (no SDK). ✔
  - Data collection from children: none sent off the device. ✔ Confirm no plugin collects identifiers.
  - Permissions: `RECORD_AUDIO` (optional, used only for local playback). Families rules on sensitive permissions should be read; be ready to explain the purpose.
  - APIs/SDKs: only Flutter, sqflite, just_audio (ExoPlayer), record, share_plus, url_launcher, path_provider, http, archive, pointycastle/crypto. No analytics, no ads, no ML Kit.
  - Teacher Approved / "Kids" tag: optional programmes with their own reviews.

## 3. Data safety form (draft answers to verify)

| Question | Draft answer | Why |
|---|---|---|
| Does the app collect or share user data? | No | Progress stays on the device. Optional downloads send only standard HTTP requests for public files. |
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
