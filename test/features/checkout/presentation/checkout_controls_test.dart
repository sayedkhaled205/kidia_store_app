import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/core/app_design/app_ui_controls.dart';
import 'package:mobishop_store_app/features/checkout/domain/entities/checkout_presentation.dart';
import 'package:mobishop_store_app/features/checkout/domain/entities/checkout_state.dart';
import 'package:mobishop_store_app/features/checkout/domain/entities/saved_checkout_address92.dart';
import 'package:mobishop_store_app/features/checkout/presentation/checkout_screen.dart';

import '../support/checkout_test_data.dart';

void main() {
  for (final (width, design) in [
    (390.0, CheckoutDesign.compact),
    (1024.0, CheckoutDesign.classic),
    (1024.0, CheckoutDesign.summaryFirst),
  ]) {
    testWidgets('checkout controls at $width, $design', (tester) async {
      tester.view.physicalSize = Size(width, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repository = FakeCheckoutRepository(
        state: CheckoutState(
          cart: checkoutCart(),
          savedAddresses: const [
            SavedCheckoutAddress92(
              id: 'home',
              label: 'Home',
              values: {'address_1': 'Test street'},
            ),
          ],
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: AppUiControlsScope(
            controls: AppUiControls.fromJson({
              'checkout_side_padding': 26,
              'checkout_heading_size': 24,
              'checkout_section_gap': 21,
              'checkout_field_padding': 15,
              'checkout_field_radius': 11,
              'checkout_address_width': 198,
              'checkout_address_height': 140,
              'checkout_address_radius': 13,
              'checkout_address_tint': .16,
              'checkout_button_height': 62,
              'checkout_button_radius': 21,
              'checkout_button_font_size': 18,
            }),
            child: CheckoutScreen(repository: repository, design: design),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final content = find.byKey(const Key('checkout-form-scroll'));
      final padding = tester
          .widget<SingleChildScrollView>(content)
          .padding!
          .resolve(TextDirection.ltr);
      expect(
        design == CheckoutDesign.summaryFirst ? padding.right : padding.left,
        26,
      );
      final heading = find.text('Order summary');
      expect(tester.widget<Text>(heading).style?.fontSize, 24);
      final column = tester.widget<Column>(
        find.ancestor(of: heading, matching: find.byType(Column)).first,
      );
      expect((column.children[1] as SizedBox).height, 21);
      final address = find.byKey(const Key('checkout-address-home'));
      expect(tester.getSize(address), const Size(198, 140));
      await tester.tap(address);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('checkout-address-selected-home')),
        findsOneWidget,
      );
      final card = tester.widget<OutlinedButton>(address).style!;
      final shape = card.shape!.resolve({}) as RoundedRectangleBorder;
      expect(shape.borderRadius, BorderRadius.circular(13));
      final theme = Theme.of(tester.element(address));
      expect(
        card.backgroundColor!.resolve({}),
        Color.alphaBlend(
          theme.colorScheme.primary.withValues(alpha: .16),
          theme.colorScheme.surface,
        ),
      );
      final fields = theme.inputDecorationTheme;
      expect(fields.contentPadding?.vertical, 30);
      expect(
        (fields.enabledBorder as OutlineInputBorder).borderRadius,
        BorderRadius.circular(11),
      );
      final submit = find.byKey(const Key('checkout-place-order'));
      final button = tester.widget<FilledButton>(submit).style!;
      expect(tester.getSize(submit).height, 62);
      expect(button.textStyle!.resolve({})?.fontSize, 18);
      expect(
        (button.shape!.resolve({}) as RoundedRectangleBorder).borderRadius,
        BorderRadius.circular(21),
      );
      expect(repository.submitCalls, 0);
      expect(tester.takeException(), isNull);
    });
  }
}
