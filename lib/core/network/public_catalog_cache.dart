import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';
import 'catalog_snapshot.dart';
import 'store_api_client.dart';
import 'store_api_exception.dart';

/// Stale-while-revalidate for public browsing only. Cart, customer and checkout
/// requests never pass through this cache. Entries are isolated by store/query,
/// bounded on disk and refreshed without replacing a readable page with errors.
class PublicCatalogCache implements StoreApiClient {
  PublicCatalogCache(
    this.network, {
    required String store,
    DateTime Function()? now,
  }) : _key = snapshotPreferenceKey(store),
       _now = now ?? DateTime.now;

  final StoreApiClient network;
  final String _key;
  final DateTime Function() _now;
  // Reuse the exact JSON needed for the size check on every future save.
  // Keep decoded copies only for hot pages, not the full 8 MiB snapshot.
  final _entries = <String, String>{};
  final _recent = <String, Map<String, dynamic>>{};

  void _remember(String key, Map<String, dynamic> value) {
    _recent.remove(key);
    _recent[key] = value;
    if (_recent.length > 8) _recent.remove(_recent.keys.first);
  }

  static String _listKey(String path, Map<String, dynamic>? query) =>
      '$path?${jsonEncode(SplayTreeMap<String, dynamic>.from({...?query}..remove('_mobile_cache_bust')))}';

  static const _lookahead = Duration(seconds: 12);
  final _prepared = <String, ({DateTime at, Future<StoreApiResponse> read})>{};

  // CategoryProductsRail reads the same first public CMS category page for
  // every category. Its cache-buster is transport-only (see _listKey).
  static const _railPath = '/wp-json/mobishop/v1/category-page';
  static const _railPage = {'page': 1, 'per_page': 100};
  static final _railKey = _listKey(_railPath, _railPage);

  // Fixed event labels only. Never print a store, URL, query or product.
  static String? _shortcutLabel(String path, Map<String, dynamic>? query) {
    if (query == null || query['page'] != 1) return null;
    if (path == _railPath) return 'rail';
    if (path == '/wp-json/wc/store/v1/products' &&
        query.containsKey('category') &&
        !query.containsKey('_fields')) {
      if (query.containsKey('exclude')) return 'related';
      return 'category';
    }
    return null;
  }

  bool _relatedRequested = false;
  int _preparationEpoch = 0;
  void discardPreparedLists() {
    _preparationEpoch++;
    _prepared.clear();
  }

  bool _canPrepare(String key, int epoch) =>
      _preparationEpoch == epoch &&
      !_prepared.containsKey(key) &&
      !_pending.containsKey(key) &&
      !_queuedRefreshes.containsKey(key) &&
      (!_entries.containsKey(key) || _invalidated.contains(key));

  /// A single exact product match may use a free card slot for the first
  /// related page. Match CatalogProductQuery's comma-joined categories and
  /// one excluded product. Never speculate on the unfiltered fallback.
  Future<void> prepareRelated(
    Map<String, dynamic> parameters, {
    required void Function(List<dynamic>) onRows,
  }) async {
    if (_relatedRequested || parameters.length != 6) return;
    final count = parameters['per_page'];
    final categories = parameters['category'];
    final exclude = parameters['exclude'];
    if (parameters['page'] is! int ||
        parameters['page'] != 1 ||
        count is! int ||
        count < 1 ||
        count > 12 ||
        parameters['orderby'] != 'popularity' ||
        parameters['order'] != 'desc' ||
        categories is! String ||
        categories.length > 512 ||
        exclude is! String) {
      return;
    }
    final id = RegExp(r'^[1-9][0-9]{0,17}$');
    final ids = categories.split(',');
    if (!id.hasMatch(exclude) ||
        !ids.every(id.hasMatch) ||
        ids.toSet().length != ids.length) {
      return;
    }

    const path = '/wp-json/wc/store/v1/products';
    final query = Map<String, dynamic>.unmodifiable(parameters);
    final epoch = _preparationEpoch;
    await (_loaded ??= _load());
    final key = _listKey(path, query);
    final now = _now();
    _prepared.removeWhere((_, item) => now.difference(item.at) >= _lookahead);
    if (_relatedRequested ||
        !_canPrepare(key, epoch) ||
        _prepared.keys.where((k) => k != _railKey).length >= 2) {
      return;
    }
    _relatedRequested = true;
    await _preparePage(
      path,
      query,
      key,
      now,
      epoch,
      onRows: onRows,
      rowLimit: 4,
    );
  }

  /// Up to two first pages of public cards and one optional category rail.
  /// Unused replies stay in memory and only a matching read can use them.
  Future<void> prepareList(
    Map<String, dynamic> parameters, {
    bool fromPromotion = false,
    bool withCategoryRail = false,
    void Function(List<dynamic>)? onRows,
  }) async {
    const path = '/wp-json/wc/store/v1/products';
    final query = Map<String, dynamic>.unmodifiable(parameters);
    final count = query['per_page'];
    if (query['page'] != 1 || count is! int || count < 1 || count > 24) return;
    final recent = query['orderby'] == 'date' && query['order'] == 'desc';
    var prepareRail = false;
    if (fromPromotion) {
      // Only a public, store-configured Home action can opt in here. Typed
      // searches, multi-category routes, filters and page two never speculate.
      final phrase = query['search'];
      final category = query['category'];
      final searchAction =
          query.length == 3 &&
          phrase is String &&
          phrase.trim().isNotEmpty &&
          phrase.length <= 80;
      final categoryAction =
          query.length == 5 &&
          recent &&
          category is String &&
          RegExp(r'^[1-9][0-9]{0,17}$').hasMatch(category);
      if (!searchAction && !categoryAction) return;
      prepareRail = categoryAction && withCategoryRail;
    } else {
      final popular =
          query.length == 4 &&
          query['orderby'] == 'popularity' &&
          query['order'] == 'desc';
      final discounts = query.length == 5 && recent && query['on_sale'] == true;
      if (!popular && !discounts) return;
    }
    final epoch = _preparationEpoch;
    await (_loaded ??= _load());
    final key = _listKey(path, query);
    final now = _now();
    _prepared.removeWhere((_, item) => now.difference(item.at) >= _lookahead);
    if (!_canPrepare(key, epoch)) return;
    final cards = _prepared.keys.where((k) => k != _railKey);
    if (cards.length >= 2) {
      // A newly selected tab takes priority over unvisited Home destinations.
      if (fromPromotion) return;
      _prepared.remove(cards.first);
    }
    final products = _preparePage(
      path,
      query,
      key,
      now,
      epoch,
      onRows: fromPromotion ? onRows : null,
    );
    // Start cards first. A slow or unsupported rail must never delay their
    // thumbnails, fetch later pages or trigger a speculative Store API fallback.
    if (prepareRail && _canPrepare(_railKey, epoch)) {
      unawaited(
        _preparePage(
          _railPath,
          {..._railPage, '_mobile_cache_bust': now.millisecondsSinceEpoch},
          _railKey,
          now,
          epoch,
        ),
      );
    }
    await products;
  }

  Future<void> _preparePage(
    String path,
    Map<String, dynamic> query,
    String key,
    DateTime now,
    int epoch, {
    void Function(List<dynamic>)? onRows,
    int rowLimit = 2,
  }) async {
    final label = AppConfig.isTestBuild ? _shortcutLabel(path, query) : null;
    if (label != null) debugPrint('HomeTiming shortcut_${label}_start');
    final read = Future<StoreApiResponse>.sync(
      () => network.get(path, queryParameters: query),
    );
    _prepared[key] = (at: now, read: read);
    void forget() {
      if (identical(_prepared[key]?.read, read)) _prepared.remove(key);
    }

    try {
      final response = await read;
      final rows = response.data;
      if (label != null) {
        final result = rows is List && response.statusCode == 200
            ? 'complete'
            : 'invalid';
        debugPrint(
          'HomeTiming shortcut_${label}_$result ${_now().difference(now).inMilliseconds}',
        );
      }
      if (rows is! List || response.statusCode != 200) {
        forget();
      } else if (onRows != null &&
          _preparationEpoch == epoch &&
          identical(_prepared[key]?.read, read) &&
          _now().difference(now) < _lookahead) {
        // An abandoned, superseded or consumed page must not initiate media.
        // The immutable slice prevents a media consumer changing the list.
        try {
          onRows(List<dynamic>.unmodifiable(rows.take(rowLimit)));
        } catch (_) {
          // Optional artwork cannot invalidate a successful listing.
        }
      }
    } catch (_) {
      if (label != null) debugPrint('HomeTiming shortcut_${label}_error');
      forget();
    }
  }

  final _invalidated = <String>{};
  int _generation = 0;
  void invalidate() {
    _generation++;
    discardPreparedLists();
    _invalidated.addAll(_entries.keys);
    _checked.clear();
  }

  final _pending =
      <String, ({int generation, Future<StoreApiResponse> future})>{};
  final _queuedRefreshes = <String, Future<StoreApiResponse>>{};
  final _checked = <String, DateTime>{};
  Future<void>? _loaded;
  Future<void> _writing = Future.value();
  Future<void>? _queuedSave;
  static const maxAge = Duration(days: 7);
  static const refreshInterval = Duration(minutes: 1);
  static final _detail = RegExp(
    r'^/wp-json/(?:wc/store/v1/products/\d+|mobishop/v1/products/\d+/variations)$',
  );
  static const maxBytes = 8 * 1024 * 1024;

  static String snapshotPreferenceKey(String store) =>
      'public_catalog_v1:${Uri.encodeComponent(store)}';

  static bool supports(String path) => RegExp(
    r'^/wp-json/(wc/store/v1/products(?:/\d+|/categories|/collection-data|/attributes(?:/\d+/terms)?)?|mobishop/v1/(?:category-page|products/\d+/variations))$',
  ).hasMatch(path);

  Future<void> _load() async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_key);
      if (raw == null || raw.length > maxBytes) return;
      _entries.addAll(await readCatalogEntries(raw, maxBytes));
      if (_generation > 0) _invalidated.addAll(_entries.keys);
    } catch (_) {
      /* A corrupt/full cache must never break catalog reads. */
    }
  }

  void _discard(String key) {
    _entries.remove(key);
    _recent.remove(key);
    _checked.remove(key);
    _invalidated.remove(key);
  }

  Future<void> _save() {
    // All updates waiting behind a disk write share the next fresh snapshot.
    if (_queuedSave != null) return _queuedSave!;
    _writing = _writing.then((_) async {
      _queuedSave = null;
      try {
        // Measure escaped keys, colons and delimiters before joining. Evict
        // oldest pages in one pass, freezing this write before any await.
        final labels = {for (final key in _entries.keys) key: jsonEncode(key)};
        var length = 2; // Braces.
        for (final entry in _entries.entries) {
          if (length > 2) length++; // Comma.
          length += labels[entry.key]!.length + 1 + entry.value.length;
        }
        while (length > maxBytes && _entries.isNotEmpty) {
          final key = _entries.keys.first;
          length -= labels[key]!.length + 2 + _entries[key]!.length;
          _discard(key);
        }
        final parts = <String>['{'];
        for (final entry in _entries.entries) {
          if (parts.length > 1) parts.add(',');
          parts.addAll([labels[entry.key]!, ':', entry.value]);
        }
        parts.add('}');
        final encoded = await writeCatalogEntries(parts);
        await (await SharedPreferences.getInstance()).setString(_key, encoded);
      } catch (_) {
        /* Browsing remains available if local storage is full. */
      }
    });
    return _queuedSave = _writing;
  }

  @override
  Future<StoreApiResponse> get(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    if (path == '/wp-json/wc/store/v1/products/tags') {
      // A filter's UI timeout must not start another identical in-flight read.
      // Tags still have no settled/disk cache; each later visit reads the store.
      final key =
          '$path?${jsonEncode(SplayTreeMap<String, dynamic>.from({...?queryParameters}))}';
      return _readOnce(
        key,
        (_) => network.get(path, queryParameters: queryParameters),
      );
    }
    if (!supports(path)) {
      return network.get(path, queryParameters: queryParameters);
    }
    // The first public card page always needs a network read (even a disk
    // hit is revalidated). Start the transport alongside the initial snapshot.
    // Only _refresh may commit it, after restore and the generation check.
    final generation = _generation;
    // A restored detail always needs a fresh validation too. Start only
    // the first transport early so concurrent readers still join _readOnce.
    final startRead =
        _loaded == null &&
        (_detail.hasMatch(path) ||
            (path == '/wp-json/wc/store/v1/products' &&
                queryParameters?['page'] == 1 &&
                queryParameters?['_fields'] is String));
    final loaded = _loaded ??= _load();
    final early = startRead
        ? Future<StoreApiResponse>.sync(
            () => network.get(path, queryParameters: queryParameters),
          )
        : null;
    // Observe early failures even if publication supersedes the request.
    early?.ignore();
    await loaded;
    final key = _listKey(path, queryParameters);
    final prepared = _prepared.remove(key);
    final elapsed = prepared == null ? null : _now().difference(prepared.at);
    final ready = elapsed != null && !elapsed.isNegative && elapsed < _lookahead
        ? prepared?.read
        : null;
    if (AppConfig.isTestBuild) {
      final label = _shortcutLabel(path, queryParameters);
      if (label != null) {
        final result = ready != null && generation == _generation
            ? 'join ${elapsed?.inMilliseconds}'
            : 'miss';
        debugPrint('HomeTiming shortcut_${label}_$result');
      }
    }
    Future<StoreApiResponse> refresh() => _refresh(
      key,
      path,
      queryParameters,
      generation == _generation ? early ?? ready : null,
    );
    final entry = _entries[key];
    final saved = entry == null
        ? null
        : _recent[key] ?? (jsonDecode(entry) as Map<String, dynamic>);
    if (saved != null &&
        _now().difference(
              DateTime.fromMillisecondsSinceEpoch(saved['saved'] as int),
            ) <
            maxAge) {
      try {
        _remember(key, saved);
        final response = StoreApiResponse(
          data: saved['data'],
          fromSnapshot: true,
          statusCode: 200,
          headers: (saved['headers'] as Map).map(
            (k, v) => MapEntry('$k', (v as List).cast<String>()),
          ),
        );
        // A list can render immediately and update on the next visit. On the
        // detail screen the controller keeps this result, so join its refresh
        // rather than silently writing updated charts and stock to disk only.
        final checked = _checked[key];
        final detail = _detail.hasMatch(path);
        final needsRefresh =
            checked == null || _now().difference(checked) >= refreshInterval;
        if (_invalidated.contains(key) ||
            (detail && (needsRefresh || _pending.containsKey(key)))) {
          try {
            return await refresh();
          } on StoreApiException catch (error) {
            if (!{
              StoreApiFailureKind.connection,
              StoreApiFailureKind.timeout,
              StoreApiFailureKind.server,
            }.contains(error.kind)) {
              rethrow;
            }
            if (detail) _invalidated.add(key);
            return response;
          }
        }
        if (needsRefresh) {
          unawaited(
            refresh().then<void>((_) {}, onError: (Object _, StackTrace _) {}),
          );
        }
        return response;
      } on StoreApiException {
        rethrow;
      } catch (_) {
        _discard(key);
      }
    }
    return refresh();
  }

  Future<StoreApiResponse> _readOnce(
    String key,
    Future<StoreApiResponse> Function(int generation) read,
  ) {
    final active = _pending[key];
    final generation = _generation;
    if (active != null && active.generation == generation) {
      return active.future;
    }

    final queued = _queuedRefreshes[key];
    if (queued != null) return queued;
    if (active != null) {
      // The older result is only for its original callers. Wait for it to settle
      // and capture the newest generation when the shared follow-up starts.
      return _queuedRefreshes[key] = active.future
          .then<void>((_) {}, onError: (Object _, StackTrace _) {})
          .then((_) {
            _queuedRefreshes.remove(key);
            return _readOnce(key, read);
          });
    }

    Future<StoreApiResponse> startRead() async => read(generation);

    final future = startRead().whenComplete(() {
      _pending.remove(key);
    });
    _pending[key] = (generation: generation, future: future);
    return future;
  }

  Future<StoreApiResponse> _refresh(
    String key,
    String path,
    Map<String, dynamic>? query,
    Future<StoreApiResponse>? early,
  ) {
    return _readOnce(key, (generation) async {
      _checked[key] = _now();
      while (_checked.length > 192) {
        _checked.remove(_checked.keys.first);
      }
      try {
        final response =
            await (early ?? network.get(path, queryParameters: query));
        // A response started before Publish belongs only to its original caller.
        if (generation != _generation) return response;
        if (response.statusCode != null && response.statusCode != 200) {
          return response;
        }
        final value = <String, dynamic>{
          'saved': _now().millisecondsSinceEpoch,
          'data': response.data,
          'headers': response.headers,
        };
        final json = jsonEncode(value);
        if (json.length <= 512 * 1024) {
          _entries.remove(key);
          _entries[key] = json;
          _remember(key, value);
          while (_entries.length > 96) {
            _discard(_entries.keys.first);
          }
          // The fresh public response is ready for the screen. Persist it on
          // the existing ordered queue without delaying rendering on disk I/O.
          // _save catches storage failures; access-error eviction below still
          // waits for persistence before propagating the error.
          unawaited(_save());
        }
        if (generation == _generation) _invalidated.remove(key);
        return response;
      } on StoreApiException catch (error) {
        if (generation == _generation &&
            !{
              StoreApiFailureKind.connection,
              StoreApiFailureKind.timeout,
              StoreApiFailureKind.server,
            }.contains(error.kind)) {
          _entries.remove(key);
          _recent.remove(key);
          await _save();
        }
        rethrow;
      }
    });
  }
}
