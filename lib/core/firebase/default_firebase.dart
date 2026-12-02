import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import '../push/push_bootstrap_config.dart';

Future<FirebaseApp>? _initialization;

/// Push owns the existing default project. Auth keeps its named apps. Both
/// startup consumers use this serialized gate and must agree on app identity.
Future<FirebaseApp> ensureDefaultFirebase(FirebaseClientOptions options) async {
  if (!options.isComplete) throw StateError('Firebase options are incomplete.');
  const project = String.fromEnvironment('MEASUREMENT_FIREBASE_PROJECT_ID');
  final appId = defaultTargetPlatform == TargetPlatform.iOS
      ? const String.fromEnvironment('MEASUREMENT_FIREBASE_IOS_APP_ID')
      : const String.fromEnvironment('MEASUREMENT_FIREBASE_ANDROID_APP_ID');
  const sender = String.fromEnvironment('MEASUREMENT_FIREBASE_SENDER_ID');
  if ((const bool.fromEnvironment('MEASUREMENT_BUILD') && project.isEmpty) ||
      (project.isNotEmpty &&
          (options.projectId != project ||
              options.appId != appId ||
              options.messagingSenderId != sender))) {
    throw StateError(
      'The installed app and Firebase configuration do not match.',
    );
  }
  final existing = Firebase.apps.where(
    (app) => app.name == defaultFirebaseAppName,
  );
  final FirebaseApp app;
  if (existing.isNotEmpty) {
    app = existing.first;
  } else {
    final pending = _initialization ??= Firebase.initializeApp(
      options: FirebaseOptions(
        apiKey: options.apiKey,
        appId: options.appId,
        messagingSenderId: options.messagingSenderId,
        projectId: options.projectId,
        storageBucket: options.storageBucket,
        iosBundleId: options.iosBundleId,
      ),
    );
    try {
      app = await pending;
    } finally {
      if (identical(_initialization, pending)) _initialization = null;
    }
  }
  final current = app.options;
  if (current.projectId != options.projectId ||
      current.appId != options.appId ||
      current.messagingSenderId != options.messagingSenderId) {
    throw StateError(
      'The installed app and Firebase configuration do not match.',
    );
  }
  return app;
}
