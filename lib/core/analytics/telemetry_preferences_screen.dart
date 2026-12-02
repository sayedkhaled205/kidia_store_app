import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'telemetry_policy.dart';
import 'telemetry_preferences.dart';
import 'telemetry_runtime.dart';
import 'telemetry_sdk.dart';

class TelemetryPreferencesScreen extends ConsumerStatefulWidget {
  const TelemetryPreferencesScreen({super.key});
  @override
  ConsumerState<TelemetryPreferencesScreen> createState() =>
      _TelemetryPreferencesScreenState();
}

class _TelemetryPreferencesScreenState
    extends ConsumerState<TelemetryPreferencesScreen> {
  bool _saving = false;
  @override
  Widget build(BuildContext context) {
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    String t(String en, String arabic) => ar ? arabic : en;
    final state = ref.watch(telemetryChoicesProvider);
    final choices = state.asData?.value ?? const TelemetryChoices();
    final available =
        ref.watch(telemetryRuntimeProvider).asData?.value.available ??
        const TelemetryChoices();
    final labels = {
      'analytics': (
        t('App usage', 'استخدام التطبيق'),
        t(
          'Share product and shopping activity with Google Analytics. No account details are included.',
          'مشاركة نشاط المنتجات والتسوق مع Google Analytics دون بيانات حسابك.',
        ),
      ),
      'advertising': (
        t('Advertising measurement', 'قياس الإعلانات'),
        t(
          'Share shopping events with Meta to measure Facebook and Instagram ads.',
          'مشاركة أحداث التسوق مع Meta لقياس إعلانات فيسبوك وإنستجرام.',
        ),
      ),
      'crashes': (
        t('Crash reports', 'تقارير الأعطال'),
        t(
          'Send crash reports to Firebase. Reports may be stored on this device until you choose to share them.',
          'إرسال تقارير الأعطال إلى Firebase. قد تُحفظ التقارير على الجهاز إلى أن تختار مشاركتها.',
        ),
      ),
      'performance': (
        t('Performance reports', 'تقارير الأداء'),
        t(
          'Share app loading measurements with Firebase.',
          'مشاركة قياسات وقت التحميل مع Firebase.',
        ),
      ),
    };
    return Scaffold(
      appBar: AppBar(title: Text(t('Privacy choices', 'اختيارات الخصوصية'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            t(
              'These choices are optional. You can shop and sign in with all of them off. Change them here at any time.',
              'الاختيارات دي اختيارية. تقدر تتسوق وتسجّل دخولك وهي مقفولة، وتغيّرها من هنا في أي وقت.',
            ),
          ),
          const SizedBox(height: 16),
          for (final entry in labels.entries)
            SwitchListTile.adaptive(
              key: Key('telemetry-${entry.key}'),
              title: Text(entry.value.$1),
              subtitle: Text(
                available.toJson()[entry.key] == true ||
                        choices.toJson()[entry.key] == true
                    ? entry.value.$2
                    : t(
                        'Not enabled by this store.',
                        'غير مفعّل من المتجر حاليًا.',
                      ),
              ),
              value: choices.toJson()[entry.key]!,
              onChanged:
                  _saving ||
                      !state.hasValue ||
                      (available.toJson()[entry.key] != true &&
                          choices.toJson()[entry.key] != true)
                  ? null
                  : (value) => _change(entry.key, value, choices, ar),
            ),
        ],
      ),
    );
  }

  Future<void> _change(
    String key,
    bool value,
    TelemetryChoices choices,
    bool ar,
  ) async {
    setState(() => _saving = true);
    try {
      if (key == 'advertising' &&
          value &&
          !await NativeTelemetrySink.requestAdvertisingPermission()) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                ar
                    ? 'قياس الإعلانات غير متاح بدون السماح من إعدادات الجهاز.'
                    : 'Advertising measurement needs permission in your device settings.',
              ),
            ),
          );
        }
        return;
      }
      await ref
          .read(telemetryChoicesProvider.notifier)
          .save(TelemetryChoices.fromJson({...choices.toJson(), key: value}));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              ar
                  ? 'تعذر حفظ الاختيار. جرّب مرة تانية.'
                  : 'Could not save your choice. Please retry.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
