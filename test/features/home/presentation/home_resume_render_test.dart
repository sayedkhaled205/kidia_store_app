import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/core/app_design/application_identity_provider58.dart';
import 'package:mobishop_store_app/core/network/store_api_exception.dart';
import 'package:mobishop_store_app/features/cart/presentation/providers/cart_state_providers.dart';
import 'package:mobishop_store_app/features/catalog/domain/repositories/catalog_repository.dart';
import 'package:mobishop_store_app/features/home/data/home_read_session.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_block.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_layout.dart';
import 'package:mobishop_store_app/features/home/presentation/pages/home_page.dart';
import 'package:mobishop_store_app/features/home/presentation/providers/home_providers.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/providers/cms_page_layout_providers.dart';

void main() {
  testWidgets('Home keeps verified content on a temporary refresh failure', (
    tester,
  ) async {
    final layout = HomeLayout(
      version: 1,
      page: 'home',
      locale: 'en',
      updatedAt: DateTime(2026),
      blocks: const [
        PromoStripBlock(
          id: 'saved-banner',
          enabled: true,
          text: 'Loaded storefront',
          backgroundColor: '#FFFFFF',
          textColor: '#111111',
          action: HomeAction(type: 'cart', value: ''),
        ),
      ],
    );
    var read = Future.value(layout);
    final session = HomeReadSession();
    final container = ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        applicationIdentity58Provider.overrideWithValue(null),
        cartBadgeCountProvider.overrideWithValue(0),
        cmsPageLayoutProvider.overrideWith(
          (ref, page) async => CmsPageLayout.fallback(page),
        ),
        homeLayoutProvider.overrideWith(
          (ref, locale) => session.load(locale, () => read, pause: () async {}),
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          locale: Locale('en'),
          supportedLocales: [Locale('en')],
          home: HomePage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final visible = find.text('Loaded storefront');
    final retry = find.text('إعادة المحاولة');
    final progress = find.byType(CircularProgressIndicator);
    expect(visible, findsOneWidget);

    Future<void> refresh(Future<HomeLayout> result) async {
      read = result;
      container.invalidate(homeLayoutProvider('en'));
      await tester.pump();
      await tester.pump();
    }

    final pending = Completer<HomeLayout>();
    await refresh(pending.future);
    expect(visible, findsOneWidget);
    expect(progress, findsNothing);
    pending.completeError(
      const CatalogRepositoryException(
        kind: StoreApiFailureKind.connection,
        message: 'temporary disconnect',
      ),
    );
    await tester.pumpAndSettle();
    expect(visible, findsOneWidget);
    expect(retry, findsNothing);

    final invalid = Completer<HomeLayout>();
    await refresh(invalid.future);
    invalid.completeError(const FormatException('invalid store response'));
    await tester.pumpAndSettle();
    expect(visible, findsNothing);
    expect(retry, findsOneWidget);

    final recover = Completer<HomeLayout>();
    read = recover.future;
    await tester.tap(retry);
    await tester.pump();
    await tester.pump();
    expect(retry, findsNothing);
    expect(progress, findsOneWidget);
    recover.complete(layout);
    await tester.pumpAndSettle();
    expect(visible, findsOneWidget);
    expect(progress, findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
