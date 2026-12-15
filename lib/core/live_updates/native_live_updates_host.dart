import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobishop_store_app/features/account/presentation/providers/customer_account_providers.dart';
import 'package:mobishop_store_app/features/auth/domain/entities/auth_session.dart';
import 'package:mobishop_store_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:mobishop_store_app/features/cart/presentation/providers/cart_state_providers.dart';
import 'package:mobishop_store_app/features/home/data/home_read_session.dart';
import 'package:mobishop_store_app/features/home/presentation/providers/home_providers.dart';
import 'package:mobishop_store_app/features/orders/presentation/providers/customer_orders_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';
import '../localization/app_locale_provider.dart';
import '../commerce/commerce_connection.dart';
import '../network/public_catalog_cache.dart';
import '../push/push_notification_service.dart';
import 'store_change_bus.dart';
import 'store_change_signal.dart';
import 'store_change_transport.dart';
import 'store_live_updates.dart';

final nativeStoreChangeTransportProvider = Provider<DioStoreChangeTransport>((
  Ref ref,
) {
  AppConfig.requireWooCommerceCustomerTransport('live updates');
  final dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 8),
      sendTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 8),
    ),
  );
  ref.onDispose(() => dio.close(force: true));
  return DioStoreChangeTransport(dio: dio, storeUrl: AppConfig.apiBaseUrl);
});

final nativeStoreLiveUpdatesProvider = Provider<StoreLiveUpdates>((Ref ref) {
  AppConfig.requireWooCommerceCustomerTransport('live updates');
  final transport = ref.watch(nativeStoreChangeTransportProvider);
  String? currentToken() {
    final session = ref.read(authControllerProvider).value;
    return session != null && !session.isExpired ? session.token : null;
  }

  final updates = StoreLiveUpdates(
    transport: transport,
    configuredOrigin: transport.origin,
    currentSessionToken: currentToken,
    guestPollInterval: const Duration(seconds: 30),
    canDeferInitialGuestRead: () async {
      final preferences = await SharedPreferences.getInstance();
      return !preferences.containsKey(
        PublicCatalogCache.snapshotPreferenceKey(AppConfig.apiBaseUrl),
      );
    },
  );
  final catalogBus = ref.read(storeCatalogChangeBusProvider);
  final queuedHomeRefreshes = <String>{};
  final changes = updates.changes.listen((domains) {
    if (!ref.mounted) return;
    if (domains.contains(StoreChangeDomain.catalog) ||
        domains.contains(StoreChangeDomain.stock)) {
      catalogBus.notifyCatalogChanged();
      final locale = ref.read(appLocaleProvider).toLanguageTag();
      final home = homeLayoutProvider(locale);
      final viewport = homeCatalogViewportProvider(locale);
      bool deferHome() =>
          ref.exists(viewport) && ref.read(viewport).deferIfHidden();

      // A covered cold read may still return pre-change stock. Remember the
      // change before inspecting loading state, without restarting the read.
      if (ref.exists(home) && !deferHome()) {
        final state = ref.read(home);
        if (state.isLoading) {
          // A mounted catalog viewport paints partial rows even before the
          // first Home value. Coalesce changes behind its current read without
          // creating a viewport or replaying unrelated startup requests.
          if ((state.hasValue || ref.exists(viewport)) &&
              queuedHomeRefreshes.add(locale)) {
            unawaited(
              ref
                  .read(home.future)
                  .then<void>(
                    (_) {
                      queuedHomeRefreshes.remove(locale);
                      if (ref.mounted &&
                          ref.read(appLocaleProvider).toLanguageTag() ==
                              locale &&
                          ref.exists(home)) {
                        final current = ref.read(home);
                        if (!current.isLoading &&
                            !current.hasError &&
                            !deferHome()) {
                          ref.invalidate(home);
                        }
                      }
                    },
                    onError: (Object _, StackTrace _) {
                      queuedHomeRefreshes.remove(locale);
                    },
                  ),
            );
          }
        } else if (!state.hasError ||
            HomeReadSession.isTransient(state.error!)) {
          ref.invalidate(home);
        }
      }
      // Only already loaded carts are refreshed. Reads use the normal customer
      // platform transport; mutations remain guarded by the existing controller.
      if (ref.exists(cartControllerProvider)) {
        final state = ref.read(cartControllerProvider);
        final cart = state.asData?.value;
        // A stock-only notification cannot change an empty guest basket.
        // Keep forced, signed-in and error-recovery reads on the normal path.
        final emptyGuestStockOnly =
            domains.length == 1 &&
            domains.contains(StoreChangeDomain.stock) &&
            currentToken() == null &&
            cart != null &&
            cart.cart.isEmpty &&
            cart.cart.itemsCount == 0 &&
            cart.cart.errors.isEmpty &&
            cart.lastErrorMessage == null;
        if (state.hasValue && !emptyGuestStockOnly) {
          unawaited(ref.read(cartControllerProvider.notifier).refreshCart());
        }
      }
    }
    if (currentToken() == null || updates.sessionScope == null) return;
    if (domains.contains(StoreChangeDomain.orders) &&
        ref.exists(customerOrdersControllerProvider)) {
      unawaited(
        ref.read(customerOrdersControllerProvider).refreshLoadedPages(),
      );
    }
    if (domains.contains(StoreChangeDomain.profile) &&
        ref.exists(customerAccountProvider)) {
      // Form widgets reconcile only clean server fields; dirty user edits stay.
      ref.invalidate(customerAccountProvider);
    }
  });
  final push = PushNotificationService.instance.storeChangeHints.listen(
    updates.acceptHint,
  );
  ref.listen<(int?, String?)>(
    authControllerProvider.select(
      (AsyncValue<AuthSession?> state) =>
          (state.value?.user.id, state.value?.token),
    ),
    (previous, next) {
      // Cart ownership is handled by its own session-scoped provider graph.
      // Do not invalidate widget-facing ancestors inside this auth listener.
      if (previous != next) updates.sessionChanged();
    },
  );
  ref.onDispose(() {
    unawaited(changes.cancel());
    unawaited(push.cancel());
    updates.dispose();
  });
  return updates;
});

/// One persistent host above every route, including Checkout and Profile.
class NativeLiveUpdatesHost extends ConsumerStatefulWidget {
  const NativeLiveUpdatesHost({required this.child, super.key});
  final Widget child;
  @override
  ConsumerState<NativeLiveUpdatesHost> createState() =>
      _NativeLiveUpdatesHostState();
}

class _NativeLiveUpdatesHostState extends ConsumerState<NativeLiveUpdatesHost>
    with WidgetsBindingObserver {
  StoreLiveUpdates? _updates;
  @override
  void initState() {
    super.initState();
    if (kIsWeb ||
        AppConfig.isCmsPreview ||
        !AppConfig.hasConfiguredStore ||
        !_hasSupportedLiveUpdateSource() ||
        (defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS)) {
      return;
    }
    WidgetsBinding.instance.addObserver(this);
    _updates = ref.read(nativeStoreLiveUpdatesProvider);
    _updates!.setActive(
      WidgetsBinding.instance.lifecycleState == null ||
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Permission dialogs lose focus without backgrounding the application.
    if (state == AppLifecycleState.inactive) return;
    _updates?.setActive(state == AppLifecycleState.resumed);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _updates?.setActive(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

bool _hasSupportedLiveUpdateSource() {
  try {
    return AppConfig.commercePlatform == CommercePlatform.wooCommerce;
  } on AppConfigurationException {
    // The startup gate displays invalid configuration. Do not create the Woo
    // auth/provider graph ahead of it, including for an invalid platform.
    return false;
  }
}
