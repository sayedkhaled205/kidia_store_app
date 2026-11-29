import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:mobishop_store_app/core/localization/app_locale_provider.dart';

/// Reports the actual preview language, including the Account language picker.
/// Only the web preview entrypoint installs this widget.
class CmsPreviewLocaleReporter extends ConsumerStatefulWidget {
  const CmsPreviewLocaleReporter({
    super.key,
    required this.onLocale,
    required this.child,
  });

  final ValueChanged<String> onLocale;
  final Widget child;

  @override
  ConsumerState<CmsPreviewLocaleReporter> createState() =>
      _CmsPreviewLocaleReporterState();
}

class _CmsPreviewLocaleReporterState
    extends ConsumerState<CmsPreviewLocaleReporter> {
  @override
  void initState() {
    super.initState();
    ref.listenManual(appLocaleProvider, (previous, next) {
      if (previous?.languageCode != next.languageCode) {
        widget.onLocale(next.languageCode);
      }
    }, fireImmediately: true);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
