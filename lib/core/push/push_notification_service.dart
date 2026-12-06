import 'dart:async';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../analytics/installation_client_id.dart';
import 'push_binding_store.dart';
import 'push_bootstrap_config.dart';
import 'push_messaging_client.dart';
import 'foreground_push_notice.dart';
import 'push_checkout_attribution.dart';
import 'push_event_outbox.dart';

final pushNotificationServiceProvider = Provider<PushNotificationService>(
  (ref) => PushNotificationService.instance,
);

final class PushNotificationService with WidgetsBindingObserver {
  static const Duration _networkTimeout = Duration(seconds: 12);

  PushNotificationService._()
    : _dio = Dio(
        BaseOptions(
          connectTimeout: _networkTimeout,
          receiveTimeout: _networkTimeout,
          sendTimeout: _networkTimeout,
          followRedirects: false,
        ),
      ),
      _messaging = FirebasePushMessagingClient(),
      _configUrl = AppConfig.pushConfigUrl.trim(),
      _platform = defaultTargetPlatform == TargetPlatform.iOS
          ? 'ios'
          : 'android',
      _enabled =
          !kIsWeb &&
          !AppConfig.isCmsPreview &&
          (defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.iOS),
      _observeLifecycle = true,
      _bindingStore = AppConfig.hasConfiguredStore
          ? PushBindingStore(AppConfig.apiBaseUrl)
          : null,
      _merchantUrl = AppConfig.apiBaseUrl,
      _retryBase = const Duration(seconds: 5);

  @visibleForTesting
  PushNotificationService.forTesting({
    required Dio dio,
    required PushMessagingClient messaging,
    required String configUrl,
    String platform = 'android',
    Duration retryBase = const Duration(seconds: 5),
    PushBindingStore? bindingStore,
    String merchantUrl = '',
    // Retain readable public names for the dependency-injection seam.
    // ignore: prefer_initializing_formals
  }) : _dio = dio,
       // ignore: prefer_initializing_formals
       _messaging = messaging,
       // ignore: prefer_initializing_formals
       _configUrl = configUrl,
       // ignore: prefer_initializing_formals
       _platform = platform,
       _enabled = true,
       _observeLifecycle = false,
       // ignore: prefer_initializing_formals
       _bindingStore = bindingStore,
       // ignore: prefer_initializing_formals
       _merchantUrl = merchantUrl,
       // ignore: prefer_initializing_formals
       _retryBase = retryBase;

  static final PushNotificationService instance = PushNotificationService._();

  final Dio _dio;
  final PushMessagingClient _messaging;
  final String _configUrl;
  final String _platform;
  final bool _enabled;
  final bool _observeLifecycle;
  final Duration _retryBase;
  final PushBindingStore? _bindingStore;
  final String _merchantUrl;
  String? _identityToken;
  String _identityScope = '';
  int _identityEpoch = 0;
  bool _identityKnown = false;
  bool _initialMessageRead = false;
  Map<String, dynamic>? _pendingScopedAction;
  final identityChanges = ValueNotifier<int>(0);
  final _storeChangeHints = StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get storeChangeHints => _storeChangeHints.stream;
  final _openedActions = StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get openedActions => _openedActions.stream;
  final _foregroundNotices = StreamController<ForegroundPushNotice>.broadcast();
  Stream<ForegroundPushNotice> get foregroundNotices =>
      _foregroundNotices.stream;
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  Map<String, dynamic>? _pendingOpenedAction;
  Uri? _registrationUrl;
  Uri? _eventsUrl;
  Timer? _retryTimer;
  Timer? _eventRetryTimer;
  PushEventOutbox? _eventOutbox;
  Future<void>? _initializing;
  Future<String>? _clientId;
  String? _pendingToken;
  int _retryAttempt = 0;
  bool _ready = false;
  bool _listening = false;
  bool _observing = false;
  bool _permissionDenied = false;
  bool _detachNeedsRetry = false;
  bool _active = true;
  bool _disposed = false;

  void setIdentity(String? token) {
    if (!_enabled || _disposed || (_identityKnown && token == _identityToken)) {
      return;
    }
    _identityKnown = true;
    _identityToken = token;
    _identityScope = '';
    _identityEpoch++;
    identityChanges.value++;
    _pendingOpenedAction = null;
    _pendingScopedAction = null;
    _ready = false;
    unawaited(initialize());
  }

  /// Invalidate locally before any logout wait; persist cleanup without the bearer.
  Future<void> endIdentity(String token) async {
    if (!_enabled || _disposed || (_identityKnown && _identityToken != token)) {
      return;
    }
    _identityToken = null;
    _identityScope = '';
    _identityKnown = true;
    _identityEpoch++;
    identityChanges.value++;
    _pendingOpenedAction = null;
    _pendingScopedAction = null;
    _ready = false;
    try {
      _detachNeedsRetry = _bindingStore != null;
      await _bindingStore?.next(detach: true);
    } finally {
      unawaited(initialize());
    }
  }

  bool acceptsAction(Map<String, dynamic> data) {
    final scope = data['session_scope']?.toString() ?? '';
    return scope.isEmpty ||
        (_identityKnown && _identityToken != null && scope == _identityScope);
  }

  Map<String, dynamic>? takePendingOpenedAction() {
    final action = _pendingOpenedAction;
    _pendingOpenedAction = null;
    return action;
  }

  Future<void> initialize() {
    if (_disposed ||
        !_enabled ||
        _configUrl.isEmpty ||
        _ready ||
        !_active ||
        (_bindingStore != null && !_identityKnown)) {
      return Future<void>.value();
    }
    final running = _initializing;
    if (running != null) return running;
    if (_observeLifecycle && !_observing) {
      WidgetsBinding.instance.addObserver(this);
      _observing = true;
    }
    _retryTimer?.cancel();
    return _initializing = _initialize().whenComplete(() {
      _initializing = null;
      if (!_ready && (!_permissionDenied || _detachNeedsRetry)) {
        _scheduleRetry();
      }
    });
  }

  Future<void> _initialize() async {
    final epoch = _identityEpoch;
    try {
      final merchant = Uri.tryParse(_merchantUrl);
      if (_bindingStore != null && merchant != null) {
        final endpoint = merchant.replace(
          path:
              '${merchant.path.replaceFirst(RegExp(r'/$'), '')}/wp-json/mobishop/v1/push/devices',
          query: null,
          fragment: null,
        );
        if (!_trustedRegistration(endpoint)) {
          throw StateError('Untrusted push endpoint');
        }
        await _flushPendingDetach(endpoint);
      }
      // Cleanup does not need notification permission, and must keep retrying
      // offline. Once it completes, do not ask a denied permission again.
      if (_permissionDenied || _disposed) return;
      final uri = Uri.parse(_configUrl);
      if (uri.scheme != 'https' ||
          uri.host.isEmpty ||
          uri.userInfo.isNotEmpty) {
        _permissionDenied = true;
        return;
      }
      final response = await _dio.getUri<dynamic>(
        uri.replace(
          queryParameters: {...uri.queryParameters, 'platform': _platform},
        ),
      );
      if (_disposed || response.data is! Map<String, dynamic>) return;
      final config = PushBootstrapConfig.fromJson(response.data);
      final options = config.firebase;
      if (!config.canRegister ||
          options == null ||
          !options.supportsPlatform(_platform)) {
        return;
      }

      if (_bindingStore != null &&
          !_trustedRegistration(config.registrationUrl)) {
        throw StateError('Push registration does not belong to the merchant');
      }

      await _messaging.configure(options);
      if (_disposed) return;
      _registrationUrl = config.registrationUrl;
      _eventsUrl = config.eventsUrl;
      if (_eventsUrl != null && _eventOutbox?.endpoint != _eventsUrl) {
        _eventOutbox = PushEventOutbox(_dio, _eventsUrl!);
      }
      _permissionDenied = !await _messaging.requestPermission();
      if (_disposed || _permissionDenied) return;
      _listen();
      final token = _pendingToken ?? await _messaging.getToken(_platform);
      if (_disposed || token == null || token.isEmpty) return;
      await _registerToken(token);
      if (_disposed || epoch != _identityEpoch) return;
      if (_pendingToken == token) _pendingToken = null;
      _ready = _pendingToken == null;
      if (_ready) _retryAttempt = 0;
      final pendingAction = _pendingScopedAction;
      _pendingScopedAction = null;
      if (pendingAction != null) {
        _publishOpenedAction(RemoteMessage(data: pendingAction));
      }
      if (!_initialMessageRead) {
        _initialMessageRead = true;
        unawaited(_readInitialMessage());
      }
      unawaited(_flushEvents());
    } catch (_) {
      // Requests can contain device tokens: never log them on failure.
      debugPrint('MobiShop push is waiting to reconnect.');
    }
  }

  void _scheduleRetry() {
    if (_disposed || !_active || _retryTimer?.isActive == true) return;
    final multiplier = 1 << min(_retryAttempt++, 6);
    final milliseconds = min(_retryBase.inMilliseconds * multiplier, 60000);
    _retryTimer = Timer(Duration(milliseconds: milliseconds), () {
      unawaited(initialize());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Dismissing the permission prompt must not immediately ask again.
    if (state == AppLifecycleState.inactive) return;
    final wasActive = _active;
    _active = state == AppLifecycleState.resumed;
    if (!_active) {
      _retryTimer?.cancel();
      _eventRetryTimer?.cancel();
      return;
    }
    if (wasActive) {
      if (!_ready && !_permissionDenied) unawaited(initialize());
      return;
    }
    _permissionDenied = false;
    _ready = false;
    _retryAttempt = 0;
    unawaited(initialize());
  }

  void _listen() {
    if (_listening) return;
    _listening = true;
    _subscriptions.add(
      _messaging.tokenRefreshes.listen(
        (token) {
          _pendingToken = token;
          _ready = false;
          unawaited(initialize());
        },
        onError: (Object _) {
          _ready = false;
          _scheduleRetry();
        },
      ),
    );
    _subscriptions.add(
      _messaging.messages.listen((message) {
        _publishStoreChangeHint(message);
        _publishForegroundNotice(message);
        unawaited(_recordEvent(message, 'delivered'));
      }, onError: (Object _) {}),
    );
    _subscriptions.add(
      _messaging.openedMessages.listen((message) {
        _publishStoreChangeHint(message);
        _publishOpenedAction(message);
        unawaited(_recordEvent(message, 'opened'));
      }, onError: (Object _) {}),
    );
  }

  Future<void> _readInitialMessage() async {
    try {
      final message = await _messaging.getInitialMessage();
      if (_disposed || message == null) return;
      _publishStoreChangeHint(message);
      _publishOpenedAction(message);
      await _recordEvent(message, 'opened');
    } catch (_) {
      debugPrint('MobiShop push could not read the initial notification.');
    }
  }

  void _publishStoreChangeHint(RemoteMessage message) {
    if (!_disposed && message.data['type'] == 'mobishop_store_change') {
      _storeChangeHints.add(Map<String, dynamic>.unmodifiable(message.data));
    }
  }

  void _publishOpenedAction(RemoteMessage message) {
    if (!_disposed &&
        !_ready &&
        _identityToken != null &&
        !acceptsAction(message.data)) {
      _pendingScopedAction = Map<String, dynamic>.from(message.data);
      return;
    }
    if (_disposed ||
        !acceptsAction(message.data) ||
        message.data['type'] == 'mobishop_store_change') {
      return;
    }
    final action = Map<String, dynamic>.unmodifiable(message.data);
    if (_openedActions.hasListener) {
      _openedActions.add(action);
    } else {
      _pendingOpenedAction = action;
    }
  }

  void _publishForegroundNotice(RemoteMessage message) {
    // iOS uses its native foreground presentation configured by the SDK adapter.
    if (_disposed ||
        !acceptsAction(message.data) ||
        _platform != 'android' ||
        message.data['type'] == 'mobishop_store_change') {
      return;
    }
    final title =
        (message.notification?.title ?? message.data['title']?.toString() ?? '')
            .trim();
    final body =
        (message.notification?.body ?? message.data['body']?.toString() ?? '')
            .trim();
    if (title.isEmpty && body.isEmpty) return;
    _foregroundNotices.add(
      ForegroundPushNotice(title: title, body: body, data: message.data),
    );
  }

  Future<void> recordForegroundOpened(Map<String, dynamic> data) =>
      _recordEvent(RemoteMessage(data: data), 'opened');

  Future<String> _getClientId() =>
      _clientId ??= _loadClientId().catchError((Object error) {
        _clientId = null;
        throw error;
      });

  Future<String> _loadClientId() async {
    if (_merchantUrl.isNotEmpty) return InstallationClientId.load(_merchantUrl);
    final preferences = await SharedPreferences.getInstance();
    var clientId = preferences.getString('mobishop_push_client_id') ?? '';
    if (clientId.isEmpty) {
      final random = Random.secure().nextInt(1 << 32);
      clientId = 'device_${DateTime.now().microsecondsSinceEpoch}_$random';
      await preferences.setString('mobishop_push_client_id', clientId);
    }
    return clientId;
  }

  Future<void> _registerToken(String token) async {
    final url = _registrationUrl;
    if (_disposed || url == null) return;
    final clientId = await _getClientId();
    if (_disposed) return;
    final store = _bindingStore;
    if (store != null) {
      final epoch = _identityEpoch;
      final credential = _identityToken;
      if (!_trustedRegistration(url)) {
        throw StateError('Untrusted push endpoint');
      }
      await _flushPendingDetach(url);
      if (_disposed || epoch != _identityEpoch) return;
      final operation = await store.next(detach: false);
      if (_disposed || epoch != _identityEpoch) return;
      final response = await _sendBinding(url, {
        ...PushBindingStore.request(operation),
        'operation': 'register',
        'token': token,
        'platform': _platform,
        'client_id': clientId,
        'locale': AppConfig.storeLocale,
        'test': AppConfig.isTestBuild,
      }, credential: credential);
      if (_disposed || epoch != _identityEpoch) return;
      final scope = response['session_scope']?.toString() ?? '';
      if (credential != null &&
          !RegExp(r'^mss1_[a-f0-9]{64}$').hasMatch(scope)) {
        throw StateError('Missing verified push owner');
      }
      _identityScope = scope;
      await store.acknowledge(operation['revision'] as int);
      return;
    }
    await _dio.postUri<dynamic>(
      url,
      data: <String, dynamic>{
        'token': token,
        'platform': _platform,
        'client_id': clientId,
        'locale': AppConfig.storeLocale,
        'test': AppConfig.isTestBuild,
      },
    );
  }

  bool _trustedRegistration(Uri? endpoint) {
    final merchant = Uri.tryParse(_merchantUrl.trim());
    if (endpoint == null ||
        merchant == null ||
        merchant.scheme != 'https' ||
        merchant.host.isEmpty ||
        merchant.userInfo.isNotEmpty) {
      return false;
    }
    final prefix = merchant.path.replaceFirst(RegExp(r'/$'), '');
    return endpoint.scheme == 'https' &&
        endpoint.origin == merchant.origin &&
        endpoint.userInfo.isEmpty &&
        endpoint.path == '$prefix/wp-json/mobishop/v1/push/devices' &&
        !endpoint.hasQuery &&
        !endpoint.hasFragment;
  }

  Future<void> _flushPendingDetach(Uri endpoint) async {
    final store = _bindingStore;
    if (store == null) return;
    _detachNeedsRetry = true;
    if (await store.pendingDetach() == null) {
      _detachNeedsRetry = false;
      return;
    }
    final detach = await store.next(detach: true);
    await _sendBinding(endpoint, {
      ...PushBindingStore.request(detach),
      'operation': 'detach',
      'platform': _platform,
    });
    await store.acknowledge(detach['revision'] as int);
    _detachNeedsRetry = await store.pendingDetach() != null;
  }

  Future<Map<String, dynamic>> _sendBinding(
    Uri url,
    Map<String, dynamic> body, {
    String? credential,
  }) async {
    final response = await _dio.postUri<dynamic>(
      url,
      data: body,
      options: Options(
        followRedirects: false,
        maxRedirects: 0,
        headers: {'X-MobiShop-Session': ?credential},
      ),
    );
    if (response.realUri != url ||
        (response.statusCode ?? 0) < 200 ||
        (response.statusCode ?? 0) >= 300 ||
        response.data is! Map ||
        response.data['binding_version'] != 2 ||
        response.data['registered'] != (body['operation'] == 'register') ||
        response.data['revision'] != body['revision']) {
      throw StateError('Push binding was not acknowledged');
    }
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<void> _recordEvent(RemoteMessage message, String event) async {
    final url = _eventsUrl;
    final notificationId = message.data['notification_id']?.toString() ?? '';
    if (_disposed ||
        !acceptsAction(message.data) ||
        url == null ||
        notificationId.isEmpty) {
      return;
    }
    final epoch = _identityEpoch;
    try {
      final clientId = await _getClientId();
      if (_disposed || epoch != _identityEpoch || !acceptsAction(message.data)) {
        return;
      }
      // Customer attribution is already tied to the verified notification owner;
      // don't leave an anonymous click marker that could follow a new account.
      if (event == 'opened' &&
          (message.data['session_scope']?.toString() ?? '').isEmpty) {
        await PushCheckoutAttribution.opened(url);
      }
      if (_disposed || epoch != _identityEpoch || !acceptsAction(message.data)) {
        return;
      }
      final pending = await _eventOutbox?.enqueue(<String, dynamic>{
        'notification_id': notificationId,
        'event': event,
        'client_id': clientId,
      });
      if (pending == true) _scheduleEventRetry();
    } catch (_) {
      // Optional analytics must not break notification navigation or the app.
      debugPrint('MobiShop push event could not be recorded.');
    }
  }

  void _scheduleEventRetry() {
    if (_disposed || !_active || _eventRetryTimer?.isActive == true) return;
    _eventRetryTimer = Timer(const Duration(seconds: 30), () {
      unawaited(_flushEvents());
    });
  }

  Future<void> _flushEvents() async {
    if (_disposed || !_active) return;
    if (await _eventOutbox?.flush() == true) _scheduleEventRetry();
  }

  @visibleForTesting
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _retryTimer?.cancel();
    _eventRetryTimer?.cancel();
    if (_observing) WidgetsBinding.instance.removeObserver(this);
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    await _storeChangeHints.close();
    await _openedActions.close();
    await _foregroundNotices.close();
    identityChanges.dispose();
  }
}
