import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/localization/app_locale_provider.dart';

class AppLanguageTile extends ConsumerWidget {
  const AppLanguageTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    final preference = ref.watch(appLanguagePreferenceProvider);
    final current = preference.value ?? AppLanguage.system;
    return ListTile(
      key: const Key('account-language'),
      title: Row(
        children: [
          Text(arabic ? 'اللغة' : 'Language'),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              _label(current, arabic),
              textAlign: TextAlign.end,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: preference.isLoading ? null : () => showPicker(context, ref),
    );
  }

  static Future<void> showPicker(BuildContext context, WidgetRef ref) async {
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    final current =
        ref.read(appLanguagePreferenceProvider).value ?? AppLanguage.system;
    final selected = await showModalBottomSheet<AppLanguage>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheet) => SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final language in AppLanguage.values)
              ListTile(
                key: Key('app-language-${language.name}'),
                title: Text(_label(language, arabic)),
                selected: current == language,
                trailing: current == language ? const Icon(Icons.check) : null,
                onTap: () => Navigator.of(sheet).pop(language),
              ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
    if (selected == null || !context.mounted) return;
    try {
      await ref.read(appLanguagePreferenceProvider.notifier).select(selected);
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            arabic
                ? 'تعذر حفظ اللغة. حاول مرة أخرى.'
                : 'Could not save the language. Please try again.',
          ),
        ),
      );
    }
  }

  static String _label(AppLanguage language, bool arabic) => switch (language) {
    AppLanguage.system => arabic ? 'لغة التليفون' : 'Phone language',
    AppLanguage.ar => 'العربية',
    AppLanguage.en => 'English',
  };
}
