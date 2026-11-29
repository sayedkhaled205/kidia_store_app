import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/core/localization/app_locale_provider.dart';

import 'package:mobishop_store_app/features/page_builder/presentation/cms_preview_locale_reporter.dart';

class _TestLocale extends Notifier<Locale> {
  @override
  Locale build() => const Locale('en');

  void change(String language) => state = Locale(language);
}

final _testLocale = NotifierProvider<_TestLocale, Locale>(_TestLocale.new);

void main() {
  testWidgets(
    'reports initial and changed actual locales, then stops on dispose',
    (tester) async {
      final container = ProviderContainer(
        overrides: [
          appLocaleProvider.overrideWith((ref) => ref.watch(_testLocale)),
        ],
      );
      final reports = <String>[];
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: CmsPreviewLocaleReporter(
            onLocale: reports.add,
            child: const SizedBox(),
          ),
        ),
      );
      expect(reports, ['en']);
      container.read(_testLocale.notifier).change('ar');
      await tester.pump();
      expect(reports, ['en', 'ar']);
      container.read(_testLocale.notifier).change('ar');
      await tester.pump();
      expect(reports, ['en', 'ar']);
      container.read(_testLocale.notifier).change('en');
      await tester.pump();
      expect(reports, ['en', 'ar', 'en']);
      await tester.pumpWidget(const SizedBox());
      container.read(_testLocale.notifier).change('ar');
      await tester.pump(const Duration(milliseconds: 1));
      expect(reports, ['en', 'ar', 'en']);
      container.dispose();
    },
  );
}
