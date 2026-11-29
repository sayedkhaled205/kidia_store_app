import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/core/app_design/app_design_bundle58.dart';
import 'package:mobishop_store_app/core/app_design/app_design_hydration58.dart';
import 'package:mobishop_store_app/core/commerce/commerce_connection.dart';
import 'package:mobishop_store_app/features/catalog/domain/repositories/catalog_repository.dart';
import 'package:mobishop_store_app/features/home/data/models/home_block_model.dart';
import 'package:mobishop_store_app/features/home/data/models/home_layout_model.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_block.dart';

import 'app_design_fixture58.dart';

class _UnusedCatalog implements CatalogRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Headings must not fetch the catalog');
}

Map<String, dynamic> _home() => {
  'version': 4,
  'page': 'home',
  'locale': 'ar',
  'updated_at': '2026-11-28T00:00:00Z',
  'blocks': [
    {
      'id': 'heading',
      'type': 'section_header',
      'data': <String, dynamic>{
        'title': 'Original heading',
        'subtitle': 'Original subtitle',
        'title_ar': 'تسوق حسب القسم',
        'title_en': 'Shop by category',
        'subtitle_ar': 'اختار القسم',
        'subtitle_en': 'Choose a category',
      },
    },
  ],
};

Map<String, dynamic> _block(Map<String, dynamic> home) =>
    (home['blocks'] as List).single as Map<String, dynamic>;

Map<String, dynamic> _data(Map<String, dynamic> home) =>
    _block(home)['data'] as Map<String, dynamic>;

void main() {
  test('requested language changes headings without mutating saved data', () {
    final home = _home();
    final before = jsonEncode(home);
    final ar =
        HomeLayoutModel.fromJson(home).blocks.single as SectionHeaderBlock;
    final en =
        HomeLayoutModel.fromJson(home, locale: 'en').blocks.single
            as SectionHeaderBlock;
    expect(ar.title, 'تسوق حسب القسم');
    expect(ar.subtitle, 'اختار القسم');
    expect(en.title, 'Shop by category');
    expect(en.subtitle, 'Choose a category');
    expect(jsonEncode(home), before);
  });

  test('empty or missing translations retain existing scalar text', () {
    final home = _home();
    _data(home)['title_en'] = '   ';
    _data(home).remove('subtitle_en');
    final value =
        HomeLayoutModel.fromJson(home, locale: 'en').blocks.single
            as SectionHeaderBlock;
    expect(value.title, 'Original heading');
    expect(value.subtitle, 'Original subtitle');
    final defaultValue =
        HomeBlockModel.fromJson(_block(home)) as SectionHeaderBlock;
    expect(defaultValue.title, 'Original heading');
  });

  test('invalid inactive translation and invalid scalar remain rejected', () {
    final home = _home();
    _data(home)['title_ar'] = 4;
    expect(
      () => HomeBlockModel.fromJson(_block(home), locale: 'en'),
      throwsFormatException,
    );
    _data(home)['title_ar'] = 'عنوان';
    _data(home)['title'] = 4;
    expect(
      () => HomeBlockModel.fromJson(_block(home), locale: 'en'),
      throwsFormatException,
    );
  });

  test(
    'saved hydration progress and final layout use requested language',
    () async {
      final progressTitles = <String>[];
      final layout = await hydrateSavedHome58(
        _home(),
        _UnusedCatalog(),
        locale: 'en',
        onProgress: (value) => progressTitles.add(
          (value.blocks.single as SectionHeaderBlock).title,
        ),
      );
      expect(layout.locale, 'en');
      expect(
        (layout.blocks.single as SectionHeaderBlock).title,
        'Shop by category',
      );
      expect(progressTitles, isNotEmpty);
      expect(
        progressTitles.every((title) => title == 'Shop by category'),
        isTrue,
      );
    },
  );

  test('strict published bundle rejects malformed translations', () {
    final value = appDesignFixture58();
    final home = appDesignMap58(value['home']);
    final first = appDesignMap58((home['blocks'] as List).first);
    final data = appDesignMap58(first['data']);
    data['title_ar'] = ['invalid'];
    expect(
      () => AppDesignBundle58.fromEncoded(
        appDesignRawEncoded58(value),
        platform: CommercePlatform.odoo,
        storeOrigin: Uri.parse(appDesignOrigin58),
      ),
      throwsFormatException,
    );
  });
}
