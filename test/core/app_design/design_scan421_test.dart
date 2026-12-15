import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/core/app_design/app_design_bundle58.dart';
import 'package:mobishop_store_app/core/commerce/commerce_connection.dart';

import 'app_design_fixture58.dart';

AppDesignBundle58 _decode(String encoded) => AppDesignBundle58.fromEncoded(
  encoded,
  platform: CommercePlatform.odoo,
  storeOrigin: Uri.parse(appDesignOrigin58),
);

Map<String, dynamic> _settings(Map<String, dynamic> fixture) =>
    appDesignMap58(fixture['pages']['home']['settings']);

void main() {
  test('a repeated string still passes through each key-specific check', () {
    for (final entry in {
      'image_URL': 'relative.jpg',
      'image_uri': 'plain text',
      'extra_JSON': '{"customer_id":1}',
      'layout_json': '{',
    }.entries) {
      final fixture = appDesignFixture58();
      _settings(fixture)
        ..['description'] = entry.value
        ..[entry.key] = entry.value;
      expect(
        () => _decode(appDesignRawEncoded58(fixture)),
        throwsFormatException,
        reason: entry.key,
      );
    }
  });

  test('repeated serialized settings are checked at their actual depth', () {
    const content = '{"rows":[{"label":"ok"}]}';
    final fixture = appDesignFixture58();
    final settings = _settings(fixture)..['rows_json'] = content;
    Object nested = {'rows_json': content};
    for (var i = 0; i < 26; i++) {
      nested = [nested];
    }
    settings['nested'] = nested;
    expect(
      () => _decode(appDesignRawEncoded58(fixture)),
      throwsFormatException,
    );
  });

  test('malformed UTF-8 is rejected even inside public copy', () {
    final bytes = utf8.encode(jsonEncode(appDesignFixture58())).toList();
    final index = utf8.decode(bytes).indexOf('Saved heading');
    expect(index, greaterThanOrEqualTo(0));
    bytes[index] = 0xff;
    expect(() => _decode(base64Encode(bytes)), throwsFormatException);
  });

  test('the decoder owns only its own frozen tree, including nested lists', () {
    final fixture = appDesignFixture58();
    final rows = <Map<String, dynamic>>[
      {'label': '\u0643\u064a\u062f\u064a\u0627'},
    ];
    _settings(fixture)['rows'] = rows;
    final encoded = encodeSavedAppDesign58(
      platform: CommercePlatform.odoo,
      storeOrigin: Uri.parse(appDesignOrigin58),
      identity: appDesignMap58(fixture['identity']),
      splash: appDesignMap58(fixture['splash']),
      home: appDesignMap58(fixture['home']),
      pages: appDesignMap58(fixture['pages']),
    );
    final saved = _decode(encoded);
    final frozen = saved.pageLayout('home').settings['rows'] as List;
    expect(frozen, equals(rows));
    expect(() => frozen.clear(), throwsUnsupportedError);
    expect(() => frozen.first['label'] = 'edit', throwsUnsupportedError);
    expect(() => saved.identity.clear(), throwsUnsupportedError);
    expect(_settings(fixture)['rows'], same(rows));
    rows.first['label'] = 'edit';
    rows.clear();
    final exported = saved.toJson();
    _settings(exported)['rows'].clear();
    expect(frozen.single['label'], '\u0643\u064a\u062f\u064a\u0627');
  });
}
