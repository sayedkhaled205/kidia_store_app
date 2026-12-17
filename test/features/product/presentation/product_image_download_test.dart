import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:file/file.dart';
import 'package:file/memory.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_image.dart';
import 'package:mobishop_store_app/features/product/presentation/product_image_download.dart';
import 'package:mobishop_store_app/features/product/presentation/product_image_gallery.dart';

class _Files extends Fake implements BaseCacheManager {
  final calls = <String>[];
  final file = MemoryFileSystem().file('/photo.jpg')
    ..writeAsBytesSync([1, 2, 3]);
  @override
  Future<File> getSingleFile(
    String url, {
    String? key,
    Map<String, String>? headers,
  }) async {
    calls.add(url);
    return file;
  }

  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool? withProgress = false,
  }) => const Stream.empty();
}

void main() {
  const channel = MethodChannel('app.woomobile/product_photos');
  const button = Key('product-gallery-download');
  final images = [
    for (final i in [1, 2])
      CatalogImage(
        source: Uri.https('example.test', '/full-$i.jpg'),
        thumbnail: Uri.https('example.test', '/small-$i.jpg'),
      ),
  ];
  late _Files files;
  // Reading the plugin default for the first time opens platform storage.
  setUpAll(() => CachedNetworkImageProvider.defaultCacheManager = _Files());
  setUp(() {
    final original = CachedNetworkImageProvider.defaultCacheManager;
    files = _Files();
    CachedNetworkImageProvider.defaultCacheManager = files;
    addTearDown(() {
      CachedNetworkImageProvider.defaultCacheManager = original;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });
  });
  testWidgets(
    'saves the selected original once, acknowledges native success and keeps viewer open',
    (tester) async {
      final completion = Completer<bool>();
      final saves = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) {
        saves.add(call);
        return completion.future;
      });
      await tester.pumpWidget(
        MaterialApp(
          home: ProductImageGallery(
            images: images,
            productName: 'Shoes',
            initialIndex: 1,
          ),
        ),
      );
      await tester.tap(find.byKey(button));
      await tester.pump();
      expect(tester.widget<IconButton>(find.byKey(button)).onPressed, isNull);
      expect(files.calls, [images[1].source.toString()]);
      expect(saves.single.method, 'save');
      expect(saves.single.arguments, orderedEquals([1, 2, 3]));
      expect(find.text('Image saved'), findsNothing);
      completion.complete(true);
      await tester.pump();
      await tester.pump();
      expect(find.text('Image saved'), findsOneWidget);
      expect(find.text('2 / 2'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('Image saved'), findsNothing);
    },
  );
  testWidgets('invalid URLs are rejected and cancellation is silent', (
    tester,
  ) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (call) async => false,
    );
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: Text('Photo'))),
    );
    final context = tester.element(find.text('Photo'));
    await downloadProductImage(context, Uri.parse('file:///private/photo.jpg'));
    await tester.pump();
    expect(find.textContaining('Could not save'), findsOneWidget);
    expect(files.calls, isEmpty);
    await tester.pump(const Duration(seconds: 3));
    await downloadProductImage(
      tester.element(find.text('Photo')),
      images.first.source,
    );
    await tester.pump();
    expect(files.calls, hasLength(1));
    expect(find.text('Image saved'), findsNothing);
    expect(find.textContaining('Could not save'), findsNothing);
  });
  testWidgets('no download action for an empty gallery', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: ProductImageGallery(images: [], productName: 'Empty'),
      ),
    );
    expect(find.byKey(button), findsNothing);
  });
}
