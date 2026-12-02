import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config/app_config.dart';
import '../push/push_bootstrap_config.dart';
import 'telemetry_policy.dart';

class TelemetryRuntime {
  const TelemetryRuntime({
    this.available = const TelemetryChoices(),
    this.firebase,
    this.metaAppId = '',
  });
  final TelemetryChoices available;
  final FirebaseClientOptions? firebase;
  final String metaAppId;
  factory TelemetryRuntime.parse(
    Map<String, dynamic> json,
    String storeOrigin,
    String platform,
  ) {
    if (json['schema_version'] != 1 ||
        json['store_origin'] != storeOrigin ||
        json['platform'] != platform ||
        json['enabled'] is! Map<String, dynamic>) {
      return const TelemetryRuntime();
    }
    final rawFirebase = json['firebase'];
    final firebase = rawFirebase is Map<String, dynamic>
        ? FirebaseClientOptions.fromJson(rawFirebase)
        : null;
    final requested = TelemetryChoices.fromJson(json['enabled']);
    final hasFirebase = firebase?.supportsPlatform(platform) == true;
    final meta = json['meta_app_id'];
    final metaAppId =
        meta is String && RegExp(r'^[1-9][0-9]{0,63}$').hasMatch(meta)
        ? meta
        : '';
    return TelemetryRuntime(
      firebase: hasFirebase ? firebase : null,
      metaAppId: metaAppId,
      available: TelemetryChoices(
        analytics: requested.analytics && hasFirebase,
        crashes: requested.crashes && hasFirebase,
        performance: requested.performance && hasFirebase,
        advertising:
            requested.advertising &&
            metaAppId.isNotEmpty &&
            json['meta_manual_events_only'] == true,
      ),
    );
  }
}

Uri? telemetryEndpoint(String updateUrl) {
  final source = Uri.tryParse(updateUrl);
  if (source == null ||
      source.scheme != 'https' ||
      source.host != 'api.woomobile.app' ||
      source.hasPort ||
      source.userInfo.isNotEmpty ||
      source.hasQuery ||
      source.hasFragment ||
      !RegExp(r'^/v1/app-design/[a-f0-9-]{36}$').hasMatch(source.path)) {
    return null;
  }
  return source.replace(
    path: source.path.replaceFirst('/app-design/', '/app-integrations/'),
  );
}

final telemetryRuntimeProvider = FutureProvider<TelemetryRuntime>((ref) async {
  if (kIsWeb ||
      AppConfig.isCmsPreview ||
      AppConfig.useMockHomeLayout ||
      !AppConfig.hasConfiguredStore) {
    return const TelemetryRuntime();
  }
  final endpoint = telemetryEndpoint(
    const String.fromEnvironment('APP_DESIGN_UPDATE_URL'),
  );
  final platform = defaultTargetPlatform == TargetPlatform.iOS
      ? 'ios'
      : 'android';
  if (endpoint == null ||
      ![
        TargetPlatform.iOS,
        TargetPlatform.android,
      ].contains(defaultTargetPlatform)) {
    return const TelemetryRuntime();
  }
  final dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 5),
      receiveTimeout: const Duration(seconds: 5),
      followRedirects: false,
    ),
  );
  ref.onDispose(() => dio.close(force: true));
  try {
    final response = await dio.get<Object>(
      endpoint.toString(),
      queryParameters: {'platform': platform},
    );
    final json = response.data;
    if (json is! Map<String, dynamic>) return const TelemetryRuntime();
    return TelemetryRuntime.parse(
      json,
      AppConfig.apiBaseUrl.replaceFirst(RegExp(r'/+$'), ''),
      platform,
    );
  } catch (_) {
    return const TelemetryRuntime();
  }
});
