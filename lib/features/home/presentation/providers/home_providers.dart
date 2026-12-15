import 'package:flutter/foundation.dart';
import 'package:mobishop_store_app/core/network/launch_cover_service.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:cached_network_image/cached_network_image.dart';
import '../../data/home_image_prefetch.dart';
import 'package:mobishop_store_app/features/home/data/home_read_session.dart';
import 'dart:async';
import 'package:mobishop_store_app/core/app_design/app_design_hydration58.dart'
    show HomeDemandBatch;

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

// Speculative reads require the same root store in the build and in the
// currently published design. A store installed below a path still uses
// the ordinary catalog transport, which preserves that path.
final homeStoreUrlProvider = Provider<String>((_) => AppConfig.apiBaseUrl);

bool get isNativeWooHome {
  if (kIsWeb ||
      AppConfig.isCmsPreview ||
      (defaultTargetPlatform != TargetPlatform.android &&
          defaultTargetPlatform != TargetPlatform.iOS)) {
    return false;
  }
  try {
    return AppConfig.commercePlatform == CommercePlatform.wooCommerce;
  } on AppConfigurationException {
    // Let the startup gate display configuration errors as usual.
    return false;
  }
}

final nativeHomeOriginProvider = Provider<String?>((ref) {
  if (!isNativeWooHome) return null;
  final origin = nativeHomeOrigin(ref.watch(homeStoreUrlProvider));
  if (origin == null) return null;
  final design = ref.watch(portableAppDesign58Provider);
  return design != null &&
          design.platform == CommercePlatform.wooCommerce &&
          nativeHomeOrigin(design.storeOrigin.toString()) == origin
      ? origin
      : null;
});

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
class HomeLayoutProgress extends ValueNotifier<HomeLayout?> {
  HomeLayoutProgress() : super(null);

  // Hydration validates and supplies the initial static layout synchronously.
  // Before the first listener mounts the layout can be read in that same
  // frame. During a refresh an existing listener may be building, so keep
  // notification deferred and recheck the originating provider's lifetime.
  void publish(HomeLayout? layout, bool Function() isActive) {
    if (!isActive()) return;
    if (!hasListeners) {
      value = layout;
      return;
    }
    scheduleMicrotask(() {
      if (isActive()) value = layout;
    });
  }
}

final homeLayoutProgressProvider = Provider.autoDispose
    .family<HomeLayoutProgress, String>((ref, locale) {
      if (ref.watch(portableAppDesign58Provider) != null) {
        ref.watch(catalogRepositoryProvider);
      }
      final progress = HomeLayoutProgress();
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
  final download = ref.watch(homeImageDownloadProvider);
  final staticImages =
      !kIsWeb &&
          !AppConfig.isCmsPreview &&
          AppConfig.appDesignBundle.isNotEmpty &&
          design != null &&
          ref.watch(nativeHomeOriginProvider) != null
      ? design.staticHomeImages.toSet()
      : const <String>{};
  final artwork = HomeArtwork(
    rootBundle,
    quickLinks: staticImages.isEmpty ? const {} : design!.staticQuickLinks,
  );
  if (staticImages.isNotEmpty && design != null) {
    unawaited(artwork.warmWordmark(design.storeOrigin));
  }
  // All leading local assets can be read at once. Keep the same four
  // network slots when an asset is absent or the design has changed.
  final bundled = {
    for (final url in staticImages.take(6)) url: artwork.seed(url),
  };
  final prefetch = HomeImagePrefetch((url) async {
    if (staticImages.contains(url) &&
        await (bundled[url] ?? artwork.seed(url))) {
      return;
    }
    await download(url);
  });
  ref.onDispose(prefetch.close);
  if (!kIsWeb && design != null) prefetch.add(design.staticHomeImages);
  return prefetch;
});

/// Start only the leading public products and static images during the native
/// splash. The viewport still owns display, refresh, and retry decisions.
Future<void> warmHomeOnStartup(Ref ref) async {
  if (kIsWeb || AppConfig.isCmsPreview) return;
  try {
    final design = ref.read(portableAppDesign58Provider);
    final origin = ref.read(nativeHomeOriginProvider);
    if (design == null || origin == null) return;
    if (AppConfig.appDesignBundle.isNotEmpty) {
      LaunchCoverService.install(origin);
      HomeArtwork.primeManifests(rootBundle);
    }
    final catalog = ref.read(catalogRepositoryProvider);
    final revision = ref.read(storeCatalogChangeBusProvider).catalogRevision;
    final session = ref.read(homeReadSessionProvider);
    // Local QA marks contain elapsed durations only, never store or product data.
    final clock = AppConfig.isTestBuild ? (Stopwatch()..start()) : null;
    final firstPage = design.firstHomeCovers(catalog, session.prime);
    // A restored catalog can beat the bundled image reads. Join those two
    // local reads only in this detached prefetch, never in the launch gate
    // or the viewport. Give slow assets a bounded head start.
    final localCovers = AppConfig.appDesignBundle.isEmpty
        ? null
        : HomeArtwork(rootBundle, covers: true)
              .warmCovers(design.storeOrigin)
              .timeout(const Duration(milliseconds: 350), onTimeout: () {});
    ref.read(homeImagePrefetchProvider);
    final covers = await firstPage;
    final catalogMs = clock?.elapsedMilliseconds;
    if (localCovers != null) await localCovers;
    if (!ref.mounted ||
        !identical(ref.read(portableAppDesign58Provider), design) ||
        !identical(ref.read(catalogRepositoryProvider), catalog) ||
        ref.read(storeCatalogChangeBusProvider).catalogRevision != revision) {
      return;
    }
    // Do not put the two visible covers behind pending category icons or
    // banners. The shared image cache coalesces requests from the widgets.
    final download = ref.read(homeImageDownloadProvider);
    if (catalogMs != null) {
      debugPrint('HomeTiming catalog $catalogMs');
    }
    final priority = HomeImagePrefetch((url) async {
      if (HomeArtwork.lookup(url) == null) {
        if (HomeArtwork.pending(url) == null) {
          HomeArtwork.joinLiveCover(
            url,
            LaunchCoverService.warmIfCleanInstall(url),
          );
        }
        await download(url);
      }
      if (clock != null) {
        debugPrint('HomeTiming cover ${clock.elapsedMilliseconds}');
      }
    }, concurrency: 2);
    priority.add(covers.take(2));
  } catch (_) {
    // A speculative read must never hold startup or turn a network error
    // into a branding failure. Home will make its normal read when visible.
  }
}

// The installed Home page holds this demand for its current locale and design.
// The builder preview and readers without a scroll viewport hydrate eagerly.
final homeCatalogViewportProvider = Provider.autoDispose
    .family<HomeCatalogViewport, String>((ref, locale) {
      ref.watch(portableAppDesign58Provider);
      final viewport = HomeCatalogViewport();
      if (ref.exists(homeReadSessionProvider)) {
        final section = ref.read(homeReadSessionProvider).takeLaunchSection();
        if (section != null) viewport.request(section);
      }
      return viewport;
    });

class HomeCatalogViewport {
  final _requested = <String>{};
  bool _newDemand = false;
  bool _visible = true;
  bool _deferredRefresh = false;
  int? _lastCatalogRevision;
  HomeDemandBatch? _activeBatch;

  HomeDemandBatch openBatch() => _activeBatch = HomeDemandBatch();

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
    if (_visible &&
        !_deferredRefresh &&
        (_activeBatch?.tryStart(blockId) ?? false)) {
      return false;
    }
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
      void publish(HomeLayout? layout) =>
          progress.publish(layout, () => active && ref.mounted);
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
          demandBatch: requested?.openBatch(),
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
