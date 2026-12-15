import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/features/search/presentation/voice_search_dialog.dart';
import 'voice_layout337_test.dart' show UnavailableEngine;

void main() {
  testWidgets('voice route restores caller on outside tap, back and cancel', (
    tester,
  ) async {
    final engine = UnavailableEngine();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showVoiceCatalogSearch(context, engine: engine),
              child: const Text('Speak'),
            ),
          ),
        ),
      ),
    );
    for (final method in ['outside', 'back', 'cancel']) {
      await tester.tap(find.text('Speak'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('voice-search-query')), findsOneWidget);
      if (method == 'outside') {
        await tester.tapAt(const Offset(12, 12));
      } else if (method == 'back') {
        await tester.binding.handlePopRoute();
      } else {
        await tester.tap(find.byKey(const Key('voice-search-cancel')));
      }
      await tester.pumpAndSettle();
      expect(find.text('Speak'), findsOneWidget);
    }
  });
}
