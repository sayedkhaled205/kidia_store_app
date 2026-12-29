import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/core/commerce/store_offer.dart';
import 'package:mobishop_store_app/features/cart/data/models/cart_model.dart';
import 'package:mobishop_store_app/features/home/data/home_image_prefetch.dart';
import 'package:mobishop_store_app/shared/widgets/common/app_network_image.dart';
import 'package:mobishop_store_app/shared/widgets/common/store_offers.dart';

import '../../cart/data/cart_test_fixture.dart';

const _layer = {
  'text': 'GO',
  'text_ar': 'عرض',
  'x': 27,
  'y': 38,
  'size': 20,
  'color': '#fa12ae',
  'bold': true,
};

StoreOffer _offer(Map<String, Object?> display, {bool progress = false}) {
  return StoreOffer.fromExtensions({
    'woomobile': {
      'offers': [
        {
          'id': 'wc-1',
          'title': 'Member bonus',
          'title_ar': 'عرض الأعضاء',
          'description': 'Minimum 200 EGP',
          'description_ar': 'الحد الأدنى ٢٠٠ جنيه',
          'status': progress ? 'progress' : 'eligible',
          'kind': progress ? 'quantity' : 'none',
          'current': 1,
          'target': 2,
          'code': 'SAVE',
          'display': {
            'show_code': true,
            'show_apply': true,
            'show_popup': true,
            ...display,
          },
        },
      ],
    },
  }).single;
}

Future<void> _show(
  WidgetTester tester,
  StoreOffer offer, {
  bool ar = false,
  bool popup = false,
  double width = 360,
  ValueChanged<String>? onApply,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      locale: Locale(ar ? 'ar' : 'en'),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [Locale('en'), Locale('ar')],
      home: Scaffold(
        body: SingleChildScrollView(
          child: SizedBox(
            width: width,
            child: Builder(
              builder: (context) => popup
                  ? TextButton(
                      onPressed: () =>
                          showStoreOfferPopup(context, offers: [offer]),
                      child: const Text('Open'),
                    )
                  : StoreOffers(
                      offers: [offer],
                      cart: onApply == null
                          ? null
                          : CartModel.fromJson(cartJsonFixture()).toEntity(),
                      onApply: onApply,
                    ),
            ),
          ),
        ),
      ),
    ),
  );
  if (popup) await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

final _frame = find.byKey(const Key('offer-layer-frame'));

void main() {
  testWidgets('uploaded banner and square popup anchor to their own image', (
    tester,
  ) async {
    const banner = 'https://offers.example.test/banner.png';
    const popup = 'https://offers.example.test/popup.png';
    for (final url in [banner, popup]) {
      HomeArtwork.joinLiveCover(
        url,
        Future.value((
          url: url,
          bytes: base64Decode(
            'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
          ),
          validTill: DateTime.now().add(const Duration(hours: 1)),
        )),
      );
      expect(await HomeArtwork.pending(url), isTrue);
      addTearDown(() => HomeArtwork.forget(url));
    }
    final offer = _offer({
      'image_url': banner,
      'popup_image_url': popup,
      'layers': [_layer],
    });
    for (final popupMode in [false, true]) {
      await _show(tester, offer, popup: popupMode);
      final area = tester.getRect(_frame);
      final image = tester.widget<AppNetworkImage>(
        find.byType(AppNetworkImage),
      );
      expect(image.imageUrl, popupMode ? popup : banner);
      expect(area.height, closeTo(area.width * (popupMode ? 1 : .4), .1));
      expect(
        tester.getCenter(find.text('GO')).dx,
        closeTo(area.left + area.width * .27, .1),
      );
      expect(
        tester.getCenter(find.text('GO')).dy,
        closeTo(area.top + area.height * .38, .1),
      );
    }
  });
  test(
    'malformed display values cannot change eligibility or legacy defaults',
    () {
      final old = _offer({'layers': 'oops', 'position': 1, 'align': true});
      expect(old.showTitle && old.showDescription, isTrue);
      expect(old.position, 'bottom');
      expect(old.align, isNull);
      expect(old.layers, isEmpty);
      final parsed = _offer({
        'layers': List.filled(14, {
          'text': '🌟' * 81,
          'x': -100,
          'y': 999,
          'color': 'red',
          'size': 0,
          'bold': 1,
        }),
      });
      final layer = parsed.layers.first;
      expect(parsed.layers.length, 12);
      expect(layer.text.runes.length, 80);
      expect(
        [layer.x, layer.y, layer.size, layer.color, layer.bold],
        [0, 100, 10, 0xffffffff, false],
      );
      expect(parsed.status, 'eligible');
      expect(
        _offer({
          'layers': [
            null,
            23,
            {},
            {'text': 1},
          ],
        }).layers,
        isEmpty,
      );
    },
  );

  testWidgets(
    'product notice supports top alignment and physical coordinates in RTL',
    (tester) async {
      await _show(
        tester,
        _offer({
          'position': 'top',
          'align': 'end',
          'style': 'gift',
          'layers': [_layer],
        }),
        ar: true,
      );
      final title = find.text('عرض الأعضاء');
      final layer = find.text('عرض');
      final rect = tester.getRect(_frame);
      expect(rect.width, 360);
      expect(tester.getBottomLeft(title).dy, lessThan(rect.top));
      expect(tester.widget<Text>(title).textAlign, TextAlign.end);
      expect(
        tester.getCenter(layer).dx,
        closeTo(rect.left + rect.width * .27, .1),
      );
      expect(
        tester.getCenter(layer).dy,
        closeTo(rect.top + rect.height * .38, .1),
      );
      final style = tester.widget<Text>(layer).style!;
      expect(style.fontSize, 20);
      expect(style.fontWeight, FontWeight.w700);
      expect(style.color, const Color(0xfffa12ae));
      expect(find.text('Apply offer'), findsNothing);
    },
  );

  testWidgets(
    'launch dialog keeps generated terms and public code without a visible title',
    (tester) async {
      await _show(
        tester,
        _offer({
          'show_title': false,
          'show_description': false,
          'layers': [_layer],
        }),
        popup: true,
      );
      expect(find.byKey(const Key('launch-offer-popup')), findsOneWidget);
      expect(find.text('Member bonus'), findsNothing);
      expect(find.bySemanticsLabel('Member bonus'), findsOneWidget);
      expect(find.text('Minimum 200 EGP'), findsOneWidget);
      expect(find.text('GO'), findsOneWidget);
      expect(find.text('SAVE'), findsOneWidget);
      expect(find.text('Apply offer'), findsNothing);
    },
  );

  testWidgets(
    'cart keeps progress and explicit redemption outside the artwork',
    (tester) async {
      final calls = <String>[];
      const display = {
        'style': 'compact',
        'show_title': false,
        'show_description': false,
        'layers': [_layer],
      };
      await _show(tester, _offer(display, progress: true), onApply: calls.add);
      expect(find.text('Add 1 more item'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(find.text('Apply offer'), findsNothing);
      await _show(tester, _offer(display), onApply: calls.add);
      expect(calls, isEmpty);
      await tester.tap(find.text('Apply offer'));
      expect(calls, ['SAVE']);
    },
  );

  testWidgets('inline banners scale and clamp text across all six presets', (
    tester,
  ) async {
    for (final style in [
      'banner',
      'gift',
      'compact',
      'midnight',
      'card',
      'spotlight',
    ]) {
      await _show(
        tester,
        _offer({
          'style': style,
          'position': 'bottom',
          'align': 'center',
          'layers': [
            _layer,
            {'text': 'Edge', 'x': 100, 'y': 0, 'size': 32},
            {'text': 'X' * 80, 'x': 0, 'y': 100, 'size': 32},
          ],
        }),
        width: 270,
      );
      final area = tester.getRect(_frame);
      expect(area.width, 270);
      expect(
        tester.getTopLeft(find.text('Member bonus')).dy,
        greaterThan(area.bottom),
      );
      expect(
        tester.widget<Text>(find.text('Member bonus')).textAlign,
        TextAlign.center,
      );
      expect(tester.widget<Text>(find.text('GO')).style!.fontSize, 15);
      final edge = tester.getRect(find.text('Edge'));
      expect(edge.right, closeTo(area.right - 6, .1));
      expect(edge.top, closeTo(area.top + 6, .1));
      expect(tester.takeException(), isNull);
    }
  });
}
