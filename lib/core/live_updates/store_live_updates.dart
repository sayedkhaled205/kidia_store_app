import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'store_change_signal.dart';
import 'store_change_transport.dart';

/// Foreground revision reconciliation complements immediate push hints.
/// It never holds a PHP worker in a long poll or overlaps revision requests.
final class StoreLiveUpdates {
  StoreLiveUpdates({
    required this.transport,
    required String configuredOrigin,
    required this.currentSessionToken,
    this.canDeferInitialGuestRead,
    this.interval = const Duration(seconds: 15),
    this.guestPollInterval,
    this.maxBackoff = const Duration(seconds: 60),
    this.coalesceDelay = const Duration(milliseconds: 100),
    math.Random? random,
  }) : _random = random ?? math.Random() {
    const minimum = Duration(seconds: 1);
    final guest = guestPollInterval;
    if (interval < minimum ||
        maxBackoff < interval ||
        (guest != null && (guest < minimum || maxBackoff < guest))) {
      throw ArgumentError('Live-update intervals must be bounded.');
    }
    _queue = StoreChangeSignalQueue(
      configuredOrigin: configuredOrigin,
      currentSessionScope: () => sessionScope,
    );
  }

  final StoreChangeTransport transport;
  final String? Function() currentSessionToken;
  final Future<bool> Function()? canDeferInitialGuestRead;
  final Duration interval;
  final Duration? guestPollInterval;
  final Duration maxBackoff;
  final Duration coalesceDelay;
  final math.Random _random;
  late final StoreChangeSignalQueue _queue;
  final _changes = StreamController<Set<StoreChangeDomain>>.broadcast();
  final _revisions = <StoreChangeDomain, String>{};
  Timer? _timer;
  Timer? _hintTimer;
  String? _scope;
  String? _scopeToken;
  bool _active = false;
  bool _hasActivated = false;
  bool _checkingInitialGuest = false;
  bool _disposed = false;
  bool _pendingRead = false;
  bool _pendingForce = false;
  int _failures = 0;
  Future<void>? _reading;

  Stream<Set<StoreChangeDomain>> get changes => _changes.stream;

  /// Allows optional work to yield to a running revision check without
  /// starting a new check or delaying an explicit customer request.
  bool get isReconciling =>
      _checkingInitialGuest || _reading != null || _pendingRead;

  String? get sessionScope =>
      _scopeToken != null && _scopeToken == currentSessionToken()
      ? _scope
      : null;

  void setActive(bool value) {
    if (_disposed || _active == value) return;
    _active = value;
    _timer?.cancel();
    _hintTimer?.cancel();
    _hintTimer = null;
    _checkingInitialGuest = false;
    if (!value) {
      _queue.drain();
      return;
    }
    final firstActivation = !_hasActivated;
    _hasActivated = true;
    final canDefer = canDeferInitialGuestRead;
    if (firstActivation && currentSessionToken() == null && canDefer != null) {
      _checkingInitialGuest = true;
      // Keep the first read bounded even if the local cache cannot be opened.
      _timer = Timer(_nextDelay(), () => unawaited(reconcile(force: true)));
      unawaited(_startInitialGuestRead(canDefer));
      return;
    }
    unawaited(reconcile(force: true));
  }

  Future<void> _startInitialGuestRead(Future<bool> Function() canDefer) async {
    var defer = false;
    try {
      defer = await canDefer();
    } catch (_) {
      // If the cache cannot be checked, reconcile immediately.
    }
    if (_disposed || !_active || !_checkingInitialGuest) return;
    _checkingInitialGuest = false;
    // A cold guest's catalog is already loading from the store.
    if (!defer || currentSessionToken() != null) {
      await reconcile(force: true);
    }
  }

  /// Login/logout/user-switch invalidates private baselines before any read.
  void sessionChanged() {
    if (_disposed) return;
    _scope = null;
    _scopeToken = null;
    _revisions.removeWhere((domain, _) => domain.requiresSession);
    _queue.drain();
    if (_active) unawaited(reconcile(force: true));
  }

  /// Raw FCM data must be exactly the allowlisted change envelope. Marketing
  /// messages, payloads with URLs/PII and mismatched session hints are rejected.
  bool acceptHint(Object? raw) {
    if (!_active || _disposed || raw is! Map) return false;
    final payload = <Object?, Object?>{...raw};
    final domains = payload['domains'];
    if (domains is String) {
      if (domains.length > 128) return false;
      try {
        payload['domains'] = jsonDecode(domains);
      } catch (_) {
        return false;
      }
    }
    if (!_queue.add(payload)) return false;
    _hintTimer ??= Timer(coalesceDelay, () {
      _hintTimer = null;
      if (!_active || _disposed) return;
      final domains = _queue.drain();
      if (domains.isNotEmpty) _changes.add(domains);
      unawaited(reconcile());
    });
    return true;
  }

  /// Resume/reconnect uses force so missed or unsupported push delivery cannot
  /// leave an already open screen relying on its pre-suspension cache.
  Future<void> reconcile({bool force = false}) {
    if (_disposed || !_active) return Future<void>.value();
    _checkingInitialGuest = false;
    _pendingRead = true;
    _pendingForce = _pendingForce || force;
    _timer?.cancel();
    return _reading ??= _readLoop();
  }

  Future<void> _readLoop() async {
    try {
      // Coalesce concurrent hints/session changes. Two batches bound one burst.
      for (int batch = 0; batch < 2 && _pendingRead && _active; batch++) {
        _pendingRead = false;
        final force = _pendingForce;
        _pendingForce = false;
        final requestToken = currentSessionToken();
        try {
          final snapshot = await transport.readRevisions(
            sessionToken: requestToken,
          );
          if (_disposed || !_active) return;
          if (requestToken != currentSessionToken()) {
            _pendingRead = true;
            _pendingForce = true;
            continue;
          }
          final recovered = _failures > 0;
          _failures = 0;
          _scope = snapshot.sessionScope;
          _scopeToken = snapshot.sessionScope != null ? requestToken : null;
          final changed = <StoreChangeDomain>{};
          for (final entry in snapshot.revisions.entries) {
            if (entry.key.requiresSession && sessionScope == null) continue;
            if (force || recovered || _revisions[entry.key] != entry.value) {
              changed.add(entry.key);
            }
            _revisions[entry.key] = entry.value;
          }
          if (changed.isNotEmpty) _changes.add(Set.unmodifiable(changed));
        } catch (_) {
          if (!_disposed && _active) _failures = (_failures + 1).clamp(0, 8);
          // No cached customer payload is substituted, no unhandled network
          // errors, and no permission bypass when the endpoint rejects a read.
        }
      }
    } finally {
      _reading = null;
      if (_active && !_disposed) {
        final delay = _pendingRead ? Duration.zero : _nextDelay();
        _timer = Timer(delay, () => unawaited(reconcile()));
      }
    }
  }

  Duration _nextDelay() {
    final guest = guestPollInterval;
    final base = guest != null && currentSessionToken() == null
        ? guest.inMilliseconds
        : interval.inMilliseconds;
    final limit = maxBackoff.inMilliseconds;
    final delay = math.min(base * (1 << _failures), limit);
    // Spread fallback reads across shoppers, even after a shared outage.
    // Push hints and lifecycle/session reconciliation bypass this timer.
    final spread = math.min(base ~/ 5, 3000);
    final earliest = math.max(1000, delay - spread);
    final latest = math.min(limit, delay + spread);
    return Duration(
      milliseconds: earliest + _random.nextInt(latest - earliest + 1),
    );
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _active = false;
    _timer?.cancel();
    _hintTimer?.cancel();
    _queue.dispose();
    unawaited(_changes.close());
  }
}
