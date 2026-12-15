import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../config/app_config.dart';
import 'app_design_bundle58.dart';
import 'live_app_design.dart';

const liveDesignEndpoint = String.fromEnvironment('APP_DESIGN_UPDATE_URL');
final liveAppDesignProvider =
    NotifierProvider<LiveDesignNotifier, AppDesignBundle58?>(
      LiveDesignNotifier.new,
    );

class LiveDesignNotifier extends Notifier<AppDesignBundle58?> {
  LiveAppDesign? _engine;
  // Reading the embedded design during the first build must not construct
  // a client or hash the entire bundle for the cache and the ETag.
  @override
  AppDesignBundle58? build() => null;

  @protected
  LiveAppDesign? createEngine() {
    if (AppConfig.isCmsPreview ||
        liveDesignEndpoint.isEmpty ||
        AppConfig.appDesignBundle.isEmpty) {
      return null;
    }
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 8),
        receiveTimeout: const Duration(seconds: 10),
        sendTimeout: const Duration(seconds: 8),
      ),
    );
    try {
      final connection = AppConfig.commerceConnection;
      final engine = LiveAppDesign(
        transport: DioLiveDesignTransport(dio, Uri.parse(liveDesignEndpoint)),
        cache: PreferencesLiveDesignCache(
          '$liveDesignEndpoint|${connection.platform.name}|${connection.storeOrigin}|${AppConfig.appDesignBundle}',
        ),
        platform: connection.platform,
        origin: connection.storeOrigin,
        embeddedBundle: AppConfig.appDesignBundle,
        minimumRevision: const int.fromEnvironment(
          'APP_DESIGN_MIN_REVISION',
          defaultValue: 0,
        ),
      );
      ref.onDispose(() => dio.close(force: true));
      return engine;
    } catch (_) {
      dio.close(force: true);
      return null;
    }
  }

  void configure(bool active, bool safe) {
    if (active && _engine == null) {
      final engine = createEngine();
      if (engine == null) return;
      _engine = engine;
      engine.addListener(() {
        if (ref.mounted) state = engine.design;
      });
      ref.onDispose(() {
        engine.dispose();
        _engine = null;
      });
    }
    _engine?.configure(active: active, safeToApply: safe);
  }
}

class LiveAppDesignHost extends ConsumerStatefulWidget {
  const LiveAppDesignHost({
    required this.child,
    required this.router,
    super.key,
  });
  final Widget child;
  final GoRouter router;
  @override
  ConsumerState<LiveAppDesignHost> createState() => _LiveAppDesignHostState();
}

class _LiveAppDesignHostState extends ConsumerState<LiveAppDesignHost>
    with WidgetsBindingObserver {
  bool _active = true;
  bool _firstFrameComplete = false;
  @override
  void initState() {
    super.initState();
    _active =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
    widget.router.routeInformationProvider.addListener(_schedule);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _firstFrameComplete = true;
      _schedule();
    });
  }

  void _schedule() {
    // Fold route and lifecycle events during startup into the first check.
    if (!_firstFrameComplete) return;
    scheduleMicrotask(() {
      if (!mounted) return;
      ref
          .read(liveAppDesignProvider.notifier)
          .configure(
            _active,
            widget.router.routeInformationProvider.value.uri.path == '/',
          );
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) return;
    _active = state == AppLifecycleState.resumed;
    _schedule();
  }

  @override
  void didUpdateWidget(covariant LiveAppDesignHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.router != widget.router) {
      oldWidget.router.routeInformationProvider.removeListener(_schedule);
      widget.router.routeInformationProvider.addListener(_schedule);
      _schedule();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.router.routeInformationProvider.removeListener(_schedule);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
