import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter/foundation.dart';

void configureCatalogTransport(Dio dio) {
  if (defaultTargetPlatform != TargetPlatform.android) return;
  final adapter = dio.httpClientAdapter;
  if (adapter is IOHttpClientAdapter && adapter.createHttpClient == null) {
    // Keep an existing catalog socket available while the shopper types or
    // changes screens. No requests or response data are kept alive here.
    adapter.createHttpClient = () =>
        HttpClient()..idleTimeout = const Duration(seconds: 20);
  }
}
