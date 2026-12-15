import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobishop_store_app/core/config/app_config.dart';
import 'package:mobishop_store_app/core/live_updates/native_live_updates_host.dart';

/// Only observe an opted-in store while the product or its size chart is visible.
/// A static file is a hint. All changes are confirmed via the native store bus.
void watchChartChanges(WidgetRef ref, int id) {
  if (kIsWeb ||
      AppConfig.isCmsPreview ||
      !AppConfig.hasConfiguredStore ||
      !ref.exists(nativeStoreLiveUpdatesProvider)) {
    return;
  }
  ref.watch(_chartHints(id));
}

final _chartHints = Provider.autoDispose.family<bool, int>((ref, id) {
  final base = Uri.tryParse(AppConfig.apiBaseUrl);
  if (base == null ||
      base.scheme != 'https' ||
      base.host.isEmpty ||
      base.userInfo.isNotEmpty ||
      id <= 0) {
    return false;
  }
  final path = base.path.replaceFirst(RegExp(r'/+$'), '');
  final url = base.replace(
    path: '$path/wp-content/uploads/kidia-guide-revisions.json',
  );
  final dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 4),
      receiveTimeout: const Duration(seconds: 5),
      responseType: ResponseType.plain,
      followRedirects: false,
    ),
  );
  final watcher = ChartRevisionWatcher(
    read: () async {
      final tick = DateTime.now().millisecondsSinceEpoch ~/ 2000;
      final raw = (await dio.getUri<String>(
        url.replace(queryParameters: {'v': '$tick'}),
      )).data;
      if (raw == null || raw.length > 16000) throw const FormatException();
      final index = jsonDecode(raw);
      if (index is! Map) throw const FormatException();
      final value = index['$id'] ?? '';
      if (value is! String || value.length > 64) throw const FormatException();
      return value;
    },
    onChange: () => ref.read(nativeStoreLiveUpdatesProvider).reconcile(),
    active: () =>
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed,
  );
  ref.onDispose(() {
    watcher.dispose();
    dio.close(force: true);
  });
  unawaited(watcher.check());
  return true;
});

class ChartRevisionWatcher {
  ChartRevisionWatcher({
    required this.read,
    required this.onChange,
    required this.active,
  });

  final Future<String> Function() read;
  final Future<void> Function() onChange;
  final bool Function() active;
  Timer? _timer;
  bool _disposed = false;
  bool _busy = false;
  String? _revision;

  Future<void> check() async {
    if (_busy || _disposed) return;
    _timer?.cancel();
    _busy = true;
    var wait = const Duration(seconds: 3);
    try {
      if (!active()) return;
      final next = await read();
      if (_disposed || !active()) return;
      if (_revision != null && _revision != next) await onChange();
      _revision = next;
    } catch (_) {
      // Network loss or a custom uploads path leaves ordinary updates intact.
      wait = const Duration(seconds: 45);
    } finally {
      _busy = false;
      if (!_disposed) _timer = Timer(wait, check);
    }
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
  }
}
