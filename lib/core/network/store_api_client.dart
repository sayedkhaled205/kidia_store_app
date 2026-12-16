import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:mobishop_store_app/core/network/launch_cover_service.dart';
import 'package:mobishop_store_app/core/network/connection_retry.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:mobishop_store_app/core/config/app_config.dart';
import 'package:mobishop_store_app/core/network/store_api_exception.dart';

class StoreApiResponse {
  const StoreApiResponse({
    required this.data,
    this.statusCode,
    this.fromSnapshot = false,
    this.headers = const <String, List<String>>{},
  });

  final dynamic data;
  final bool fromSnapshot;
  final int? statusCode;
  final Map<String, List<String>> headers;

  String? header(String name) {
    final List<String>? values = headers[name.toLowerCase()];
    return values == null || values.isEmpty ? null : values.first;
  }
}

abstract interface class StoreApiClient {
  Future<StoreApiResponse> get(
    String path, {
    Map<String, dynamic>? queryParameters,
  });
}

/// Read-only client for WooCommerce's public Store API and the companion
/// MobiShop bridge.
///
/// Only relative, same-origin public API paths are accepted. This keeps the
/// catalog layer tied to the configured store and prevents a response or a
/// caller from turning the client into an arbitrary URL fetcher.
class DioStoreApiClient implements StoreApiClient {
  DioStoreApiClient({required Uri storeUri, Dio? dio})
    : _storeUri = _normalizeAndValidateStoreUri(storeUri),
      _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 15),
              sendTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 25),
            ),
          );

  factory DioStoreApiClient.forConfiguredStore({Dio? dio}) {
    AppConfig.validateStoreConnection();

    return DioStoreApiClient(
      storeUri: Uri.parse(AppConfig.apiBaseUrl.trim()),
      dio: dio,
    );
  }

  final Uri _storeUri;
  final Dio _dio;
  bool _checkedLaunchCards = false;
  bool _checkedLaunchProduct = false;

  static const _launchChannel = MethodChannel('app.woomobile/home_cards');
  static const _launchQuery = {
    'page': '1',
    'orderby': 'date',
    'order': 'desc',
    '_fields':
        'id,name,prices,images,is_in_stock,average_rating,review_count,brands,extensions',
  };

  static bool _isLaunchRequest(Uri uri) {
    final origin = LaunchCoverService.activeOrigin;
    if (origin == null ||
        uri.scheme != 'https' ||
        uri.origin != origin ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment ||
        uri.path != '/wp-json/wc/store/v1/products') {
      return false;
    }
    final size = int.tryParse(uri.queryParameters['per_page'] ?? '') ?? 0;
    return size >= 1 &&
        size <= 24 &&
        mapEquals(uri.queryParameters, {
          ..._launchQuery,
          'per_page': '$size',
        }) &&
        uri.queryParametersAll.values.every((values) => values.length == 1);
  }

  Future<StoreApiResponse?> _takeLaunchCards(Uri requested) async {
    // A restored design can have different paging than the packaged design.
    // Join only the exact public page the current storefront asked for.
    try {
      final payload = await _launchChannel
          .invokeMapMethod<String, dynamic>(
            'take',
            int.parse(requested.queryParameters['per_page']!),
          )
          .timeout(const Duration(milliseconds: 4300), onTimeout: () => null);
      if (payload == null) return null;
      final received = Uri.parse(payload['uri'] as String);
      if (!_isLaunchRequest(received) ||
          !mapEquals(received.queryParameters, requested.queryParameters)) {
        return null;
      }
      final bytes = payload['body'];
      final total = payload['total'];
      final pages = payload['pages'];
      if (bytes is! Uint8List ||
          bytes.length > 512 * 1024 ||
          total is! String ||
          pages is! String ||
          (int.tryParse(pages) ?? 0) < 1) {
        return null;
      }
      final cards = jsonDecode(utf8.decode(bytes));
      if (cards is! List ||
          cards.isEmpty ||
          cards.length > int.parse(requested.queryParameters['per_page']!) ||
          (int.tryParse(total) ?? 0) < cards.length ||
          !cards.every(
            (card) =>
                card is Map &&
                card['id'] is int &&
                card['id'] > 0 &&
                card['name'] is String &&
                card['images'] is List &&
                card['prices'] is Map &&
                card['is_in_stock'] is bool,
          )) {
        return null;
      }
      LaunchCoverService.onLaunch(
        payload['coverUrls'],
        emptyCache: payload['emptyCoverCache'] == true,
      );
      if (AppConfig.isTestBuild) {
        final elapsed = payload['elapsedMs'];
        debugPrint(
          'HomeTiming android_cards_joined ${elapsed is int ? elapsed : 0}',
        );
      }
      return StoreApiResponse(
        data: cards,
        statusCode: 200,
        headers: {
          'x-wp-total': [total],
          'x-wp-totalpages': [pages],
        },
      );
    } catch (_) {
      return null;
    }
  }

  // A cold product link may have started one anonymous read. Only the exact
  // public GET for this saved Woo store can consume it. A missing, stale or
  // unexpected packet falls through to the ordinary network request.
  Future<StoreApiResponse?> _takeLaunchProduct(Uri requested, int id) async {
    try {
      final packet = await _launchChannel
          .invokeMapMethod<String, dynamic>('takeProduct', id.toString())
          .timeout(const Duration(milliseconds: 4300), onTimeout: () => null);
      if (packet == null || packet['uri'] != requested.toString()) return null;
      final bytes = packet['body'];
      if (bytes is! Uint8List || bytes.length > 512 * 1024) return null;
      final product = jsonDecode(utf8.decode(bytes));
      if (product is! Map ||
          product['id'] is! int ||
          product['id'] != id ||
          product['name'] is! String ||
          product['images'] is! List ||
          product['prices'] is! Map ||
          product['is_in_stock'] is! bool) {
        return null;
      }
      if (AppConfig.isTestBuild) {
        debugPrint('CatalogTiming android_product_joined');
      }
      return StoreApiResponse(data: product, statusCode: 200);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<StoreApiResponse> get(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    final Uri requestUri = _buildRequestUri(path, queryParameters);
    if (!kIsWeb &&
        !AppConfig.isCmsPreview &&
        defaultTargetPlatform == TargetPlatform.android &&
        !_checkedLaunchCards &&
        !(queryParameters?.containsKey('_mobile_cache_bust') ?? false) &&
        _isLaunchRequest(requestUri)) {
      _checkedLaunchCards = true;
      final response = await _takeLaunchCards(requestUri);
      if (response != null) return response;
    }

    if (!kIsWeb &&
        !AppConfig.isCmsPreview &&
        defaultTargetPlatform == TargetPlatform.android &&
        !_checkedLaunchProduct &&
        (queryParameters == null || queryParameters.isEmpty) &&
        requestUri.scheme == 'https' &&
        requestUri.userInfo.isEmpty &&
        !requestUri.hasQuery &&
        !requestUri.hasFragment &&
        requestUri.origin == LaunchCoverService.activeOrigin) {
      final match = RegExp(
        r'^/wp-json/wc/store/v1/products/([1-9][0-9]{0,18})$',
      ).firstMatch(requestUri.path);
      final id = match == null ? null : int.tryParse(match[1]!);
      if (id != null && id > 0) {
        _checkedLaunchProduct = true;
        final response = await _takeLaunchProduct(requestUri, id);
        if (response != null) return response;
      }
    }

    try {
      final Response<dynamic> response = await retryConnectionOnce(
        () => _dio.getUri<dynamic>(
          requestUri,
          options: Options(
            responseType: ResponseType.json,
            followRedirects: false,
            headers: const <String, dynamic>{
              'Accept': 'application/json',
              'X-MobiShop-Channel': 'mobile',
              'Cache-Control': 'no-cache, no-store, must-revalidate',
              'Pragma': 'no-cache',
            },
          ),
        ),
        readOnly: true,
      );

      if (!_hasSameOrigin(response.realUri, _storeUri)) {
        throw const StoreApiException(
          kind: StoreApiFailureKind.invalidResponse,
          message: 'The Store API response came from an unexpected origin.',
        );
      }

      return StoreApiResponse(
        data: _normalizeJson(response.data),
        statusCode: response.statusCode,
        headers: <String, List<String>>{
          for (final MapEntry<String, List<String>> entry
              in response.headers.map.entries)
            entry.key.toLowerCase(): List<String>.unmodifiable(entry.value),
        },
      );
    } on StoreApiException {
      rethrow;
    } on DioException catch (error, stackTrace) {
      Error.throwWithStackTrace(_mapDioException(error), stackTrace);
    } on FormatException catch (error, stackTrace) {
      Error.throwWithStackTrace(
        StoreApiException(
          kind: StoreApiFailureKind.invalidResponse,
          message: 'The Store API returned invalid JSON.',
          cause: error,
        ),
        stackTrace,
      );
    } catch (error, stackTrace) {
      Error.throwWithStackTrace(
        StoreApiException(
          kind: StoreApiFailureKind.unknown,
          message: 'The Store API request failed unexpectedly.',
          cause: error,
        ),
        stackTrace,
      );
    }
  }

  Uri _buildRequestUri(String path, Map<String, dynamic>? queryParameters) {
    final String trimmedPath = path.trim();
    final Uri? parsedPath = Uri.tryParse(trimmedPath);

    if (trimmedPath.isEmpty ||
        parsedPath == null ||
        parsedPath.hasScheme ||
        parsedPath.hasAuthority ||
        parsedPath.hasQuery ||
        parsedPath.hasFragment ||
        parsedPath.pathSegments.contains('..')) {
      throw const StoreApiException(
        kind: StoreApiFailureKind.configuration,
        message: 'Store API paths must be safe relative paths.',
      );
    }

    final String relativePath = parsedPath.path.startsWith('/')
        ? parsedPath.path.substring(1)
        : parsedPath.path;

    final bool isWooStoreApi = relativePath.startsWith('wp-json/wc/store/');
    final bool isMobileCmsApi = relativePath.startsWith('wp-json/mobishop/v1/');
    if (!isWooStoreApi && !isMobileCmsApi) {
      throw const StoreApiException(
        kind: StoreApiFailureKind.configuration,
        message: 'Only approved WooCommerce mobile API paths are allowed.',
      );
    }

    final String installPath = _storeUri.path == '/'
        ? ''
        : _storeUri.path.replaceFirst(RegExp(r'/$'), '');

    return _storeUri.replace(
      path: '$installPath/$relativePath',
      queryParameters: _cleanQueryParameters(queryParameters),
    );
  }

  Map<String, dynamic>? _cleanQueryParameters(
    Map<String, dynamic>? parameters,
  ) {
    if (parameters == null || parameters.isEmpty) {
      return null;
    }

    final Map<String, dynamic> clean = <String, dynamic>{};

    for (final MapEntry<String, dynamic> entry in parameters.entries) {
      final dynamic value = entry.value;

      if (value == null) {
        continue;
      }

      if (value is Iterable) {
        final List<String> values = value
            .map((dynamic item) => item?.toString().trim() ?? '')
            .where((String item) => item.isNotEmpty)
            .toList(growable: false);

        if (values.isNotEmpty) {
          clean[entry.key] = values;
        }

        continue;
      }

      final String stringValue = value.toString().trim();
      if (stringValue.isNotEmpty) {
        clean[entry.key] = stringValue;
      }
    }

    return clean.isEmpty ? null : clean;
  }

  dynamic _normalizeJson(dynamic data) {
    if (data is String) {
      final String source = data.trim();
      if (source.isEmpty) {
        throw const FormatException('The Store API returned an empty body.');
      }
      return jsonDecode(source);
    }

    if (data is Map || data is List) {
      return data;
    }

    throw const FormatException(
      'The Store API response must contain a JSON object or array.',
    );
  }

  StoreApiException _mapDioException(DioException error) {
    final int? statusCode = error.response?.statusCode;

    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return StoreApiException(
          kind: StoreApiFailureKind.timeout,
          message: 'The Store API request timed out.',
          cause: error,
        );
      case DioExceptionType.connectionError:
        return StoreApiException(
          kind: StoreApiFailureKind.connection,
          message: 'Could not connect to the configured store.',
          cause: error,
        );
      case DioExceptionType.cancel:
        return StoreApiException(
          kind: StoreApiFailureKind.cancelled,
          message: 'The Store API request was cancelled.',
          cause: error,
        );
      case DioExceptionType.badCertificate:
        return StoreApiException(
          kind: StoreApiFailureKind.certificate,
          message: 'The configured store has an invalid certificate.',
          cause: error,
        );
      case DioExceptionType.badResponse:
        return StoreApiException(
          kind: _failureKindForStatus(statusCode),
          message: 'The Store API returned HTTP ${statusCode ?? 'unknown'}.',
          statusCode: statusCode,
          cause: error,
        );
      case DioExceptionType.unknown:
        return StoreApiException(
          kind: StoreApiFailureKind.unknown,
          message: 'The Store API request failed.',
          statusCode: statusCode,
          cause: error,
        );
    }
  }

  StoreApiFailureKind _failureKindForStatus(int? statusCode) {
    if (statusCode == 401 || statusCode == 403) {
      return StoreApiFailureKind.unauthorized;
    }
    if (statusCode == 404) {
      return StoreApiFailureKind.notFound;
    }
    if (statusCode != null && statusCode >= 500) {
      return StoreApiFailureKind.server;
    }
    return StoreApiFailureKind.invalidResponse;
  }

  static Uri _normalizeAndValidateStoreUri(Uri uri) {
    final bool isHttps = uri.scheme.toLowerCase() == 'https';
    final bool isLocalDebugHttp =
        kDebugMode &&
        uri.scheme.toLowerCase() == 'http' &&
        (uri.host == 'localhost' || uri.host == '127.0.0.1');

    if (!uri.hasAuthority ||
        uri.host.isEmpty ||
        (!isHttps && !isLocalDebugHttp) ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      throw const StoreApiException(
        kind: StoreApiFailureKind.configuration,
        message: 'The configured store must be a valid HTTPS origin.',
      );
    }

    final String normalizedPath = uri.path.isEmpty
        ? '/'
        : '/${uri.pathSegments.where((String segment) => segment.isNotEmpty).join('/')}';

    return uri.replace(
      scheme: uri.scheme.toLowerCase(),
      host: uri.host.toLowerCase(),
      path: normalizedPath,
      query: null,
      fragment: null,
    );
  }

  static bool _hasSameOrigin(Uri left, Uri right) {
    int effectivePort(Uri uri) {
      if (uri.hasPort) {
        return uri.port;
      }
      return uri.scheme == 'https' ? 443 : 80;
    }

    return left.scheme.toLowerCase() == right.scheme.toLowerCase() &&
        left.host.toLowerCase() == right.host.toLowerCase() &&
        effectivePort(left) == effectivePort(right);
  }
}
