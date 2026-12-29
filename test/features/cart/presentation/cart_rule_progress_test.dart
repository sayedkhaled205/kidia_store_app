import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/features/cart/data/models/cart_model.dart';
import 'package:mobishop_store_app/features/cart/domain/entities/cart.dart';
import 'package:mobishop_store_app/features/cart/domain/repositories/cart_repository.dart';
import 'package:mobishop_store_app/features/cart/presentation/cart_screen.dart';
import 'package:mobishop_store_app/features/cart/presentation/providers/cart_providers.dart';
import 'package:mobishop_store_app/features/cart/presentation/providers/cart_state_providers.dart';
import 'package:mobishop_store_app/features/cart/presentation/widgets/cart_rule_progress.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/providers/compact_family_provider.dart';

import '../data/cart_test_fixture.dart';

const row = <String, dynamic>{
  'id': 1,
  'metric': 'qty',
  'current': 1,
  'goal': 3,
  'remaining': 2,
  'percent': 33,
  'earned': false,
  'color': '#2056a0',
  'reward': '15%',
  'currency': 'KWD',
};

final amount = <String, dynamic>{
  ...row,
  'id': 2,
  'metric': 'amount',
  'current': 1750,
  'goal': 3000.275,
  'remaining': 1250.275,
  'percent': 58,
  'reward': '20 KWD off per item',
};

Cart _cart(Object? rows, {bool empty = false}) {
  final json = cartJsonFixture(itemsCount: empty ? 0 : 1);
  json['extensions'] = {
    'woomobile': {'rule_progress': rows},
  };
  if (empty) {
    json['items'] = [];
  } else {
    json['items'][0]['images'] = [];
  }
  return CartModel.fromJson(json).toEntity();
}

class _Repo implements CartRepository {
  _Repo(this.current);
  Cart current;
  @override
  Future<Cart> getCart() async => current;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Future<void> _pump(WidgetTester tester, _Repo repo, {bool ar = false}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        cartRepositoryProvider.overrideWithValue(repo),
        compactFamilyProvider.overrideWithValue(false),
      ],
      child: MaterialApp(
        locale: Locale(ar ? 'ar' : 'en'),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: const CartScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('invalid and duplicate progress cannot affect the cart', () {
    for (final bad in [null, 1, {}, 'invalid']) {
      expect(_cart(bad).ruleProgress, isEmpty);
    }
    final cart = _cart([
      null,
      23,
      {},
      {...row, 'current': double.nan},
      {...row, 'goal': 0},
      {...row, 'remaining': 1.2},
      {...row, 'earned': true},
      {...row, 'percent': 101},
      {...row, 'metric': 'other'},
      {...row, 'color': 'bad'},
      row,
    ]);
    expect(cart.ruleProgress.single.color, isNull);
    expect(cart.totals.priceMinor, '8256');
    expect(cart.offers, isEmpty);
  });

  testWidgets(
    'brand progress follows live theme changes while valid custom colors stay fixed',
    (tester) async {
      final cart = _cart([
        {...row, 'use_brand': true},
        {...row, 'id': 2, 'use_brand': false},
        {...row, 'id': 3},
        {...row, 'id': 4, 'color': 'oops', 'use_brand': false},
        {...row, 'id': 5}..remove('color'),
      ]);
      for (final brand in [const Color(0xff511279), const Color(0xff125607)]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(colorScheme: ColorScheme.light(primary: brand)),
            home: Scaffold(
              body: SingleChildScrollView(
                child: Column(
                  children: [
                    for (final progress in cart.ruleProgress)
                      CartRuleProgress(
                        progress: progress,
                        currency: cart.totals.currency,
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        const custom = Color(0xff2056a0);
        final bars = tester.widgetList<LinearProgressIndicator>(
          find.byType(LinearProgressIndicator),
        );
        expect(bars.map((bar) => bar.color), [
          brand,
          custom,
          custom,
          brand,
          brand,
        ]);
      }
    },
  );

  testWidgets(
    'updates independently of templates and waits for confirmed discount',
    (tester) async {
      final repo = _Repo(_cart([row]));
      await _pump(tester, repo);
      expect(find.text('15% off'), findsOneWidget);
      expect(find.text('33%'), findsOneWidget);
      expect(find.text('Add 2 more items'), findsOneWidget);
      final bar = tester.widget<LinearProgressIndicator>(
        find.byType(LinearProgressIndicator),
      );
      expect(bar.value, 1 / 3);
      expect(bar.minHeight, 7);
      expect(find.byIcon(Icons.card_giftcard_outlined), findsOneWidget);
      expect(bar.color, const Color(0xff2056a0));
      final container = ProviderScope.containerOf(
        tester.element(find.byType(CartScreen)),
        listen: false,
      );
      Future<void> update(List<Object> next) async {
        repo.current = _cart(next);
        await container.read(cartControllerProvider.notifier).refreshCart();
        await tester.pumpAndSettle();
      }

      final reached = {...row, 'current': 3, 'remaining': 0, 'percent': 100};
      await update([reached]);
      expect(
        find.text('Target reached · discount not yet applied'),
        findsOneWidget,
      );
      expect(find.text('Discount applied'), findsNothing);
      await update([
        {...reached, 'earned': true},
      ]);
      expect(find.text('Discount applied'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
      await update([
        {...row, 'current': 2, 'remaining': 1, 'percent': 67},
      ]);
      expect(find.text('Add 1 more item'), findsOneWidget);
      expect(find.text('Discount applied'), findsNothing);
      await update([]);
      expect(find.byType(CartRuleProgress), findsNothing);
    },
  );

  testWidgets(
    'Arabic narrow cart renders quantity and major units with correct currency precision',
    (tester) async {
      tester.view.physicalSize = const Size(340, 870);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await _pump(tester, _Repo(_cart([row, amount])), ar: true);
      expect(find.text('فاضل قطعتين'), findsOneWidget);
      expect(find.text('خصم \u206615%\u2069'), findsOneWidget);
      expect(find.text('خصم \u206620 KWD\u2069 لكل قطعة'), findsOneWidget);
      expect(find.textContaining('1,250.275 د.ك'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNWidgets(2));
      expect(
        Directionality.of(
          tester.element(find.byType(LinearProgressIndicator).first),
        ),
        TextDirection.rtl,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'segments reflect quantity goals and motion respects accessibility',
    (tester) async {
      final cart = _cart([row]);
      Future<void> show(
        Map<String, dynamic> data, {
        bool reduced = false,
      }) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(),
            home: MediaQuery(
              data: MediaQueryData(
                disableAnimations: reduced,
                textScaler: TextScaler.linear(2.2),
              ),
              child: Scaffold(
                body: SingleChildScrollView(
                  child: SizedBox(
                    width: 255,
                    child: CartRuleProgress(
                      progress: _cart([data]).ruleProgress.single,
                      currency: cart.totals.currency,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      }

      double value() => tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value!;
      int pieces() {
        final clip = tester.widget<ClipPath>(
          find
              .descendant(
                of: find.byType(CartRuleProgress),
                matching: find.byType(ClipPath),
              )
              .first,
        );
        return clip.clipper!
            .getClip(const Size(300, 7))
            .computeMetrics()
            .length;
      }

      await show(row);
      expect(pieces(), 3);
      await show({...row, 'current': 2, 'remaining': 1, 'percent': 66});
      await tester.pump(const Duration(milliseconds: 80));
      expect(value(), greaterThan(1 / 3));
      expect(value(), lessThan(2 / 3));
      await tester.pumpAndSettle();
      expect(value(), 2 / 3);
      await show(row, reduced: true);
      await tester.pump();
      expect(value(), 1 / 3);
      for (final count in [2, 10, 11]) {
        await show({
          ...row,
          'goal': count,
          'remaining': count - 1,
          'percent': 100 ~/ count,
        }, reduced: true);
        expect(pieces(), count <= 10 ? count : 1);
      }
      await show(amount, reduced: true);
      expect(pieces(), 1);
      expect(tester.takeException(), isNull);
    },
  );
  for (final ar in [false, true]) {
    testWidgets('free item reward labels use the cart language (Arabic: $ar)', (
      tester,
    ) async {
      await _pump(
        tester,
        _Repo(
          _cart([
            {...row, 'reward': 'Cheapest item free'},
            {...row, 'id': 2, 'reward': '1 free'},
          ]),
        ),
        ar: ar,
      );
      expect(
        find.text(ar ? 'أرخص قطعة مجانًا' : 'Cheapest item free'),
        findsOneWidget,
      );
      expect(find.text(ar ? 'قطعة مجانًا' : '1 free'), findsOneWidget);
    });
  }
  testWidgets('no hint with currency mismatch', (tester) async {
    await _pump(
      tester,
      _Repo(
        _cart([
          {...amount, 'currency': 'EGP'},
        ]),
      ),
    );
    expect(find.text('20 KWD off per item'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('empty cart hides stale progress', (tester) async {
    await _pump(tester, _Repo(_cart([row], empty: true)));
    expect(find.byType(CartRuleProgress), findsNothing);
  });
}
