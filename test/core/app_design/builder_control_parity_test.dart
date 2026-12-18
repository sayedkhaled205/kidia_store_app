import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/core/app_design/app_design_bundle58.dart';
import 'package:mobishop_store_app/core/app_design/app_design_providers58.dart';
import 'package:mobishop_store_app/core/app_design/app_support_provider.dart';
import 'package:mobishop_store_app/core/app_design/app_ui_control_schema.dart';
import 'package:mobishop_store_app/core/app_design/app_ui_controls.dart';
import 'package:mobishop_store_app/core/app_design/app_ui_controls_provider.dart';
import 'package:mobishop_store_app/core/commerce/commerce_connection.dart';
import 'package:mobishop_store_app/core/config/app_config.dart';
import 'package:mobishop_store_app/core/theme/published_message_theme.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/providers/cms_page_layout_providers.dart';

import 'app_design_fixture58.dart';

// Exercise the same editable fields as page-controls-runtime.test.cjs. The
// legacy policy URL is supplied by the store and has no editor control.
Object _edit(String key, Map<String, dynamic> spec) => switch (spec['type']) {
  'boolean' => !(spec['default'] as bool),
  'number' => spec['min'] == spec['default'] ? spec['max'] : spec['min'],
  'color' => '#903DB7',
  'choice' => (spec['options'] as Map).keys.firstWhere(
    (value) => value != spec['default'],
  ),
  'text' => switch (key) {
    'support_contact_email' => 'customer@example.test',
    'support_whatsapp' => '+201000000000',
    _ => key.endsWith('_ar') ? 'اختبار $key' : 'Edit $key',
  },
  _ => throw StateError('Missing builder test value for $key'),
};

void main() {
  test('resetting editor fields restores inherited contacts and messages', () {
    // The editor supplies every default. LiveAppUiControls::normalize omits
    // them from the published design. Both must inherit the same appearance.
    final defaults = {
      for (final field in appUiControlSchema.entries)
        field.key: field.value['default'],
    };
    final controls = AppUiControls.fromJson(defaults);
    final theme = ThemeData();
    final container = ProviderContainer(
      overrides: [appUiControlsProvider.overrideWithValue(controls)],
    );
    addTearDown(container.dispose);
    final support = container.read(appSupportProvider);
    expect(support.whatsapp, AppConfig.supportWhatsApp);
    expect(support.email, AppConfig.supportEmail);
    expect(publishedMessageTheme(theme, controls), same(theme));
    expect(controls.values, isEmpty);
  });

  test(
    'all 112 editor values reach preview and installed app providers',
    () async {
      final values = <String, dynamic>{
        for (final entry in appUiControlSchema.entries)
          if (entry.key != 'privacy_policy_url')
            entry.key: _edit(entry.key, entry.value as Map<String, dynamic>),
      };
      expect(values, hasLength(112));
      for (final entry in values.entries) {
        expect(
          entry.value,
          isNot(appUiControlSchema[entry.key]['default']),
          reason: entry.key,
        );
      }
      final fixture = appDesignFixture58()..['platform'] = 'woocommerce';
      final home = appDesignMap58(fixture['pages']['home']);
      home['settings']['ui_controls_v1'] = values;
      final release = AppDesignBundle58.fromEncoded(
        appDesignRawEncoded58(fixture),
        platform: CommercePlatform.wooCommerce,
        storeOrigin: Uri.parse(appDesignOrigin58),
      );
      final preview = ProviderContainer(
        overrides: [
          portableAppDesign58Provider.overrideWithValue(null),
          cmsPreviewLayoutJsonProvider(
            'home',
          ).overrideWith((_) => Stream.value(home)),
        ],
      );
      final app = ProviderContainer(
        overrides: [portableAppDesign58Provider.overrideWithValue(release)],
      );
      addTearDown(preview.dispose);
      addTearDown(app.dispose);
      final bridge = cmsPreviewLayoutJsonProvider('home');
      preview.listen(bridge, (_, _) {});
      await preview.read(bridge.future);
      for (final container in [preview, app]) {
        await container.read(cmsPageLayoutProvider('home').future);
        expect(
          container.read(appUiControlsProvider).values,
          values,
          reason: container == preview ? 'preview' : 'installed app',
        );
      }
    },
  );
}
