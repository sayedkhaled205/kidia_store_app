import '../push/push_bootstrap_config.dart';
import 'package:flutter/foundation.dart';

/// Telemetry cannot claim the default Firebase app using a changed remote
/// project. These public identifiers are frozen from the push project at build.
bool matchesTelemetryIdentity(
  FirebaseClientOptions options, {
  String project = const String.fromEnvironment(
    'MEASUREMENT_FIREBASE_PROJECT_ID',
  ),
  String? app,
  String sender = const String.fromEnvironment(
    'MEASUREMENT_FIREBASE_SENDER_ID',
  ),
}) {
  app ??= defaultTargetPlatform == TargetPlatform.iOS
      ? const String.fromEnvironment('MEASUREMENT_FIREBASE_IOS_APP_ID')
      : const String.fromEnvironment('MEASUREMENT_FIREBASE_ANDROID_APP_ID');
  return project.isNotEmpty &&
      app.isNotEmpty &&
      sender.isNotEmpty &&
      options.projectId == project &&
      options.appId == app &&
      options.messagingSenderId == sender;
}
