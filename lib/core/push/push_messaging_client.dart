import 'package:firebase_messaging/firebase_messaging.dart';
import '../firebase/default_firebase.dart';

import 'push_bootstrap_config.dart';

/// SDK boundary for startup recovery without a real FCM device in unit tests.
abstract interface class PushMessagingClient {
  Future<void> configure(FirebaseClientOptions options);
  Future<bool> requestPermission();
  Future<String?> getToken(String platform);
  Stream<String> get tokenRefreshes;
  Stream<RemoteMessage> get messages;
  Stream<RemoteMessage> get openedMessages;
  Future<RemoteMessage?> getInitialMessage();
}

final class FirebasePushMessagingClient implements PushMessagingClient {
  @override
  Future<void> configure(FirebaseClientOptions options) async {
    await ensureDefaultFirebase(options);
    if (options.supportsPlatform('ios')) {
      await FirebaseMessaging.instance
          .setForegroundNotificationPresentationOptions(
            alert: true,
            badge: true,
            sound: true,
          );
    }
  }

  @override
  Future<bool> requestPermission() async {
    // Resuming refreshes Settings changes without asking again after a denial.
    // The locked SDK also persists Android's first-request state.
    var permission = await FirebaseMessaging.instance.getNotificationSettings();
    if (permission.authorizationStatus == AuthorizationStatus.notDetermined) {
      permission = await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
    }
    return permission.authorizationStatus == AuthorizationStatus.authorized ||
        permission.authorizationStatus == AuthorizationStatus.provisional;
  }

  @override
  Future<String?> getToken(String platform) async {
    if (platform == 'ios') {
      // APNs can be unavailable at first launch. The service retries later.
      final apns = await FirebaseMessaging.instance.getAPNSToken();
      if (apns == null || apns.isEmpty) return null;
    }
    return FirebaseMessaging.instance.getToken();
  }

  @override
  Stream<String> get tokenRefreshes =>
      FirebaseMessaging.instance.onTokenRefresh;
  @override
  Stream<RemoteMessage> get messages => FirebaseMessaging.onMessage;
  @override
  Stream<RemoteMessage> get openedMessages =>
      FirebaseMessaging.onMessageOpenedApp;
  @override
  Future<RemoteMessage?> getInitialMessage() =>
      FirebaseMessaging.instance.getInitialMessage();
}
