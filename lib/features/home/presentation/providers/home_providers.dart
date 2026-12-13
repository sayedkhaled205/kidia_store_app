import 'package:flutter/foundation.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../data/home_image_prefetch.dart';
import 'package:mobishop_store_app/features/home/data/home_read_session.dart';
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobishop_store_app/core/config/app_config.dart';
import 'package:mobishop_store_app/core/app_design/app_design_providers58.dart';
import 'package:mobishop_store_app/core/commerce/commerce_connection.dart';
import 'package:mobishop_store_app/features/catalog/presentation/providers/catalog_providers.dart';
import 'package:mobishop_store_app/features/home/data/datasources/home_remote_data_source.dart';
import 'package:mobishop_store_app/features/home/data/repositories/home_repository_impl.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_layout.dart';
import 'package:mobishop_store_app/core/live_updates/store_change_bus.dart';
import 'package:mobishop_store_app/features/home/domain/repositories/home_repository.dart';
import 'package:mobishop_store_app/features/home/data/models/home_layout_model.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/providers/cms_preview_layout_bridge.dart';

final homeScrollToTopProvider = NotifierProvider<HomeScrollToTop, int>(
  HomeScrollToTop.new,
);

class HomeScrollToTop extends Notifier<int> {
  @override
  int build() => 0;

  void request() => state++;
}

final cmsPreviewHomeLayoutJsonProvider = StreamProvider<Map<String, dynamic>?>(
  (Ref ref) =>
      CmsPreviewLayoutBridge.homeLayouts.where((layout) => layout != null),
);

final cmsPreviewHomeFocusTargetProvider = StreamProvider<String>(
  (Ref ref) => CmsPreviewLayoutBridge.homeFocusTargets,
);

final homeDioProvider = Provider<Dio>((Ref ref) {
  final Dio dio = Dio(
    BaseOptions(
      baseUrl: AppConfig.apiBaseUrl,
      connectTimeout: const Duration(seconds: 20),
      sendTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(seconds: 25),
      responseType: ResponseType.json,
      headers: const <String, dynamic>{'Accept': 'application/json'},
    ),
  );

  ref.onDispose(dio.close);

  return dio;
});

final homeRemoteDataSourceProvider = Provider<HomeRemoteDataSource>((Ref ref) {
  if (!AppConfig.isCmsPreview &&
      AppConfig.commercePlatform != CommercePlatform.wooCommerce) {
    ref.watch(portableAppDesign58Provider);
    throw const AppConfigurationException(
      'Foreign Home design is hydrated directly from its catalog, not a WordPress Home reader.',
    );
  }
  if (AppConfig.useMockHomeLayout) {
    return const MockHomeRemoteDataSource();
  }

  return DioHomeRemoteDataSource(
    dio: ref.watch(homeDioProvider),
    endpoint: AppConfig.homeLayoutEndpoint,
  );
});

final homeRepositoryProvider = Provider<HomeRepository>((Ref ref) {
  return HomeRepositoryImpl(
    remoteDataSource: ref.watch(homeRemoteDataSourceProvider),
  );
});

final homeReadSessionProvider = Provider<HomeReadSession>((ref) {
  ref.watch(portableAppDesign58Provider);
  ref.watch(catalogRepositoryProvider);
  return HomeReadSession();
});

// Partial public content belongs to this design/catalog/locale only. The
// Future provider still completes only when every section has settled.
final homeLayoutProgressProvider = Provider.autoDispose
    .family<ValueNotifier<HomeLayout?>, String>((ref, locale) {
      if (ref.watch(portableAppDesign58Provider) != null) {
        ref.watch(catalogRepositoryProvider);
      }
      final progress = ValueNotifier<HomeLayout?>(null);
      ref.onDispose(progress.dispose);
      return progress;
    });

final homeImageDownloadProvider = Provider<Future<void> Function(String)>((
  ref,
) {
  return (url) async {
    await CachedNetworkImageProvider.defaultCacheManager.getSingleFile(url);
  };
});

final homeImagePrefetchProvider = Provider<HomeImagePrefetch>((ref) {
  final design = ref.watch(portableAppDesign58Provider);
  final prefetch = HomeImagePrefetch(ref.watch(homeImageDownloadProvider));
  ref.onDispose(prefetch.close);
  if (!kIsWeb && design != null) prefetch.add(design.staticHomeImages);
  return prefetch;
});

// The installed Home page holds this demand for its current locale and design.
// The builder preview and readers without a scroll viewport hydrate eagerly.
final homeCatalogViewportProvider = Provider.autoDispose
    .family<HomeCatalogViewport, String>((ref, locale) {
      ref.watch(portableAppDesign58Provider);
      return HomeCatalogViewport();
    });

class HomeCatalogViewport {
  final _requested = <String>{};
  bool _newDemand = false;
  bool _visible = true;
  bool _deferredRefresh = false;
  int? _lastCatalogRevision;

  // A retained tab or a covered Home route can receive many stock changes.
  // Fold them into one fresh read when the shopper comes back.
  void setVisible(bool visible) => _visible = visible;

  bool deferIfHidden() {
    if (_visible) return false;
    _deferredRefresh = true;
    return true;
  }

  bool get needsRefresh => _visible && _deferredRefresh;

  bool request(String blockId) {
    if (!_requested.add(blockId)) return false;
    _newDemand = true;
    return true;
  }

  bool contains(String blockId) => _requested.contains(blockId);

  bool get hasPendingDemand => _newDemand;

  void forceRefresh() => _newDemand = false;

  bool takeScrollRead(int catalogRevision) {
    final mayReuse =
        !_deferredRefresh &&
        _newDemand &&
        _lastCatalogRevision == catalogRevision;
    _deferredRefresh = false;
    _lastCatalogRevision = catalogRevision;
    _newDemand = false;
    return mayReuse;
  }
}

final homeLayoutProvider = FutureProvider.autoDispose.family<HomeLayout, String>(
  (Ref ref, String locale) async {
    final design = ref.watch(portableAppDesign58Provider);
    if (design != null) {
      final progress = ref.watch(homeLayoutProgressProvider(locale));
      var active = true;
      ref.onDispose(() => active = false);
      void publish(HomeLayout? layout) => scheduleMicrotask(() {
        // A superseded publication or manual retry must not paint late data.
        if (active && ref.mounted) progress.value = layout;
      });
      publish(null);
      ref.watch(homeImagePrefetchProvider);
      final catalog = ref.watch(catalogRepositoryProvider);
      final viewport = homeCatalogViewportProvider(locale);
      final requested = !AppConfig.isCmsPreview && ref.exists(viewport)
          ? ref.watch(viewport)
          : null;
      final catalogRevision = ref
          .read(storeCatalogChangeBusProvider)
          .catalogRevision;
      final reuse = requested?.takeScrollRead(catalogRevision) == true
          ? ref.read(homeReadSessionProvider).lastReadableLayout(locale)
          : null;
      return _readHomeWithRefresh(
        ref,
        locale,
        () => design.hydrateHome(
          catalog,
          locale: locale,
          onProgress: publish,
          isActive: () => active && ref.mounted,
          hasCatalogDemand: requested?.contains,
          reuseCatalogFrom: reuse,
        ),
        usesCatalogDemand: requested != null,
        viewport: requested,
      );
    }
    // Await the first real packet, rather than manufacturing a Future that
    // can never complete when the preview is first opened from another page.
    final previewState = ref.watch(cmsPreviewHomeLayoutJsonProvider);
    final Map<String, dynamic>? previewJson = AppConfig.isCmsPreview
        ? (previewState.value ??
              CmsPreviewLayoutBridge.currentHomeLayout ??
              await ref.watch(cmsPreviewHomeLayoutJsonProvider.future))
        : previewState.value;
    if (previewJson != null) {
      return HomeLayoutModel.fromJson(previewJson, locale: locale);
    }
    // The embedded CMS owns the canonical WordPress preview payload.
    // Falling through to the public store endpoint starts a second, much
    // slower Home request while WordPress normalizes the unsaved Builder state.
    if (AppConfig.isCmsPreview) {
      throw StateError('The builder has not supplied a Home layout.');
    }
    final HomeRepository repository = ref.watch(homeRepositoryProvider);
    return _readHomeWithRefresh(
      ref,
      locale,
      () => repository.getHomeLayout(locale: locale),
    );
  },
  // The read session handles one bounded transient retry. Riverpod's default
  // retry would also replay terminal auth or malformed responses.
  retry: (_, _) => null,
);

Future<HomeLayout> _readHomeWithRefresh(
  Ref ref,
  String locale,
  Future<HomeLayout> Function() read, {
  bool usesCatalogDemand = false,
  HomeCatalogViewport? viewport,
}) async {
  var active = true;
  Timer? refresh;
  ref.onDispose(() {
    active = false;
    refresh?.cancel();
  });
  var pollAgain = true;
  try {
    return await ref
        .read(homeReadSessionProvider)
        .load(
          locale,
          read,
          isActive: () => active && ref.mounted,
          usesCatalogDemand: usesCatalogDemand,
        );
  } catch (error) {
    pollAgain = HomeReadSession.isTransient(error);
    rethrow;
  } finally {
    // Let the request settle before scheduling refresh. Terminal failures
    // stay visible until the caller retries or the verified source changes.
    if (active && ref.mounted && pollAgain) {
      refresh = Timer(const Duration(minutes: 1), () {
        if (active && ref.mounted) {
          if (viewport?.deferIfHidden() == true) return;
          viewport?.forceRefresh();
          ref.invalidateSelf();
        }
      });
    }
  }
}
