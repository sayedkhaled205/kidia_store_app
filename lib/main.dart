import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'app/app_startup_provider.dart';
import 'core/config/app_config.dart';
import 'core/localization/app_locale_provider.dart';
import 'core/push/push_notification_service.dart';
import 'features/home/presentation/providers/home_providers.dart'
    show isNativeWooHome;

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  if (isNativeWooHome && AppConfig.appDesignBundle.isNotEmpty) {
    // Start platform I/O before decoding the design or mounting the router.
    // The process owns this one root container for the lifetime of the app.
    // The route gate observes the same startup future and owns retry/errors.
    final root = ProviderContainer();
    root.read(appLanguagePreferenceProvider);
    root.read(appStartupProvider);
    runApp(
      UncontrolledProviderScope(container: root, child: const MobiShopApp()),
    );
  } else {
    runApp(const ProviderScope(child: MobiShopApp()));
  }

  unawaited(PushNotificationService.instance.initialize());
}
