import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// Captures the actual painted surface, independently of widget geometry.
Future<Uint8List> catalogGridPixels(
  WidgetTester tester,
  Finder boundary,
  String name,
) async {
  final render = tester.renderObject<RenderRepaintBoundary>(boundary);
  return (await tester.runAsync(() async {
    final image = await render.toImage(pixelRatio: 1);
    try {
      final output = Platform.environment['KIDIA_VISUAL_OUTPUT'];
      if (output != null && output.isNotEmpty) {
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        final file = File('$output/$name.png');
        file.parent.createSync(recursive: true);
        file.writeAsBytesSync(png!.buffer.asUint8List());
      }
      final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      return bytes!.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }))!;
}

void expectSameCatalogPixels(Uint8List before, Uint8List after) {
  expect(after.length, before.length);
  var different = 0;
  for (var i = 0; i < before.length; i++) {
    if (before[i] != after[i]) different++;
  }
  expect(different, 0, reason: 'The rendered Product Grid must match exactly.');
}
