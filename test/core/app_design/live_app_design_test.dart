import 'dart:async';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/core/app_design/live_app_design.dart';
import 'package:mobishop_store_app/core/commerce/commerce_connection.dart';
import 'app_design_fixture58.dart';

String release(int revision, {String color = '#4EA999', String? origin}) {
  final data = appDesignFixture58();
  (data['identity'] as Map)['primary_color'] = color;
  if (origin != null) data['store_origin'] = origin;
  final encoded = base64Encode(utf8.encode(jsonEncode(data)));
  return jsonEncode({
    'protocol': 1,
    'revision': revision,
    'bundle': encoded,
    'sha256': sha256.convert(utf8.encode(encoded)).toString(),
  });
}

String releaseEtag(String raw) {
  final release = jsonDecode(raw) as Map;
  return '"${release['revision']}-${release['sha256']}"';
}

class Cache implements LiveDesignCache {
  String? value;
  bool fail = false;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String next) async {
    if (fail) throw StateError('offline disk');
    value = next;
  }
}

class Transport implements LiveDesignTransport {
  String? next, etag;
  int calls = 0;
  bool fail = false;
  Completer<String?>? pending;
  @override
  Future<String?> fetch(String? tag) async {
    calls++;
    etag = tag;
    if (fail) throw StateError('offline');
    return pending == null ? next : pending!.future;
  }
}

Future<void> settle() => pumpEventQueue(times: 12);
void main() {
  late Cache cache;
  late Transport transport;
  late LiveAppDesign engine;
  setUp(() {
    cache = Cache();
    transport = Transport();
    engine = LiveAppDesign(
      transport: transport,
      cache: cache,
      platform: CommercePlatform.odoo,
      origin: Uri.parse(appDesignOrigin58),
      interval: const Duration(hours: 1),
    );
  });
  tearDown(() => engine.dispose());
  test(
    'confirming embedded design does not restart views but new Publish does',
    () async {
      engine.dispose();
      final raw = release(1);
      engine = LiveAppDesign(
        transport: transport,
        cache: cache,
        platform: CommercePlatform.odoo,
        origin: Uri.parse(appDesignOrigin58),
        embeddedBundle: (jsonDecode(raw) as Map)['bundle'] as String,
        interval: const Duration(hours: 1),
      );
      var notifications = 0;
      engine.addListener(() => notifications++);
      transport.next = raw;
      engine.configure(active: true, safeToApply: true);
      await settle();
      expect(engine.revision, 1);
      expect(transport.etag, isNull);
      expect(notifications, 0);
      expect(cache.value, isNotNull);
      transport.next = release(2, color: '#112233');
      await engine.refresh();
      expect(notifications, 1);
      expect(engine.design!.identity['primary_color'], '#112233');
      transport.next = release(3, color: '#112233');
      await engine.refresh();
      expect(engine.revision, 3);
      expect(notifications, 1);
    },
  );
  test(
    'publishes without rebuilding and keeps offline cache across restart',
    () async {
      transport.next = release(1);
      engine.configure(active: true, safeToApply: true);
      await settle();
      expect(engine.revision, 1);
      transport.next = release(2, color: '#112233');
      await engine.refresh();
      expect(engine.design!.identity['primary_color'], '#112233');
      final restarted = LiveAppDesign(
        transport: Transport()..fail = true,
        cache: cache,
        platform: CommercePlatform.odoo,
        origin: Uri.parse(appDesignOrigin58),
      );
      restarted.configure(active: true, safeToApply: true);
      await settle();
      expect(restarted.revision, 2);
      restarted.dispose();
    },
  );
  test(
    'draft or not-modified response never replaces current design',
    () async {
      cache.value = release(3);
      engine.configure(active: true, safeToApply: true);
      await settle();
      expect(engine.revision, 3);
      expect(transport.etag, startsWith('"3-'));
      transport.fail = true;
      await engine.refresh();
      expect(engine.revision, 3);
    },
  );
  test('checkout and login defer application until safe Home route', () async {
    transport.next = release(4);
    engine.configure(active: true, safeToApply: false);
    await settle();
    expect(engine.design, isNull);
    expect(cache.value, isNotNull);
    engine.configure(active: true, safeToApply: true);
    expect(engine.revision, 4);
  });
  test(
    'invalid, oversized and foreign-store data keep last good version',
    () async {
      transport.next = release(5);
      engine.configure(active: true, safeToApply: true);
      await settle();
      for (final bad in [
        'bad json',
        release(6, origin: 'https://foreign.invalid'),
        release(6).replaceFirst('"protocol":1', '"protocol":2'),
        'x' * (PublishedAppDesign.maxResponseBytes + 1),
      ]) {
        transport.next = bad;
        await engine.refresh();
        expect(engine.revision, 5);
      }
    },
  );
  test(
    'rollback uses a newer revision; stale CDN revisions are ignored',
    () async {
      transport.next = release(9, color: '#123456');
      engine.configure(active: true, safeToApply: true);
      await settle();
      transport.next = release(8);
      await engine.refresh();
      expect(engine.revision, 9);
      transport.next = release(10);
      await engine.refresh();
      expect(engine.revision, 10);
      expect(engine.design!.identity['primary_color'], '#4EA999');
    },
  );
  test(
    'background and disposal stop updates; concurrent refresh is coalesced',
    () async {
      transport.pending = Completer<String?>();
      engine.configure(active: true, safeToApply: true);
      await settle();
      await engine.refresh();
      expect(transport.calls, 1);
      engine.configure(active: false, safeToApply: true);
      transport.pending!.complete(release(11));
      await settle();
      expect(engine.design, isNull);
      await engine.refresh();
      expect(transport.calls, 1);
      engine.configure(active: true, safeToApply: true);
      await settle();
      expect(engine.revision, 11);
    },
  );
  test(
    'bad cache and failing disk do not prevent valid live updates',
    () async {
      cache.value = 'broken';
      cache.fail = true;
      transport.next = release(12);
      engine.configure(active: true, safeToApply: true);
      await settle();
      expect(engine.revision, 12);
    },
  );

  test(
    'first check revalidates the embedded release then prefers newer cache on restart',
    () async {
      final embedded = release(165);
      LiveAppDesign start() => LiveAppDesign(
        transport: transport,
        cache: cache,
        platform: CommercePlatform.odoo,
        origin: Uri.parse(appDesignOrigin58),
        embeddedBundle: (jsonDecode(embedded) as Map)['bundle'] as String,
        minimumRevision: 165,
        interval: const Duration(hours: 1),
      );

      engine.dispose();
      engine = start();
      var notifications = 0;
      engine.addListener(() => notifications++);
      engine.configure(active: true, safeToApply: true);
      await settle();
      expect(transport.etag, releaseEtag(embedded));
      expect(cache.value, isNull);
      expect(engine.design, isNull);
      expect(notifications, 0);

      engine.configure(active: true, safeToApply: false);
      final update = release(166, color: '#112233');
      transport.next = update;
      await engine.refresh();
      expect(transport.etag, releaseEtag(embedded));
      expect(jsonDecode(cache.value!), jsonDecode(update));
      expect(notifications, 0);
      expect(engine.design, isNull);
      engine.configure(active: true, safeToApply: true);
      expect(engine.revision, 166);
      expect(notifications, 1);

      engine.dispose();
      engine = start();
      transport.next = null;
      engine.configure(active: true, safeToApply: true);
      await settle();
      expect(transport.etag, releaseEtag(update));
      expect(engine.revision, 166);
      expect(engine.design!.identity['primary_color'], '#112233');
    },
  );

  test(
    'revision floor ignores cached119 offline and retains embedded fallback',
    () async {
      engine.dispose();
      final embedded = release(120);
      final legacy = release(119, color: '#112233');
      cache.value = legacy;
      transport.fail = true;
      engine = LiveAppDesign(
        transport: transport,
        cache: cache,
        platform: CommercePlatform.odoo,
        origin: Uri.parse(appDesignOrigin58),
        embeddedBundle: (jsonDecode(embedded) as Map)['bundle'] as String,
        minimumRevision: 120,
        interval: const Duration(hours: 1),
      );
      var notifications = 0;
      engine.addListener(() => notifications++);
      engine.configure(active: true, safeToApply: true);
      await settle();
      expect(engine.minimumRevision, 120);
      expect(engine.design, isNull);
      expect(engine.revision, isNull);
      expect(transport.etag, releaseEtag(embedded));
      expect(cache.value, legacy);
      expect(notifications, 0);
    },
  );

  test(
    'revision floor ignores network119 before assignment or cache write',
    () async {
      engine.dispose();
      engine = LiveAppDesign(
        transport: transport,
        cache: cache,
        platform: CommercePlatform.odoo,
        origin: Uri.parse(appDesignOrigin58),
        minimumRevision: 120,
        interval: const Duration(hours: 1),
      );
      var notifications = 0;
      engine.addListener(() => notifications++);
      transport.next = release(119);
      engine.configure(active: true, safeToApply: true);
      await settle();
      expect(engine.revision, isNull);
      expect(engine.design, isNull);
      expect(cache.value, isNull);
      expect(transport.etag, isNull);
      expect(notifications, 0);
      transport.next = release(120);
      await engine.refresh();
      expect(engine.revision, 120);
      expect((jsonDecode(cache.value!) as Map)['revision'], 120);
      expect(notifications, 1);
      final accepted = cache.value;
      transport.next = release(119, color: '#112233');
      await engine.refresh();
      expect(engine.revision, 120);
      expect(cache.value, accepted);
      expect(notifications, 1);
      transport.next = release(121, color: '#112233');
      await engine.refresh();
      expect(engine.revision, 121);
      expect(engine.design!.identity['primary_color'], '#112233');
      expect(notifications, 2);
    },
  );

  test('floor accepts120 cache but keeps unsafe routes deferred', () async {
    engine.dispose();
    cache.value = release(120);
    transport.fail = true;
    engine = LiveAppDesign(
      transport: transport,
      cache: cache,
      platform: CommercePlatform.odoo,
      origin: Uri.parse(appDesignOrigin58),
      minimumRevision: 120,
      interval: const Duration(hours: 1),
    );
    engine.configure(active: true, safeToApply: false);
    await settle();
    expect(engine.design, isNull);
    expect(transport.etag, startsWith('"120-'));
    engine.configure(active: true, safeToApply: true);
    expect(engine.revision, 120);
  });

  test('floor retains matching embedded no-notification semantics', () async {
    engine.dispose();
    final raw = release(120);
    engine = LiveAppDesign(
      transport: transport,
      cache: cache,
      platform: CommercePlatform.odoo,
      origin: Uri.parse(appDesignOrigin58),
      embeddedBundle: (jsonDecode(raw) as Map)['bundle'] as String,
      minimumRevision: 120,
      interval: const Duration(hours: 1),
    );
    var notifications = 0;
    engine.addListener(() => notifications++);
    transport.next = raw;
    engine.configure(active: true, safeToApply: true);
    await settle();
    expect(engine.revision, 120);
    expect(notifications, 0);
    expect(jsonDecode(cache.value!), jsonDecode(raw));
  });

  test('default revision floor preserves existing119 cache behavior', () async {
    cache.value = release(119);
    transport.fail = true;
    engine.configure(active: true, safeToApply: true);
    await settle();
    expect(engine.minimumRevision, 0);
    expect(engine.revision, 119);
  });

  test('floor does not bypass checksum or store validation', () async {
    engine.dispose();
    final bad = jsonDecode(release(120)) as Map;
    bad['sha256'] = '0' * 64;
    cache.value = jsonEncode(bad);
    engine = LiveAppDesign(
      transport: transport,
      cache: cache,
      platform: CommercePlatform.odoo,
      origin: Uri.parse(appDesignOrigin58),
      minimumRevision: 120,
      interval: const Duration(hours: 1),
    );
    transport.next = jsonEncode(bad);
    engine.configure(active: true, safeToApply: true);
    await settle();
    expect(engine.revision, isNull);
    transport.next = release(120, origin: 'https://foreign.invalid');
    await engine.refresh();
    expect(engine.revision, isNull);
    transport.next = release(121);
    await engine.refresh();
    expect(engine.revision, 121);
  });
}
