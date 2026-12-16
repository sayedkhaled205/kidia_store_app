import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mobishop_store_app/app/app.dart';
import 'package:mobishop_store_app/app/main_shell.dart';
import 'package:mobishop_store_app/core/app_design/application_identity_provider58.dart';
import 'package:mobishop_store_app/core/localization/app_locale_provider.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/providers/cms_page_layout_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _tabs = ['home', 'categories', 'sale', 'wishlist', 'account'];

Finder _tab(String id) => find.byKey(Key('cms-bottom-nav-$id'));

Rect _caption(WidgetTester tester, String id) => tester.getRect(
  find.descendant(
    of: find.byKey(Key('cms-bottom-nav-label-box-$id')),
    matching: find.byType(Text),
  ),
);

Future<void> _start(
  WidgetTester tester, {
  String language = 'ar',
  List<int> widths = const [20, 20, 20, 20, 20],
  String account = 'Account',
  double fontSize = 11,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(433, 840);
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: '/home',
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => MainShell(navigationShell: shell),
        branches: [
          for (final path in [
            'home',
            'categories',
            'wishlist',
            'account',
            'discounts',
          ])
            StatefulShellBranch(
              routes: [
                GoRoute(path: '/$path', builder: (_, _) => const SizedBox()),
              ],
            ),
        ],
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        applicationIdentity58Provider.overrideWithValue(null),
        appLocaleProvider.overrideWithValue(Locale(language)),
        cmsPageLayoutProvider.overrideWith((ref, page) async {
          final base = CmsPageLayout.fallback(page);
          return CmsPageLayout(
            page: page,
            header: base.header,
            elements: base.elements,
            settings: const {'font_family': 'noto_sans_arabic'},
            footer: CmsPageComponent(
              id: 'footer',
              type: 'app_footer',
              enabled: true,
              settings: {
                'show_labels': true,
                'label_size': fontSize,
                'side_spacing_percent': 0,
                'account_label': account,
                'layout_json': {
                  'rows': [
                    {
                      'columns': [
                        for (final (i, id) in _tabs.indexed)
                          {
                            'width': widths[i],
                            'items': [id],
                          },
                      ],
                    },
                  ],
                },
              },
            ),
          );
        }),
      ],
      child: MobiShopApp(router: router),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final loader = FontLoader('Noto Sans Arabic')
      ..addFont(rootBundle.load('assets/fonts/NotoSansArabic-Variable.ttf'));
    await loader.load();
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('Arabic gaps balance while icons and tab centers stay fixed', (
    tester,
  ) async {
    await _start(tester);
    for (final selected in _tabs) {
      if (selected != 'home') {
        await tester.tap(_tab(selected));
        await tester.pumpAndSettle();
      }
      final labels = <Rect>[];
      final row = tester.getRect(find.byKey(const Key('cms-footer-row-0')));
      for (final (i, id) in _tabs.reversed.indexed) {
        final tab = tester.getRect(_tab(id));
        final icon = tester.getCenter(
          find.byKey(Key('cms-bottom-nav-icon-box-$id')),
        );
        expect(tab.width, closeTo(row.width / 5, .001));
        expect(icon.dx, closeTo(row.left + (i + .5) * row.width / 5, .001));
        expect(icon.dx, closeTo(tab.center.dx, .001));
        final label = _caption(tester, id);
        expect(label.left, greaterThanOrEqualTo(tab.left));
        expect(label.right, lessThanOrEqualTo(tab.right));
        expect(
          (label.center.dx - icon.dx).abs(),
          lessThanOrEqualTo(tab.width * .1),
        );
        labels.add(label);
      }
      final gap = labels[1].left - labels.first.right;
      expect(gap, greaterThan(0));
      for (var i = 2; i < labels.length; i++) {
        expect(
          labels[i].left - labels[i - 1].right,
          closeTo(gap, .1),
          reason: selected,
        );
      }
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final variant in [
    'English',
    'custom widths',
    'custom label',
    'large text',
  ]) {
    testWidgets('$variant retains centered footer captions', (tester) async {
      await _start(
        tester,
        language: variant == 'English' ? 'en' : 'ar',
        widths: variant == 'custom widths'
            ? [17, 21, 24, 21, 17]
            : [20, 20, 20, 20, 20],
        account: variant == 'custom label' ? 'ملفي' : 'Account',
        fontSize: variant == 'large text' ? 20 : 11,
      );
      for (final id in _tabs) {
        final tab = tester.getRect(_tab(id));
        expect(_caption(tester, id).center.dx, closeTo(tab.center.dx, .001));
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
