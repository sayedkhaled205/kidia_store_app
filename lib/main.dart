import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'app/app.dart';
import 'app/app_startup_provider.dart';
import 'core/config/app_config.dart';
import 'core/network/launch_cover_service.dart';
import 'core/localization/app_locale_provider.dart';
import 'core/push/push_notification_service.dart';
import 'features/home/data/home_image_prefetch.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  if (!kIsWeb &&
      !AppConfig.isCmsPreview &&
      AppConfig.appDesignBundle.isNotEmpty) {
    // Start platform I/O before decoding the design or mounting the router.
    // The process owns this one root container for the lifetime of the app.
    // The route gate observes the same startup future and owns retry/errors.
    LaunchCoverService.install(AppConfig.apiBaseUrl);
    final root = ProviderContainer();
    root.read(appLanguagePreferenceProvider);
    HomeArtwork.primeManifests(rootBundle);
    root.read(appStartupProvider);
    runApp(
      UncontrolledProviderScope(container: root, child: const MobiShopApp()),
    );
  } else {
    runApp(const ProviderScope(child: MobiShopApp()));
  }

  unawaited(PushNotificationService.instance.initialize());
}
