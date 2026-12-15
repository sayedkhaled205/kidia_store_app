import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/features/catalog/data/models/catalog_product_model.dart';
import 'package:mobishop_store_app/features/product/presentation/size_chart_updates.dart';

void main() {
  test('an empty chart opts in only when the store provides it', () {
    final plain = CatalogProductModel.fromJson({'id': 12});
    final managed = CatalogProductModel.fromJson({
      'id': 12,
      'extensions': {'kidia_size_chart': []},
    });
    expect(plain.hasSizeGuideService, isFalse);
    expect(managed.hasSizeGuideService, isTrue);
    expect(managed.sizeChart, isNull);
  });

  test('ordinary reads, edits, clearing and backgrounding', () async {
    int reads = 0, changes = 0;
    bool active = true;
    var value = '';
    final watcher = ChartRevisionWatcher(
      active: () => active,
      read: () async {
        reads++;
        return value;
      },
      onChange: () async {
        changes++;
      },
    );
    addTearDown(watcher.dispose);
    await watcher.check();
    await watcher.check();
    expect(changes, 0);
    active = false;
    value = 'a';
    await watcher.check();
    expect(reads, 2);
    active = true;
    await watcher.check();
    await watcher.check();
    expect(changes, 1);
    value = 'b';
    await watcher.check();
    value = '';
    await watcher.check();
    expect(changes, 3);
    watcher.dispose();
    await watcher.check();
    expect(reads, 6);
  });

  test('disposed and overlapping reads cannot publish a late hint', () async {
    final pending = Completer<String>();
    int reads = 0, changes = 0;
    final watcher = ChartRevisionWatcher(
      active: () => true,
      read: () async {
        reads++;
        if (reads == 1) return 'a';
        return pending.future;
      },
      onChange: () async {
        changes++;
      },
    );
    await watcher.check();
    final late = watcher.check();
    await watcher.check();
    watcher.dispose();
    pending.complete('b');
    await late;
    expect(reads, 2);
    expect(changes, 0);
  });
}
