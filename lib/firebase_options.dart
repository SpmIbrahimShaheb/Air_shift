// File generated cleanly without hardcoded API keys; pass Firebase client
// identifiers at build time via --dart-define (see .env.example).
// ignore_for_file: type=lint
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// Default [FirebaseOptions] populated at compile time via `--dart-define`.
class DefaultFirebaseOptions {
  static const String _webApiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const String _webAppId = String.fromEnvironment('FIREBASE_APP_ID');
  static const String _webSenderId =
      String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID');
  static const String _webProjectId =
      String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const String _webAuthDomain =
      String.fromEnvironment('FIREBASE_AUTH_DOMAIN');
  static const String _webStorageBucket =
      String.fromEnvironment('FIREBASE_STORAGE_BUCKET');
  static const String _webMeasurementId =
      String.fromEnvironment('FIREBASE_MEASUREMENT_ID');

  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for android - '
          'supply values cleanly outside version control.',
        );
      case TargetPlatform.iOS:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for ios - '
          'supply values cleanly outside version control.',
        );
      case TargetPlatform.macOS:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for macos.',
        );
      case TargetPlatform.windows:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for windows.',
        );
      case TargetPlatform.linux:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for linux.',
        );
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: _webApiKey,
    appId: _webAppId,
    messagingSenderId: _webSenderId,
    projectId: _webProjectId,
    authDomain: _webAuthDomain == '' ? null : _webAuthDomain,
    storageBucket: _webStorageBucket == '' ? null : _webStorageBucket,
    measurementId: _webMeasurementId == '' ? null : _webMeasurementId,
  );
}
