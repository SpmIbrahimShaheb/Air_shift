import 'package:flutter/foundation.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_app_check/firebase_app_check.dart';

import '../firebase_options.dart';

class AirShiftFirebase {
  static const String siteKey =
      String.fromEnvironment('AIRSHIFT_RECAPTCHA_SITE_KEY');

  static Stream<String?> get onTokenChange =>
      kIsWeb && siteKey.isNotEmpty ? FirebaseAppCheck.instance.onTokenChange : const Stream<String?>.empty();

  static Future<void> initialize() async {
    // Firebase is currently configured for Web only.
    if (!kIsWeb) return;
    try {
      final opts = DefaultFirebaseOptions.currentPlatform;
      if (opts.apiKey.isEmpty || opts.appId.isEmpty || opts.projectId.isEmpty) {
        debugPrint('AirShift: Firebase web options not supplied via --dart-define; skipping Firebase init.');
        return;
      }
      await Firebase.initializeApp(options: opts);
      if (siteKey.isEmpty) {
        debugPrint('AirShift: Firebase App Check site key not configured.');
        return;
      }
      await FirebaseAppCheck.instance.activate(
        providerWeb: ReCaptchaEnterpriseProvider(siteKey),
      );
    } catch (error) {
      debugPrint('AirShift: Firebase initialization/App Check skipped: $error');
    }
  }

  static Future<String?> getAppCheckToken() async {
    if (!kIsWeb || siteKey.isEmpty) return null;

    try {
      return await FirebaseAppCheck.instance.getToken().timeout(const Duration(seconds: 15));
    } catch (error) {
      debugPrint('AirShift: App Check token unavailable: $error');
      return null;
    }
  }
}
