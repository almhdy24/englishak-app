import 'package:flutter/services.dart' show appFlavor;

/// Build flavors (android/app/build.gradle.kts). All three books are bundled in both.
///  - play   : Google Play. Consumption-only: key entry only. No purchase flow, no prices,
///             no mention of where to buy (no website, no WhatsApp) anywhere in the app.
///  - direct : APK from the website. Also shows how to get a key and WhatsApp support.
enum Flavor { play, direct }

const Flavor flavor = appFlavor == 'play' ? Flavor.play : Flavor.direct;

bool get isPlay => flavor == Flavor.play;
bool get showPaymentUi => flavor == Flavor.direct;

/// Website for optional content updates (signed packs). No trailing slash.
/// Override at build time with --dart-define=SITE_URL=... (CI sets the repository variable).
const _siteUrlRaw = String.fromEnvironment('SITE_URL', defaultValue: 'https://englishak.almhdy24.com');
final String siteUrl = _siteUrlRaw.trim().replaceAll(RegExp(r'/+$'), '');
bool get onlineFeaturesConfigured => siteUrl.startsWith('https://');

/// Increment with every release; compared with index.json "min_app_build".
const appBuild = int.fromEnvironment('APP_BUILD', defaultValue: 1);
