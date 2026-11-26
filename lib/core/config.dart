import 'package:flutter/services.dart' show appFlavor;

/// Build flavors (android/app/build.gradle.kts):
///  - play   : Google Play. NO payment or purchase UI; only "I have an activation key".
///  - direct : APK from the website. Shows pay instructions + WhatsApp support.
///  - all    : like direct, with all three books bundled (no downloads needed).
enum Flavor { play, direct, all }

final Flavor flavor = switch (appFlavor) {
  'play' => Flavor.play,
  'all' => Flavor.all,
  _ => Flavor.direct,
};

bool get showPaymentUi => flavor != Flavor.play;
bool get allBooksBundled => flavor == Flavor.all;

/// Website base URL for optional pack downloads/updates (no trailing slash).
/// Set at build time: --dart-define=SITE_URL=https://example.com . Empty → downloads/updates hidden.
const siteUrl = String.fromEnvironment('SITE_URL');
bool get onlineFeaturesConfigured => siteUrl.isNotEmpty;

/// Increment with every release; compared with index.json "min_app_build".
const appBuild = int.fromEnvironment('APP_BUILD', defaultValue: 1);
